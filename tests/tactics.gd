extends SceneTree

const R=preload("res://race.gd")
var race:=R.new()

func _init():
	race.draw_field(51)
	_leaders()
	_rejoin(1,R.PACK_OFFSET,1)
	_rejoin(2,6.0,-1)
	_protect()
	_direct_block()
	_order_leader()
	_team_tactics()
	_finish_taps()
	_finish()
	_cut_in_front()
	_cpu_hold_position()
	_manual_priority()
	_pressure()
	_opening_order()
	_retake()
	_wait_for_room()
	_block_speed()
	_lock_wheel()
	_automatic()
	_pace_controls()
	_pace_readout()
	_first_crossing()
	_bank()
	quit()

func _first_crossing():
	# 最後方の自分が動かなければ、先頭は赤板のゴール線まで誘導員を追走する。
	race.draw_field(42)
	race.reset(6)
	while not race.red and race.frame<700:
		race.step(0)
		assert(race.guide.v*R.KMH_PER_UNIT<=35.00001)
	assert(race.red and race.pacer and race.cut_count==0)
	assert(absf(race.field[0].v*R.KMH_PER_UNIT-35.0)<0.1)
	assert(race.pace_level==2)
	print("PASS first crossing at 35 km/h with no early attack")

# 隊列に遮られない条件で実際の操作と速度更新を通す。
func _bank_run(phase:float, offset:float, level:int, button:int, ticks:int) -> float:
	race.reset(0)
	race.gone=true
	race.pacer=false
	race.pace_level=level
	var b:=race.me
	assert(b.bank_v2==0 and b.bank_apex<0)
	b.v=R._pace_speed(b,level)
	b.s=R.LAP+phase
	b.offset=offset
	var peak:=b.v
	var solo:Array[R.Bike]=[b]
	for i in ticks:
		b.prev_s=b.s
		b.prev_offset=b.offset
		race._targets(solo,button)
		race._steer(solo)
		race._move(solo)
		peak=maxf(b.v,peak)
	return peak*R.KMH_PER_UNIT

func _bank():
	race.draw_field(10)
	assert(is_equal_approx(_bank_run(-23,10.5,6,R.IN,30),52.0))
	var flat_cost:=race.me.st_max-race.me.st
	_bank_run(90,R.PACK_OFFSET,6,R.OUT,30)
	assert(race.me.v*R.KMH_PER_UNIT<52 and race.me.st_max-race.me.st>flat_cost)
	var yellow:=_bank_run(110,10.5,6,R.IN,32)
	var high:=_bank_run(110,R.OUTER,6,R.IN,65)
	assert(yellow>53 and high>yellow)
	var top:=_bank_run(110,R.OUTER,10,R.IN,170)
	assert(top>race.me.max_sp*R.KMH_PER_UNIT and race.me.v*R.KMH_PER_UNIT<top-1.0)
	# 下りで得た分を上り返しで二重に利用できない。
	var b:=race.me
	b.bank_v2=0.0
	b.s=R.LAP*0.25
	b.prev_s=b.s
	b.prev_offset=R.OUTER
	b.offset=R.OUTER-0.35
	b.v=b.max_sp
	b.v=R._bank_speed(b,b.max_sp,INF)
	assert(b.bank_v2>0.0)
	b.prev_offset=b.offset
	b.offset=R.OUTER
	b.v=R._bank_speed(b,b.max_sp,INF)
	assert(b.bank_v2==0.0 and b.v<=b.max_sp)
	print("PASS bank at 52 km/h, yellow %.1f, high %.1f, sprint %.1f, climb, decay and reversal"%[yellow,high,top])

func _leaders():
	race.reset(8)
	race.pacer=false
	var a:=race.field[0]
	var c:=race.field[3]
	var last:=race.field[5]
	var pack:Array[R.Bike]=[a,c,race.field[4],last]
	for rider in pack: rider.v=R.CRUISE
	a.s=R.LAP*0.5
	c.s=a.s+R.WHEEL
	c.v=1.3
	assert(is_equal_approx(race._cpu_target(a,pack),c.v) and a.following)
	c.s=190
	assert(is_equal_approx(race._cpu_target(a,pack),R.CRUISE) and not a.following)
	a.advancing=true
	a.offset=5.5
	assert(is_equal_approx(race._cpu_target(a,pack),R.CRUISE) and a.steer<0)
	a.advancing=false
	a.s=200
	a.prev_s=199
	c.prev_s=198.9
	c.s=200.1
	c.v=R.CRUISE
	race.field[4].s=c.s-R.WHEEL
	last.s=c.s-2*R.WHEEL
	race._record_passes()
	assert(a.yielding_to==1 and race._yield_tail(a)==last)
	assert(race._cpu_target(a,pack)<R.CRUISE)
	a.offset=c.offset
	a.s=last.s-R.WHEEL-0.1
	assert(race._cpu_target(a,pack)>R.CRUISE and a.yielding_to<0 and a.following)
	a.s=R.FINISH-190.0/R.METRES
	a.st=10
	race._cpu_target(a,pack)
	assert(not a.sprinting)
	a.st=a.st_max
	race._cpu_target(a,pack)
	assert(a.sprint)
	print("PASS follow, coast after taking the lead, give way to third wheel, energy-based launch")

func _rejoin(slot:int,x:float,dir:int):
	race.reset(8)
	race.pacer=false
	race.gone=true
	var mate:=race.field[slot-1]
	var b:=race.field[slot]
	var intruder:=race.field[3]
	var pack:Array[R.Bike]=[mate,b,intruder]
	for o in pack:
		o.offset=x
		o.s=120
	mate.s+=2*R.WHEEL
	intruder.s+=R.WHEEL
	race._cpu_target(b,pack)
	assert(b.recovering and b.following and b.steer*dir>0)
	# The team mate rides on, the intruder eases off. Check the actual merge.
	for i in 135:
		for o in pack:
			o.prev_offset=o.offset
			o.prev_s=o.s
			o.steer=0
		mate.target=1.34
		intruder.target=0.94
		b.target=race._cpu_target(b,pack)
		race._steer(pack)
		race._move(pack)
		assert(absf(b.s-intruder.s)>=R.GAP-0.00001 or absf(b.offset-x)>=R.SIDE_GAP-0.00001)
	assert(b.s>intruder.s and absf(b.offset-x)<0.1 and not b.recovering)
	assert(absf(mate.s-b.s-R.WHEEL)<0.3)
	print("PASS cut-in, pass and rejoin, slot ",slot," direction ",dir)

func _protect():
	race.reset(8)
	var mate:=race.field[0]
	var b:=race.field[1]
	var foe:=race.field[3]
	var pack:Array[R.Bike]=[mate,b,foe]
	mate.s=300
	b.s=mate.s-R.WHEEL
	foe.s=b.s-2
	foe.offset=b.offset+3.3
	foe.v=b.v+0.2
	race._blocks(pack,0)
	assert(foe.stagger==0)
	mate.sprint=true
	race._blocks(pack,0)
	assert(foe.stagger==R.STAGGER_FRAMES and b.block_cd==R.BLOCK_CD)
	b.block_cd=0
	foe.stagger=0
	for o in pack: o.s+=R.FINAL_STRAIGHT-300+R.WHEEL+1
	race._blocks(pack,0)
	assert(foe.stagger==0)
	print("PASS second wheel protects a sprinting leader only before its own straight")

func _finish():
	race.reset(8)
	var mate:=race.field[0]
	var b:=race.field[1]
	var third:=race.field[2]
	var foe:=race.field[3]
	var pack:Array[R.Bike]=[mate,b,third,foe]
	b.s=R.FINAL_STRAIGHT-0.1
	mate.s=b.s+R.WHEEL
	third.s=b.s-R.WHEEL
	foe.s=b.s
	mate.offset=6
	b.offset=6
	third.offset=6
	foe.offset=9.3
	race._targets(pack,0)
	assert(mate.sprint and b.following and not b.sprint)
	b.s+=0.2
	race._targets(pack,0)
	assert(b.sprint and not b.following and b.steer<0 and third.following)
	foe.offset=2.7
	race._targets(pack,0)
	assert(b.steer>0)
	mate.offset=11
	race._targets(pack,0)
	assert(is_zero_approx(b.steer))
	print("PASS individual straight entry, blocked outside, blocked inside and clear direct path")


func _cut_in_front():
	# CPU先頭が低速のときはCPU・プレイヤーどちらに抜かれても引く。
	for index in [1,6]:
		race.draw_field(42)
		race.reset(index)
		var a:=race.field[0]
		var second:=race.field[7]
		var tail:=race.field[8]
		var cut:=-1
		var first_move:=-1
		var alongside:=0
		var pulled_back:=false
		for tick in 600:
			var buttons:=0
			if index==6:
				if race.akaban and first_move<0: first_move=tick
				if first_move>=0 and cut<0:
					buttons=R.PACE_UP | (R.OUT if tick-first_move<15 else 0)
				elif cut>=0: buttons=R.IN | (R.EASE if race.pace_level>2 else 0)
			race.step(buttons)
			if race.cut_count==0: continue
			if cut<0: cut=tick
			if absf(a.s-second.s)<R.GAP: alongside+=1
			if tail.s-a.s>=R.GAP: pulled_back=true
			if tick-cut>=80: break
		assert(cut>=0 and pulled_back and alongside<R.FPS)
		assert(tail.s-a.s>=R.GAP and tail.s-a.s<R.WHEEL+1.5)
		assert(absf(tail.offset-a.offset)<1.0 and a.following)
	print("PASS old leader settles behind all three after CPU and player cuts")

func _cpu_hold_position():
	race.draw_field(42)
	for level in [6,7,9]:
		race.reset(1)
		race.pacer=false
		var b:=race.field[0]
		var other:=race.field[3]
		b.prev_s=b.s-1.5
		b.v=R._pace_speed(b,level)
		other.prev_s=b.prev_s-0.1
		other.s=b.s+0.1
		other.offset=b.offset+4
		other.v=b.v+0.1
		race._record_passes()
		var target:=race._cpu_target(b,race.riders)
		if level==6:
			assert(b.yielding_to==1 and target<b.v)
			b.v=R._pace_speed(b,7)
			assert(race._yield_speed(b)==INF and b.yielding_to<0)
		else:
			assert(b.yielding_to<0 and target>=b.v)
			b.st=b.st_max*0.07
			race._record_passes()
			assert(b.yielding_to==1)
	print("PASS CPU leader yields at 6, holds at 7 and 9 unless depleted")

func _manual_priority():
	race.draw_field(42)
	race.reset(0)
	race.pace_level=2
	race.guide.v=R.CRUISE
	race.me.v=R.CRUISE
	var a:=race.me
	var rival:=race.field[3]
	rival.prev_s=a.prev_s-0.1
	rival.s=a.s+0.1
	rival.offset=a.offset+4
	race.ch_lid=1
	race._record_passes()
	assert(a.yielding_to<0 and race._yield_speed(a)==INF)
	race._targets(race.riders,0)
	assert(race.follow_target==race.guide and is_equal_approx(a.target,R.CRUISE))
	race.pacer=false
	race._targets(race.riders,0)
	assert(a.target==R.CRUISE and not a.following)
	race._targets(race.riders,R.EASE)
	assert(a.target<R.CRUISE and race.pace_level==1)
	race.pace_level=10
	race._targets(race.riders,R.PACE_UP)
	assert(a.sprint and a.target==a.max_sp)
	race._targets(race.riders,R.OUT)
	assert(a.steer>0)
	print("PASS player leader holds pace when passed, manual ease, sprint and steering")

func _pressure():
	race.draw_field(11)
	race.reset(1)
	race.bell=true
	race.pacer=false
	var a:=race.field[0]
	var b:=race.field[3]
	var c:=race.field[6]
	a.st=70
	a.patience=0.2
	# The same stamina and distance should lead to different choices.
	var reach:=R._range_left(a)
	a.s=R.FINISH-reach*1.10
	b.s=a.s-8
	c.s=a.s-34
	assert(not race._must_launch(a))
	b.offset=a.offset+4
	b.v=R.CRUISE+0.40
	assert(race._must_launch(a) and R.FINISH-a.s>reach)
	b.v=R.CRUISE
	b.s=a.s+32
	assert(race._must_launch(a))
	race.pacer=true
	assert(not race._must_launch(a))
	race.pacer=false
	# A rider already committed to the finish does not sit up mid-duel.
	a.sprinting=true
	b.prev_s=a.s-0.1
	a.prev_s=a.s
	b.s=a.s+0.1
	race._record_passes()
	assert(a.yielding_to<0)
	print("PASS quiet front, approaching faster rival, rear deficit and sprint commitment")

func _opening_order():
	# この並びでは以前、最後方が動く前に中団が赤板の約100m手前で上昇していた。
	race.draw_field(11)
	for index in [1,6]:
		race.reset(index)
		while race.ch_lid<0 and race.frame<800:
			race.step(0)
		if index==1:
			assert(not race.red and race.ch_lid==2)
		else:
			assert(race.red and race.ch_lid==1 and race.order[0].s>R.LAP+R.WHEEL)
	# 中団は先頭の仕掛け、後方プレイヤーのペースアップのいずれにも先行しない。
	race.reset(6)
	race.akaban=true
	race.red=true
	race.frame=R.DECISION_TICKS
	var front:=race.field[0]
	var middle:=race.field[3]
	var rear:=race.field[6]
	front.sprinting=true
	middle.rear_wait=200
	race._positioning(race.riders,R.LAP*1.9)
	assert(race.ch_lid<0 and middle.rear_wait==0)
	front.sprinting=false
	rear.v=R.RISE_SPEED
	middle.rear_wait=200
	race._positioning(race.riders,R.LAP*1.9)
	assert(race.ch_lid<0 and middle.rear_wait==0)
	# 同時なら初手は最後方。切り返しでは中団にも機会がある。
	race.reset(1)
	race.akaban=true
	race.red=true
	race.frame=R.DECISION_TICKS
	rear.rear_wait=120
	middle.rear_wait=300
	race._positioning(race.riders,R.LAP*1.9)
	assert(race.ch_lid==2)
	race._end_rise(rear)
	race.next_ch_timer=0
	race.cut_count=1
	rear.rear_wait=120
	middle.rear_wait=300
	race._positioning(race.riders,R.LAP*1.9)
	assert(race.ch_lid==1)
	print("PASS rear first, quiet middle after red, active rivals, normal counters after first cut")

func _retake():
	# Replay the same field twice. A line that already went to the front
	# has to be able to come back again after the bell.
	race.draw_field(40)
	var reference:=[]
	for run in 2:
		race.reset(4)
		assert(race.ch_lid<0 and race.cut_count==0)
		var history:=[]
		var previous:=[]
		var recut:=false
		for tick in 1300:
			var n:=race.cut_count
			race.step(0)
			if race.cut_count!=n:
				var leader:=race.front_lid
				if race.bell and leader in previous: recut=true
				previous.append(leader)
				history.append([tick,leader])
			if race.last_lap: break
		assert(recut and history.size()>=3)
		if run==0: reference=history
		else: assert(history==reference)
	print("PASS repeated cuts, post-bell counter and deterministic replay ",reference)

func _wait_for_room():
	race.draw_field(42)
	race.reset(1)
	race.akaban=true
	race.pacer=false
	var rear:=race.field[6]
	var middle:=race.field[3]
	rear.patience=1.0
	middle.st=6
	race.frame=R.DECISION_TICKS
	race._positioning(race.riders,R.LAP*2)
	assert(race.ch_lid<0)
	for i in 20:
		race.frame+=R.DECISION_TICKS
		race._positioning(race.riders,R.LAP*2)
	assert(rear.advancing and not middle.advancing)
	print("PASS delayed challenge, conserving a depleted leader")

func _block_speed():
	# Both directions, including the exact threshold. A failed attempt is free.
	for diff in [8.01,-8.01,8.0,-8.0]:
		race.draw_field(42)
		race.reset(1)
		var a:=race.me
		var foe:=race.field[3]
		foe.offset=a.offset+3.3
		foe.s=a.s
		a.v=50.0/R.KMH_PER_UNIT
		foe.v=(50.0+diff)/R.KMH_PER_UNIT
		var reserve:=a.st
		var success:=race.try_block(a,1)
		assert(success==(absf(diff)<=R.BLOCK_MAX_DIFF_KMH))
		if not success:
			assert(foe.stagger==0 and a.st==reserve and a.block_cd==0 and race.block_until==0)
		else:
			assert(foe.stagger==R.STAGGER_FRAMES and a.block_cd==R.BLOCK_CD)
	# An uncatchable rival must not hide another eligible threat.
	race.reset(8)
	var head:=race.field[0]
	var guard:=race.field[1]
	var fast:=race.field[3]
	var close:=race.field[6]
	var pack:Array[R.Bike]=[head,guard,fast,close]
	head.sprint=true
	guard.offset=6.0
	head.offset=guard.offset
	fast.offset=guard.offset+3.2
	close.offset=guard.offset-3.2
	for rider in [fast,close]: rider.s=guard.s-2.0
	fast.v=guard.v+14.0/R.KMH_PER_UNIT
	close.v=guard.v+6.0/R.KMH_PER_UNIT
	race._blocks(pack,0)
	assert(fast.stagger==0 and close.stagger==R.STAGGER_FRAMES)
	print("PASS player and CPU block speed limit, rejected attempts and threat selection")

func _lock_wheel():
	race.draw_field(42)
	race.reset(1)
	var a:=race.me
	var head:=race.field[0]
	var other:=race.field[3]
	var pack:Array[R.Bike]=[head,a,other]
	race.pacer=false
	race._targets(pack,0)
	assert(race.follow_target==head)
	head.offset+=5.0
	other.s=a.s+6.0
	a.stagger=10
	race._targets(pack,0)
	assert(race.follow_target==head and a.steer>0 and a.following)
	a.stagger=0
	race._targets(pack,R.IN)
	assert(race.follow_target==null and a.steer<0)
	race._targets(pack,0)
	assert(race.follow_target==other)
	other.s=a.s-1
	race._targets(pack,0)
	assert(race.follow_target==null)
	head.offset=a.offset
	race._targets(pack,0)
	assert(race.follow_target==head)
	head.s=a.s+40
	race._targets(pack,0)
	assert(not a.following and race.follow_target==null and a.target==R.START_SPEED)
	head.s=a.s+6
	race._targets(pack,0)
	assert(race.follow_target==head)
	race._targets(pack,R.ACTION)
	assert(race.follow_target==head)
	race.reset(0)
	race._targets(race.riders,0)
	assert(race.follow_target==race.guide)
	race.pacer=false
	race._targets(race.riders,0)
	assert(race.follow_target==null)
	print("PASS follow through lateral movement, steering, passed wheel, range, release and guide exit")

func _automatic():
	race.draw_field(42)
	race.reset(1)
	var me:=race.me
	var head:=race.field[0]
	race.step(0)
	assert(me.following and race.follow_target==head)
	while race.pace_level<2 and race.frame<400: race.step(0)
	assert(race.pace_level==2)
	assert(absf(head.s-me.s-R.WHEEL)<0.15)
	race.step(R.EASE)
	assert(not me.following and race.pace_level==1)
	for i in 10: race.step(0)
	assert(not me.following and race.pace_level==1)
	race.step(R.PACE_UP)
	race.step(0)
	assert(me.following and race.follow_target==head)
	race.step(R.OUT)
	assert(not me.following and me.steer>0)
	race.step(R.ACTION,R.ACTION)
	assert(not me.sprint and me.following)
	race.reset(1)
	assert(not race.follow_target and not race.eased_from and race.pace_level==R.START_PACE)
	race.pacer=false
	var pair:Array[R.Bike]=[me,head]
	head.s=me.s+R.PICKUP_GAP+1.0
	race._targets(pair,0)
	assert(not me.following)
	head.s=me.s+R.WHEEL
	head.offset=me.offset+R.PICKUP_SIDE+0.1
	race._targets(pair,0)
	assert(not me.following)
	head.offset=me.offset
	head.v=me.v+6.1/R.KMH_PER_UNIT
	race._targets(pair,0)
	assert(not me.following)
	head.v=me.v+6.0/R.KMH_PER_UNIT
	race._targets(pair,0)
	assert(me.following and race.follow_target==head)
	head.v=head.max_sp
	race._targets(pair,0)
	assert(me.following)
	print("PASS automatic start, pickup limits, manual release and rejoining")

func _pace_controls():
	race.draw_field(14)
	race.reset(0)
	race.pacer=false
	race.gone=true
	race.pace_level=3
	race.me.v=R._pace_speed(race.me,3)
	for b in race.field:
		for i in range(1,R.MAX_PACE): assert(R._pace_speed(b,i)<R._pace_speed(b,i+1))
		assert(is_equal_approx(R._pace_speed(b,2),R.CRUISE))
		assert(is_equal_approx(R._pace_speed(b,10),b.max_sp))
	race.step(R.PACE_UP)
	race.step(0)
	assert(race.pace_level==4 and race.pace_readout==4)
	for i in R.PACE_HOLD: race.step(R.PACE_UP)
	assert(race.pace_level==5)
	race.step(R.PACE_UP)
	assert(race.pace_level==6)
	for i in 32: race.step(0)
	assert(is_equal_approx(race.me.v*R.KMH_PER_UNIT,52.0))
	race.step(R.ACTION,R.ACTION)
	for i in 20: race.step(R.ACTION)
	assert(not race.me.sprint and race.pace_readout==6 and race.pace_level==6)
	for i in 30: race.step(0)
	assert(is_equal_approx(race.me.v*R.KMH_PER_UNIT,52.0) and race.pace_readout==6)
	var solo:Array[R.Bike]=[race.me]
	for i in 180: race._targets(solo,R.PACE_UP)
	race._targets(solo,0)
	assert(race.pace_level==10 and race.me.sprint and race.me.target==race.me.max_sp)
	for i in 180: race._targets(solo,R.EASE)
	assert(race.pace_level==1 and not race.me.sprint)
	race.step(R.PACE_UP,R.PACE_UP)
	race.step(R.PACE_UP,R.PACE_UP)
	assert(race.pace_level==3)
	print("PASS 10 pace levels, tap, repeat, independent command, saved pace and limits")

func _pace_readout():
	race.draw_field(14)
	for b in race.field:
		for i in range(1,11):
			b.v=R._pace_speed(b,i)
			assert(R._speed_level(b)==i)
	race.reset(1)
	for i in 150: race.step(0)
	var b:=race.me
	assert(b.following and b.draft and race.pace_readout==R.START_PACE and race.pace_level==R.START_PACE)
	race.pacer=false
	race.gone=true
	race.field[0].sprinting=true
	var history:=[R.START_PACE]
	for i in 36:
		race.step(0)
		assert(b.following and race.pace_readout==race.pace_level)
		assert(absf(R._pace_speed(b,race.pace_level)-b.v)*R.KMH_PER_UNIT<=2.81)
		if history.back()!=race.pace_level:
			assert(absi(history.back()-race.pace_level)==1)
			history.append(race.pace_level)
	var cruising:=race.pace_level
	assert(cruising>3 and cruising<10)
	race.step(R.OUT)
	assert(not b.following and race.pace_readout==cruising and race.pace_level==cruising)
	race.step(R.EASE)
	assert(race.pace_level==cruising-1)
	race.reset(1)
	assert(race.pace_readout==R.START_PACE)
	print("PASS following pace by speed ",history,", synchronized setting and reset")

func _direct_block():
	race.draw_field(42)
	for delta in [6.0,9.0]:
		race.reset(0)
		var head:=race.me
		var guard:=race.field[1]
		var foe:=race.field[3]
		var pack:Array[R.Bike]=[head,guard,foe]
		head.sprint=true
		foe.s=guard.s-2
		foe.offset=guard.offset+3.3
		foe.v=guard.v+delta/R.KMH_PER_UNIT
		race._blocks(pack,0)
		assert(not foe.stagger and race.block_chance()==(delta<=8))
		var fuel:=guard.st
		race._action(pack,R.ACTION)
		assert(race.command_until==R.BLOCK_CD and not race.block_chance())
		if delta<=8:
			assert(foe.stagger==R.STAGGER_FRAMES and guard.st==fuel-R.BLOCK_COST)
		else:
			assert(not foe.stagger and guard.st==fuel)
			foe.v=guard.v+0.1
			race._action(pack,R.ACTION)
			assert(not foe.stagger)
			race.frame=R.BLOCK_CD
			race._action(pack,R.ACTION)
			assert(foe.stagger==R.STAGGER_FRAMES)
	race.reset(0)
	assert(race.command_until==0 and not race.block_chance())
	print("PASS guard waits for order, speed check, miss, cooldown and retry")

func _order_leader():
	for idx in [4,8]:
		race.draw_field(42)
		race.reset(idx)
		var h:=race.field[race.me.group*3]
		race.step(R.ACTION,R.ACTION)
		assert(race.pending_order!=R.Order.NONE and not h.advancing and race.me.following)
		race.step(R.ACTION)
		assert(race.pending_order!=R.Order.NONE)
		race.step(0)
		race.step(R.ACTION,R.ACTION)
		assert(race.pending_order==R.Order.NONE)
		race.step(0)
		race.step(R.ACTION,R.ACTION)
		while not race.akaban and race.frame<400: race.step(0)
		assert(h.advancing and race.ch_lid==h.group and race.pending_order==R.Order.NONE)
		race.bell=true
		race.pacer=false
		race.gone=true
		race.step(R.ACTION,R.ACTION)
		assert(h.sprinting and h.sprint and not h.advancing and race.ch_lid==-1)
		assert(not race.kick and not race.me.sprint)
		race.reset(idx)
		assert(race.pending_order==R.Order.NONE and not h.sprinting)
	print("PASS second and third rider order, cancel, rise and attack")

func _finish_taps():
	race.draw_field(17)
	for depleted in [false,true]:
		var speeds:=[]
		for taps in [false,true]:
			race.reset(0)
			race.gone=true
			race.pacer=false
			race.bell=true
			var b:=race.me
			b.s=R.FINAL_STRAIGHT-0.1
			b.v=R.TIRED_SP if depleted else R.CRUISE
			if depleted: b.st=0
			race.step(R.ACTION,R.ACTION)
			assert(b.s>=R.FINAL_STRAIGHT and race.kick==0)
			race.step(R.ACTION)
			assert(race.kick==0)
			for tick in 20:
				var press:=R.ACTION if taps and tick%4==0 else 0
				race.step(press,press)
				assert(race.kick<=1.0 and b.v<=b.max_sp)
			speeds.append(b.v*36.0)
			if taps:
				assert(race.kick>0)
				if depleted: assert(b.tired and b.v<=R.TIRED_SP+5.0/36)
				for i in 16: race.step(R.ACTION)
				assert(race.kick==0)
		assert(speeds[1]>speeds[0])
		print("PASS straight taps depleted=",depleted," off/on km/h ",speeds)


func _team_tactics():
	for idx in [1,2,4,5,7,8]:
		race.draw_field(42)
		race.reset(idx)
		var h:=race.field[race.me.group*3]
		var order:=R.Order.HOLD if idx<3 else R.Order.CUT
		assert(race.team_action()==order)
		race.step(R.ACTION,R.ACTION)
		assert(race.pending_order==order and race.me.following and race.team_action()==R.Order.CANCEL)
		while race.team_order!=order and race.frame<500: race.step(0)
		assert(race.team_order==order and race.team_action()==R.Order.NONE)
		if idx<3:
			assert(not race.pacer)
			var rival:=race.ch_lid
			assert(rival>=0)
			for tick in R.FPS*3: race.step(0)
			assert(race.cut_count==0 and race._leaders_ahead(h)==0)
			assert(not race.field[3*rival].advancing and h.st<h.st_max)
		else:
			while race.cut_count==0 and race.frame<650: race.step(0)
			assert(race.front_lid==h.group and race.cut_count==1)
			for tick in 24: race.step(0)
			assert(is_equal_approx(h.pedal_speed,R.CRUISE) and absf(h.v-R.CRUISE)*R.KMH_PER_UNIT<0.1)
		race.reset(idx)
		assert(race.team_order==R.Order.NONE and race.pending_order==R.Order.NONE)
		race.bell=true
		race.gone=true
		race.pacer=false
		assert(race.team_action()==R.Order.GO)
		race.step(R.ACTION,R.ACTION)
		assert(h.sprinting and race.team_action()==R.Order.NONE)
		# 車間制約で実速を抑える場合もあるため、進路選択時の目標ペースを検証。
		assert(is_equal_approx(race._lead(h,race.riders),R._pace_speed(h,8 if idx<3 else 9)))
		race.me.s=R.FINAL_STRAIGHT
		assert(race.team_action()==R.Order.NONE)
		# 同じ指示を遅く出すと、前を捲るため最初から全力。
		race.reset(idx)
		race.bell=true
		race.pacer=false
		race.gone=true
		for b in race.riders:
			b.s+=R.FINISH-160
			b.prev_s=b.s
		race.step(R.ACTION,R.ACTION)
		assert(h.sprinting and h.sprint and is_equal_approx(race._lead(h,race.riders),h.max_sp))
		assert(race.team_order==R.Order.NONE)
	print("PASS single button: hold, cut, early attack, late sprint, all lines and both slots")
