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
	_contested_lines()
	_outside_decisions()
	_sweep_plan()
	_finish_throw()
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
	_balance()
	_course_pressure()
	quit()

func _balance():
	race.draw_field(42)
	var corner:=R.LAP*0.25
	var relative:=R.corner_factor(corner,R.PACK_OFFSET+R.PASS_WIDTH)/R.corner_factor(corner,R.PACK_OFFSET)
	assert(relative>0.986 and relative<0.989)
	assert(R.corner_factor(0,10.5)==1.0)
	var a:=race.field[0]
	var c:=race.field[6]
	for b in race.field:
		var kmh:=b.max_sp*R.KMH_PER_UNIT
		assert(kmh>=R.MIN_KMH[b.style]-0.001 and kmh<=R.MAX_KMH[b.style]+0.001)
		if b.style==1: a=b
		if b.style==0: c=b
	assert(R._accel(a,1.2)>R._accel(c,1.2))
	assert(R._effort(68.0/36)>R._effort(65.0/36))
	assert(R._effort(65.0/36)>R._effort(60.0/36))
	race.gone=true
	race.pacer=false
	var solo:Array[R.Bike]=[c]
	for fraction in [0.75,0.5,0.25,0.05]:
		c.s=0
		c.st=c.st_max*fraction
		c.sprint=true
		c.target=c.max_sp
		c.v=c.max_sp
		race._move(solo)
		var loss:=(c.max_sp-c.target)*R.KMH_PER_UNIT
		if fraction>=0.5: assert(is_zero_approx(loss))
		elif fraction==0.25: assert(is_equal_approx(loss,R.FADE_KMH*0.5))
		else: assert(loss>13.0)
	a.v=R.CRUISE+5.0/R.KMH_PER_UNIT
	c.v=R.CRUISE
	assert(is_equal_approx(R._reserve(a,c),R.HEADWAY_TICKS*0.5*5.0/R.KMH_PER_UNIT))
	print("PASS style, speed, progressive fatigue, bend and merge margins")

func _course_pressure():
	race.draw_field(42)
	for dir in [-1,1]:
		race.reset(0)
		race.gone=true
		race.pacer=false
		var b:=race.me
		var o:=race.field[3]
		for r in race.field:
			if r!=b and r!=o: r.dq=true
		b.offset=9.0
		b.v=R.CRUISE
		race.pace_level=2
		o.s=b.s-1.0
		o.offset=b.offset+dir*3.3
		o.v=b.v
		var origin:=o.offset
		var action:=R.OUT if dir>0 else R.IN
		var count:=0
		for tick in 25:
			race.step(action,action if tick==0 else 0)
			if race.pressed_rider:
				count+=1
				assert(race.pressed_rider==o and o.stagger==0 and b.block_cd==0)
			assert(absf(o.s-b.s)>=R.GAP-0.00001 or absf(b.offset-o.offset)>=R.SIDE_GAP-0.00001)
			if tick==12:
				assert(o.v<R.CRUISE and (o.offset-origin)*dir>0.5)
				assert(b.st<b.st_max)
		assert(count==R.PRESS_TICKS and not race.pressed_rider)
		race.step(0)
		assert(race.press_left==R.PRESS_TICKS)
		# Never displace a rider with no room to move.
		var pair:Array[R.Bike]=[b,o]
		o.offset=R.OUTER if dir>0 else R.INNER
		b.offset=o.offset-dir*R.SIDE_GAP
		o.s=b.s-1.0
		o.v=b.v
		b.side_v=0
		o.side_v=0
		for tick in 10:
			b.prev_offset=b.offset
			o.prev_offset=o.offset
			b.steer=dir*0.35
			race._pressure(pair,action)
			race._steer(pair)
			assert(absf(o.offset-b.offset)>=R.SIDE_GAP-0.00001)
		o.s=b.s+0.1
		race._pressure(pair,action)
		assert(not race.pressed_rider)
		o.s=b.s-0.1
		o.v=b.v+9.0/R.KMH_PER_UNIT
		race._pressure(pair,action)
		assert(not race.pressed_rider)
	print("PASS inside/outside pressure duration, speed, front wheel and track edges")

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
	b.target=b.max_sp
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
	race.reset(8)
	var pair:Array[R.Bike]=[b,third]
	b.offset=R.PACK_OFFSET
	third.offset=b.offset
	b.st=b.st_max*0.5
	third.st=third.st_max*0.8
	third.s=R.FINAL_STRAIGHT-31.0
	b.s=third.s+R.WHEEL
	race._targets(pair,0)
	assert(third.following and not third.sprint and is_zero_approx(third.steer))
	third.s+=2.0
	b.s+=2.0
	race._targets(pair,0)
	assert(third.following and not third.sprint and third.steer>0)
	third.st=third.st_max*0.3
	race._targets(pair,0)
	assert(third.following and is_zero_approx(third.steer))
	third.s=R.FINAL_STRAIGHT
	b.s=third.s+R.WHEEL
	race._targets(pair,0)
	assert(third.sprint and not third.following)
	print("PASS third rider prepares an opening only when fresh and sprints on the straight")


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
	# 短押し1回は +1 段階の微調整をキープする。
	race.step(R.PACE_UP)
	race.step(0)
	assert(race.pace_level==4 and race.pace_readout==4)
	# 長押しは重い物理加速で踏み続け、離した速度帯を巡航ペースとして維持する。
	var v_before:=race.me.v
	for i in 18: race.step(R.PACE_UP)
	assert(race.me.v>v_before and race.me.v<race.me.max_sp)
	var held_level:=race.pace_readout
	assert(held_level>=5 and held_level<10)
	race.step(0)
	assert(race.pace_level==held_level and race.pace_readout==held_level)
	# 右ボタンの指示は自分のペース設定を変えない。
	race.step(R.ACTION,R.ACTION)
	for i in 20: race.step(R.ACTION)
	assert(not race.me.sprint and race.pace_level==held_level)
	# 長押しで全力・最低速度まで到達できる。
	for i in 120: race.step(R.PACE_UP)
	assert(race.pace_level==10 and race.me.sprint and is_equal_approx(race.me.v,race.me.max_sp))
	for i in 120: race.step(R.EASE)
	assert(race.pace_level==1 and not race.me.sprint and is_equal_approx(race.me.v,R.START_SPEED))
	# 短押しを2回続けて踏むと1段階ずつ上がる。
	race.step(R.PACE_UP,R.PACE_UP)
	race.step(0)
	race.step(R.PACE_UP,R.PACE_UP)
	assert(race.pace_level==3)
	print("PASS 10 pace levels, tap step, hold-to-accelerate/ease cruise, independent command and limits")

func _pace_readout():
	race.draw_field(14)
	for b in race.field:
		for i in range(1,11):
			b.v=R._pace_speed(b,i)
			assert(R._speed_level(b)==i)
	race.reset(1)
	for i in 15: race.step(0)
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
		assert(race.throw_frame<0 and not race.me.sprint)
		race.reset(idx)
		assert(race.pending_order==R.Order.NONE and not h.sprinting)
	print("PASS second and third rider order, cancel, rise and attack")

# 投げる時点を変え、線を越える時刻の差を距離で比べる。
func _finish_throw():
	race.draw_field(17)
	var base:=0.0
	var gains:={}
	for ticks in [-1,2,5,16]:
		race.reset(0)
		race.gone=true
		race.pacer=false
		race.bell=true
		for r in race.field:
			if r!=race.me: r.dq=true
		var b:=race.me
		b.s=R.FINAL_STRAIGHT-0.1
		b.v=1.6
		race.step(R.ACTION,R.ACTION)
		race.step(R.ACTION,R.ACTION)
		assert(race.throw_frame<0 and not b.sprint)
		var pressed:=0
		while not b.finished:
			var press:=0
			if ticks>=0 and race.ticks_to_line()<=ticks: press=R.ACTION
			race.step(press|R.PACE_UP,press)
			assert(b.sprint or b.finished or race.pace_ticks<3)
			if race.throw_frame==race.frame: pressed+=1
			assert(b.v<=b.max_sp)
		assert(pressed==(0 if ticks<0 else 1))
		if ticks<0: base=b.fin_key
		else: gains[ticks]=(base-b.fin_key)*b.v
	assert(gains[5]>1.0 and gains[5]>gains[2]+0.3 and gains[16]<0.0)
	# 真後ろからは投げても前輪が重ならない。
	race.reset(1)
	race.gone=true
	race.pacer=false
	race.bell=true
	var front:=race.field[0]
	front.s=R.FINISH-8.0
	race.me.s=front.s-R.GAP
	front.v=1.5
	race.me.v=1.5
	race.step(R.ACTION,R.ACTION)
	assert(race.throw_frame==race.frame)
	assert(race.open_side()!=0)
	for i in 4:
		race.step(0)
		assert(front.s-race.me.s>=R.GAP-0.00001)
	print("PASS handlebar throw timing gains (track units) ",gains)

func _outside_decisions():
	# 固定「逃げ切り」。7番車が内の踏み返しに応じて出切るか引くかを決める。
	for taps in [4,6]:
		for entry in preload("res://missions.gd").LIST:
			if entry.id=="win_escape": race.load_preset(entry.preset)
		var b:=race.field[6]
		var start:=-1
		var trigger:=12.0 if taps==4 else 8.0
		var held:=false
		while race.frame<650:
			if start<0 and b.advancing and (race.me.s-b.s)*R.METRES<=trigger:
				start=race.frame
			var t:=race.frame-start
			var key:=R.PACE_UP if start>=0 and t<taps*2 and t%2==0 else 0
			race.step(key,key)
			if b.yielding_to==0: held=true
			if taps==4 and race.cut_count>0: break
			if taps==6 and held and b.following and b.offset<R.MERGE_OFFSET: break
		assert(start>=0 and b.style==1 and race.me.yielding_to<0)
		if taps==4:
			assert(not held and race.front_lid==b.group and race.cut_count==1)
			assert(race.field[8].s-race.me.s>=R.GAP)
		else:
			assert(held and race.my_held_rival and b.energy>0.4)
			assert(b.following and b.offset<R.MERGE_OFFSET and race.field[2].s-b.s>=R.GAP)
	print("PASS controlled pressure, clear the whole line or fall behind its tail with reserves")

func _sweep_plan():
	race.draw_field(16)
	var b:=race.field[6]
	assert(b.style==1)
	var ready:=false
	while not b.sprinting and race.frame<1500:
		race.step(0)
		if ready: assert(b.winding or b.sprinting)
		if b.winding: ready=true
		if b.following: assert(b.target*R.KMH_PER_UNIT<60.0)
	assert(ready and b.sprinting and b.s<=R.FINAL_BACK)
	# 上昇中の別線の3番手を追って外に動かない。
	race.reset(1)
	race.pacer=false
	race._start_rise(race.field[3])
	for i in [3,4,5]: race.field[i].offset=R.PACK_OFFSET+1.0
	race._cpu_target(b,race.riders)
	assert(b.steer<=0)
	# 追走したい車輪の真後ろが埋まったら外並走を解消する。
	race.reset(1)
	race.pacer=false
	b.s=race.field[1].s
	b.offset=R.PACK_OFFSET+R.PASS_WIDTH
	for other in race.field: other.v=R.CRUISE
	for tick in R.FPS:
		race._cpu_target(b,race.riders)
	assert(b.yielding_to==0 and not b.following)
	assert(race._yield_speed(b)<b.v)
	print("PASS sweep preparation, conserving, avoiding a moving line and a closed gap")

func _contested_lines():
	race.draw_field(42)
	for idx in [0,1,2]:
		race.reset(idx)
		var inside:=race.field[0]
		var outside:=race.field[6]
		var trigger:=2.0 if idx==0 else 6.0
		while race.frame<580 and (not outside.advancing or inside.s-outside.s>trigger):
			race.step(0)
		assert(outside.advancing and race.pacer and inside.s>=outside.s)
		# 先頭の一踏みと、番手・3番手からの突っ張り指示を実際の操作で再現。
		var press:=R.PACE_UP if idx==0 else R.ACTION
		race.step(press,press)
		assert(not race.pacer and race.contest_ticks==1)
		for tick in 45:
			race.step(0)
			assert(outside.advancing and outside.yielding_to<0 and race.cut_count==0)
			for i in [1,2,7,8]:
				var follower:=race.field[i]
				var mate:=race.field[i-1]
				assert(follower.following and absf(mate.s-follower.s-R.WHEEL)<0.65)
				if follower==race.me: assert(race.follow_target==mate)
		if idx==0:
			# ペース3だけなら、外がライン全員を通してから合流できる。
			for tick in 75:
				race.step(0)
				if race.cut_count>0: break
			assert(race.cut_count==1 and race.front_lid==2)
			assert(race.field[8].s-inside.s>=R.GAP and inside.yielding_to<0)
		else:
			# 手動で引く操作をした場合は、味方への追走を強制しない。
			race.step(R.EASE,R.EASE)
			assert(not race.me.following and not race.follow_target)
	# 早めに合わせれば押し返せる。負けた外の先頭がすぐ番手へ入らない。
	race.reset(1)
	assert(race.contest_ticks==0 and race.losing_ticks==0)
	race.step(R.ACTION,R.ACTION)
	while race.frame<580 and race.team_order!=R.Order.HOLD: race.step(0)
	assert(race.team_order==R.Order.HOLD)
	for tick in R.FPS*3:
		race.step(0)
		assert(race.follow_target==race.field[0] and race.field[2].following)
	assert(race.cut_count==0 and race.field[6].yielding_to==0)
	print("PASS contested lines, outside pass, early hold, wheel spacing and manual release")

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
			b.s+=R.FINISH-160-(R.START_S-25)
			b.prev_s=b.s
		race.step(R.ACTION,R.ACTION)
		assert(h.sprinting and h.sprint and is_equal_approx(race._lead(h,race.riders),h.max_sp))
		assert(race.team_order==R.Order.NONE)
	print("PASS single button: hold, cut, early attack, late sprint, all lines and both slots")
