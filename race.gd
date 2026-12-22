extends "res://riding.gd"

const Strategy=preload("res://line_strategy.gd")

# field は出走表順、riders は車番順。進路を全員分決めてから同時に動かす。
var field: Array[Bike] = []
var riders: Array[Bike] = []
var order: Array[Bike] = []
var results: Array[Bike] = []
var me: Bike
var follow_target: Bike
var eased_from: Bike
var pace_level := START_PACE
var pace_readout := START_PACE
var pace_direction := 0
var pace_ticks := 0
var guide: Bike
var back_leader: Bike
var pacer := true
var gone := false
var frame := 0
var finish_frame := -1
var akaban := false
var red := false
var bell := false
var last_lap := false
var bell_next := -1
var bell_strike := false
var front_lid := -1
var ch_lid := -1
var cut_count := 0
var next_ch_timer := 0
var tap_hist := {}
var block_until := 0
var missed_block := -999
var command_until := 0
var my_blocks := 0
var my_pressure_ticks := 0
var my_held_rival := false
const PRESS_TICKS := 15
var press_dir := 0
var press_left := PRESS_TICKS
var pressed_rider:Bike
var pending_order := Order.NONE
var team_order := Order.NONE
var order_until := 0
var defended_lid := -1
var contest_ticks := 0
var losing_ticks := 0
var throw_frame := -1
var throw_gain := 0.0
var throw_ticks := -1  # ゴールした時点の、投げてからのフレーム数
var throw_at_line := 0.0
var throw_clipped := false
var straight_blocked := 0
var straight_drive := 0
var attack_at := -1.0
var message := ""
var message_until := 0
var rng := RandomNumberGenerator.new()
var replay_seed: int

func _roll() -> float:
	return rng.randf()

func _shuffle(values: Array):
	for i in range(values.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var temp = values[i]
		values[i] = values[j]
		values[j] = temp

func draw_field(seed_value: int):
	rng.seed = seed_value
	field.clear()
	riders.resize(9)
	var numbers := [1,2,3,4,5,6,7,8,9]
	var leaders := [0,0,1]
	_shuffle(numbers)
	_shuffle(leaders)
	for i in 9:
		var b := Bike.new()
		b.no = numbers[i]
		b.group = floori(i/3.0)
		b.slot = i%3
		b.style = leaders[b.group] if b.slot==0 else 2
		b.max_sp=rng.randf_range(MIN_KMH[b.style],MAX_KMH[b.style])/KMH_PER_UNIT
		b.st_max = [107.0,95.0,55.0][b.style]+rng.randf_range(0,15)
		b.launch_margin = rng.randf_range(0.88,0.99)
		field.append(b)
		riders[b.no-1] = b
	replay_seed = rng.randi()
	reset(1)

func load_preset(preset: Dictionary):
	field.clear()
	riders.resize(9)
	var rows: Array = preset["riders"]
	for i in 9:
		var r: Array = rows[i]
		var b := Bike.new()
		b.no = int(r[0])
		b.group = floori(i/3.0)
		b.slot = i%3
		b.style = int(r[1])
		b.max_sp = float(r[2])/KMH_PER_UNIT
		b.st_max = float(r[3])
		b.launch_margin = float(r[4])
		field.append(b)
		riders[b.no-1] = b
	replay_seed = int(preset.get("seed", 1))
	reset(int(preset.get("pick", 1)))

func reset(index: int):
	rng.seed = replay_seed
	back_leader = null
	frame = 0
	finish_frame = -1
	akaban = false
	red = false
	bell = false
	last_lap = false
	bell_next = -1
	bell_strike = false
	front_lid = -1
	ch_lid = -1
	cut_count = 0
	next_ch_timer = 0
	tap_hist = {IN:-9999, OUT:-9999}
	block_until = 0
	missed_block = -999
	command_until = 0
	my_blocks = 0
	my_pressure_ticks = 0
	my_held_rival = false
	press_dir=0
	press_left=PRESS_TICKS
	pressed_rider=null
	pending_order = Order.NONE
	team_order = Order.NONE
	order_until = 0
	defended_lid = -1
	contest_ticks = 0
	losing_ticks = 0
	throw_frame = -1
	throw_gain = 0.0
	throw_ticks = -1
	throw_at_line=0.0
	throw_clipped=false
	straight_blocked=0
	straight_drive=0
	attack_at=-1.0
	message = ""
	message_until = 0
	pacer = true
	gone = false
	guide = Bike.new()
	guide.group = -1
	guide.s = START_S
	guide.offset = PACK_OFFSET
	guide.v = START_SPEED
	guide.prev_s = guide.s
	guide.prev_offset = guide.offset
	me = field[index]
	follow_target = null
	eased_from = null
	pace_level = START_PACE
	pace_readout = START_PACE
	pace_direction = 0
	pace_ticks = 0
	for i in 9:
		field[i].reset(i)
		if field[i].slot==0: field[i].patience=_roll()
	order = field.duplicate()
	results.clear()

func _say(text:String, frames:int):
	message = text
	message_until = frame+frames

func _update_guide(remaining:float):
	guide.prev_s = guide.s
	guide.prev_offset = guide.offset
	guide.prev_crank = guide.crank
	if gone: return
	if pacer:
		# 位置取り前の約64mで30から35km/hへ。以後は退避までこのまま。
		var ramp:=smoothstep(0.0,RUN_UP,POSITIONING_REM+RUN_UP-remaining)
		guide.v = lerpf(START_SPEED,CRUISE,ramp)
	else:
		guide.side_v=move_toward(guide.side_v,-0.35,SIDE_ACCEL)
		guide.offset+=guide.side_v
		gone = guide.offset < -10
	guide.s+=_forward(guide)
	guide.crank+=guide.v*0.22

func _leader(items:Array[Bike], skip_group:=-1) -> Bike:
	var first: Bike
	for b in items:
		if not b.dq and b.group!=skip_group and (not first or b.s>first.s): first=b
	return first

func _leaders_ahead(b:Bike) -> int:
	var count:=0
	for i in LEADERS:
		var other:=field[i]
		if not other.dq and not other.finished and other.s>b.s: count+=1
	return count

# 初手の中団は赤板まで待つ。他のラインが仕掛けたら待ち時間を数え直す。
func _middle_can_move(middle:Bike) -> bool:
	if not red: return false
	for i in LEADERS:
		var other:=field[i]
		if other==middle or other.dq or other.finished: continue
		if other.advancing or other.winding or other.sprinting or other.sprint: return false
		# プレイヤーのペース操作による上昇も見る。
		if other==me and not other.following and other.v>middle.v+2.0/KMH_PER_UNIT:
			return false
	return true

# 位置取りは先頭同士の距離と並びから判断し、見送った場合も再評価する。
func _positioning(active:Array[Bike], remaining:float):
	if not akaban or ch_lid>=0 or remaining<=LAP: return
	if next_ch_timer>0:
		next_ch_timer-=1
		return
	if frame%DECISION_TICKS!=0: return
	var front:=_leader(active)
	var choice:Bike
	var best:=0.0
	for i in LEADERS:
		var b:=field[i]
		if b.dq or b.finished or b.sprinting or b.winding or b.tired or b.yielding_to>=0: continue
		var gap:=front.s-b.s
		if gap<WHEEL:
			b.rear_wait=0
			continue
		var rank:=_leaders_ahead(b)
		if rank==0: continue
		if b==me: continue
		if cut_count==0 and rank==1 and not _middle_can_move(b):
			b.rear_wait=0
			continue
		b.rear_wait+=DECISION_TICKS
		var urgency:=Strategy.rise_priority(b,front,guide if pacer else null,remaining,rank)
		# 初手が同じ判定で重なったら最後方を優先。前を切った後は通常の争いへ。
		if cut_count==0 and rank==2 and urgency>0:
			choice=b
			break
		if urgency>best:
			choice=b
			best=urgency
	if choice: _start_rise(choice)

func _start_rise(choice:Bike):
	choice.advancing=true
	choice.stalled_ticks=0
	choice.boxed_ticks=0
	choice.rear_wait=0
	ch_lid=choice.group
	_say("%sラインが外から上昇！"%LINES[ch_lid],70)

func _end_rise(b:Bike):
	b.advancing=false
	if ch_lid==b.group:
		contest_ticks=0
		losing_ticks=0
		ch_lid=-1
		next_ch_timer=FPS

func _cut(b:Bike):
	if ch_lid>=0: _end_rise(field[ch_lid*3])
	if b.group==me.group and team_order==Order.CUT:
		order_until=frame+FPS
	for i in LEADERS: field[i].rear_wait=0
	cut_count += 1
	next_ch_timer = FPS
	front_lid = b.group
	if pacer:
		pacer = false
		_say("%d番車が前を切った！　誘導員退避"%b.no,80)
	else:
		_say("%d番車が切り返した！"%b.no,60)

func _events(active:Array[Bike], remaining:float):
	# 赤板表示より早く、残り2.35周から主導権争いが始まる。
	red = remaining<=LAP*2
	if not akaban and remaining<=POSITIONING_REM:
		akaban = true
		front_lid = _leader(active).group
		if me.slot==0 and _leaders_ahead(me)==2:
			_say("自分の番！　外から前を狙おう",90)
	# 同一フレームの全員が、同じ主導権・誘導員の状態を見て判断する。
	if akaban and ch_lid>=0:
		var b:=field[ch_lid*3]
		# プレイヤーが先頭で誘導員後ろにいるとき、上昇ラインが横まで並んだら誘導員を退避させて詰まりを防ぐ。
		if pacer and front_lid==me.group and me.slot==0 and not me.dq and not me.finished:
			if b.advancing and b.offset>=MERGE_OFFSET and guide.s-b.s<GAP+4 and b.s>=me.s-0.5:
				pacer=false
				_say("%sラインが上昇！　誘導員退避"%LINES[ch_lid],70)
		if b.advancing and b.offset<MERGE_OFFSET and (not pacer or guide.s-b.s<GAP+4) and _leader(active)==b:
			_cut(b)
	if akaban and me.slot==0 and not me.dq and not me.finished and me.group!=front_lid:
		if (pacer and guide.s-me.s<GAP+4) or (not pacer and me.slot==0 and remaining>LAP):
			var clear:=true
			for o in active:
				if o!=me and o.s>=me.s-2: clear=false
			if clear: _cut(me)
	if not bell and remaining<=JAN_REM:
		bell=true
		pending_order=Order.NONE
		pacer=false
		bell_next=frame
		_say("打鐘！　誘導員退避" if cut_count==0 else "打鐘！",70)
	if bell and remaining<=LAP and not last_lap:
		last_lap=true
		bell_next=-1
		_say("ラスト400 m！",60)
	bell_strike = bell_next>=0 and frame>=bell_next
	if bell_strike:
		var progress := clampf((JAN_REM-remaining)/(JAN_REM-LAP)*1.15,0,1)
		bell_next = frame+maxi(3,int(36-33*progress*progress))

# 速度差の判定は、手動とCPUの両方で候補を絞り込む時点で行う。
static func _block_speed_ok(b:Bike, other:Bike) -> bool:
	return absf(b.v-other.v)*KMH_PER_UNIT<=BLOCK_MAX_DIFF_KMH+0.000001

func try_block(b:Bike, direction:int, opponent:Bike=null) -> bool:
	if b.dq or b.finished or b.block_cd>0 or b.st<BLOCK_COST: return false
	var victim: Bike
	for o in riders:
		if o.dq or o.finished or o.group==b.group or (opponent and opponent!=o): continue
		if not _block_speed_ok(b,o): continue
		var side := (o.offset-b.offset)*direction
		if side>0 and side<4 and absf(o.s-b.s)<7:
			if not victim or absf(o.s-b.s)<absf(victim.s-b.s): victim=o
	if not victim: return false
	b.st = maxf(0,b.st-BLOCK_COST)
	b.block_cd = BLOCK_CD
	# A block deflects the rider over time instead of displacing them in one tick.
	victim.knock = direction
	victim.stagger = STAGGER_FRAMES
	if b==me:
		block_until=frame+30
		my_blocks+=1
	return true

# 前の選手がラインを引く間、番手の斜め後ろに迫った相手だけを狙う。
func _threat(guard:Bike, active:Array[Bike]) -> Bike:
	var threat:Bike
	for o in active:
		if o.dq or o.finished or o.group==guard.group or o.stagger>0: continue
		if o.v<=guard.v+0.045 or not _block_speed_ok(guard,o): continue
		if o.s>guard.s or o.s<guard.s-6: continue
		var side:=absf(o.offset-guard.offset)
		if side<=0.0 or side>=4: continue
		if not threat or o.v>threat.v: threat=o
	return threat

func _guard_in_place(head:Bike, guard:Bike) -> bool:
	if head.dq or head.finished or guard.dq or guard.finished: return false
	if guard.stagger>0 or guard.block_cd>0 or guard.st<BLOCK_COST: return false
	var gap:=head.s-guard.s
	return gap>0 and gap<=14 and absf(head.offset-guard.offset)<=SIDE_GAP

func block_chance() -> bool:
	if me.slot!=0 or frame<command_until or me.s>=FINAL_STRAIGHT: return false
	var guard:=field[me.group*3+1]
	return _guard_in_place(me,guard) and _threat(guard,riders)!=null

func _protect_head(guard:Bike, active:Array[Bike]) -> bool:
	if not _guard_in_place(field[guard.group*3],guard): return false
	var threat:=_threat(guard,active)
	return threat!=null and try_block(guard,1 if threat.offset>guard.offset else -1,threat)

func can_second_tap(action:int, input_frame:int) -> bool:
	return input_frame-tap_hist[action]<=BLOCK_TAP_WIN

func _blocks(active:Array[Bike], pressed:int):
	for b in riders:
		if b.block_cd>0: b.block_cd-=1
	if not me.finished and not me.dq:
		for action in [IN,OUT]:
			if not (pressed&action): continue
			if can_second_tap(action,frame):
				if not try_block(me,-1 if action==IN else 1): missed_block=frame
				tap_hist[action]=-9999
			else:
				tap_hist[action]=frame
	for b in active:
		if b==me or b.slot!=1 or b.s>=FINAL_STRAIGHT or b.st<BLOCK_COST+5: continue
		var head:=field[b.group*3]
		if head!=me and head.sprint: _protect_head(b,active)

# 右ボタンの表示と操作は同じ指示を参照。打鐘からは位置に関係なく仕掛ける。
func team_action() -> Order:
	if me.slot==0 or me.finished or me.dq or me.s>=FINAL_STRAIGHT: return Order.NONE
	var head:=field[me.group*3]
	if head.finished or head.dq or head.sprinting or head.s>=FINAL_STRAIGHT: return Order.NONE
	if pending_order!=Order.NONE: return Order.CANCEL
	if bell: return Order.GO
	if head.advancing or team_order==Order.HOLD: return Order.NONE
	return Order.HOLD if _leaders_ahead(head)==0 else Order.CUT

# 表示も実走も同じ判断を使う。ここでは状態を変えない。
func attack_hint() -> String:
	var head:=field[me.group*3]
	if head.tired or head.st<=0 or head.stagger>0: return "今は動けない"
	return "全力で" if _must_launch(head,true) else "先に踏む"

func _challenger(head:Bike) -> Bike:
	for i in LEADERS:
		var rival:=field[i]
		if rival==head or rival.dq or rival.finished: continue
		var gap:=head.s-rival.s
		if gap>=0 and gap<=WHEEL*3 and (rival.advancing or rival.sprinting or rival.winding or rival.v>head.v+0.05):
			return rival
	return null

func _order_attack(active:Array[Bike], pressed:int):
	var head:=field[me.group*3]
	var tapped:=bool(pressed&ACTION)
	var order:=pending_order
	if tapped:
		order=team_action()
		if order==Order.CANCEL:
			pending_order=Order.NONE
			_say("指示の予約を解除",FPS)
			return
	if order==Order.NONE: return
	pending_order=Order.NONE
	if head.finished or head.dq or head.s>=FINAL_STRAIGHT or head.sprinting: return
	if head.tired or head.st<=0 or head.stagger>0:
		_say("先頭が動けません",FPS)
		return
	if order==Order.GO:
		if head.advancing: _end_rise(head)
		team_order=Order.GO
		head.sprinting=true
		_say("%d番車に仕掛けを指示！"%head.no,FPS)
		return
	if order==Order.HOLD:
		if _leaders_ahead(head)>0:
			_say("前に出られた！",FPS)
			return
		var challenger:=_challenger(head)
		if not akaban or not challenger:
			pending_order=order
			if tapped: _say("突っ張りを予約",FPS)
			return
		head.yielding_to=-1
		team_order=Order.HOLD
		defended_lid=challenger.group
		order_until=frame+FPS*3
		_say("%d番車が突っ張る！"%head.no,FPS)
		return
	if _leader(active)==head and not head.advancing: return
	if not akaban or (ch_lid>=0 and ch_lid!=head.group):
		pending_order=order
		if tapped: _say("前切りを予約",FPS)
		return
	head.yielding_to=-1
	head.winding=false
	team_order=order
	if not head.advancing: _start_rise(head)

func _update_order():
	var head:=field[me.group*3]
	if head.dq or head.finished or head.s>=FINAL_STRAIGHT or head.tired or (head.sprinting and team_order!=Order.GO):
		team_order=Order.NONE
		pending_order=Order.NONE
		return
	if team_order==Order.NONE: return
	# 高速の仕掛けが誘導員に追いつく前に退避させる。退避中の接触判定は残す。
	if pacer and akaban and team_order==Order.HOLD and guide.s-head.s<WHEEL*3:
		pacer=false
		_say("誘導員退避　突っ張り！",FPS)
	if team_order==Order.HOLD and frame>=order_until:
		if ch_lid>=0 and ch_lid==defended_lid:
			var challenger:=field[ch_lid*3]
			if head.s-challenger.s>=WHEEL and head.v>=challenger.v:
				_give_way(challenger,head,true)
				if head.group==me.group: my_held_rival=true
				_say("突っ張り成功！",FPS)
		team_order=Order.NONE
	elif not head.advancing and team_order==Order.CUT and frame>=order_until:
		team_order=Order.NONE


func _action(active:Array[Bike], pressed:int):
	if me.dq or me.finished: return
	var tapped:=bool(pressed&ACTION)
	if me.s>=FINAL_STRAIGHT:
		if tapped and throw_ready(): throw_frame=frame
		return
	if me.slot!=0:
		_order_attack(active,pressed)
		_update_order()
	elif tapped and frame>=command_until:
		command_until=frame+BLOCK_CD
		var guard:=field[me.group*3+1]
		if _protect_head(guard,active):
			block_until=frame+FPS
			my_blocks+=1
			_say("番手がブロック成功！",FPS)
		else:
			missed_block=frame
			_say("ブロック空振り" if _guard_in_place(me,guard) else "番手が動けません",FPS)


# 今の速度でゴール線に届くまでのフレーム数。
func ticks_to_line() -> float:
	return (FINISH-me.s)/maxf(me.v,0.1)

func throw_ready() -> bool:
	return throw_frame<0 and not me.dq and not me.finished and me.s>=FINAL_STRAIGHT and ticks_to_line()<=THROW_READY

func throw_window() -> bool:
	var ticks:=ticks_to_line()
	return throw_ready() and ticks>=THROW_CUE_END and ticks<=THROW_HOLD_END

func throw_success() -> bool:
	return me.finished and throw_at_line>=THROW_REACH*0.8

# 投げた勢いは位置に直接加える。前輪の制約は通すので、真後ろからは前に出られない。
func _throw_step(ceiling:float) -> float:
	if throw_frame<0: return 0.0
	var t:=frame-throw_frame+1
	if t<=THROW_PEAK:
		var push:=THROW_REACH*(sin(PI*0.5*t/THROW_PEAK)-sin(PI*0.5*(t-1)/THROW_PEAK))
		if ceiling-me.s<push: throw_clipped=true
		push=clampf(push,0.0,maxf(0.0,ceiling-me.s))
		throw_gain+=push
		return push
	if t<=THROW_HOLD_END or t>THROW_HOLD_END+THROW_RECOVER: return 0.0
	var loss:=0.0 if (throw_clipped and throw_gain<=0.001) else THROW_LOSS
	var back:=(throw_gain+loss)/(THROW_HOLD_END+THROW_RECOVER-t+1)
	throw_gain-=back
	return -back

# 前が塞がっているときに空いている側。0なら進路は開いているか、どちらにも出られない。
func open_side() -> int:
	if me.finished or me.dq or me.s<FINAL_STRAIGHT-45.0: return 0
	var active:Array[Bike]=[]
	for b in riders:
		if not b.dq and not b.finished: active.append(b)
	var lane:=Strategy.opening(me,active,GAP+10.0)
	return 0 if is_equal_approx(lane,me.offset) else int(signf(lane-me.offset))

func _give_way(b:Bike, head:Bike, concede:=false):
	b.conceding=concede
	b.boxed_ticks=0
	b.winding=false
	b.yielding_to=head.group
	b.yield_until=frame+FPS*4
	if b.advancing:
		_end_rise(b)
		if b.group==me.group and team_order==Order.CUT: team_order=Order.NONE

# 内の先頭が踏み返したら、外のラインも出切るか、明確に離されるまで踏む。
func _contest(buttons:int):
	if ch_lid<0 or front_lid<0 or ch_lid==front_lid: return
	var outside:=field[ch_lid*3]
	var inside:=field[front_lid*3]
	if inside.dq or inside.finished or inside.s>=FINAL_STRAIGHT: return
	var gap:=inside.s-outside.s
	if contest_ticks==0:
		if gap>WHEEL*3 or gap< -WHEEL or absf(inside.offset-outside.offset)<SIDE_GAP-0.00001: return
		var manual:=inside==me and (buttons&PACE_UP or (not me.following and pace_level>=3))
		var ordered:=inside.group==me.group and team_order==Order.HOLD
		if not manual and not ordered and not _hold_position(inside): return
		# 手動で踏み返す場合も指示と同じく誘導員を退避させる。
		if pacer and manual and akaban:
			pacer=false
			_say("誘導員退避　突っ張り！",FPS)
	contest_ticks+=1
	var losing:=gap>=WHEEL and _forward(inside)>_forward(outside)
	losing_ticks=losing_ticks+1 if losing else 0
	if losing_ticks>=FPS/2 and contest_ticks>=FPS and not outside.sprinting:
		_concede_rise(outside,inside)

func _concede_rise(outside:Bike,inside:Bike):
	if contest_ticks>0 and inside.group==me.group and (inside==me or team_order==Order.HOLD):
		my_held_rival=true
		if team_order==Order.HOLD: _say("突っ張り成功！",FPS)
	_give_way(outside,inside,true)

# 記録するのは先頭同士が実際に入れ替わったときだけ。車番順には依存しない。
func _record_passes():
	for i in LEADERS:
		var b:=field[i]
		if b==me or b.dq or b.sprinting or b.winding or b.yielding_to>=0 or b.bank_apex>=0 or b.s>=FINAL_STRAIGHT: continue
		if b.group==me.group and team_order==Order.HOLD: continue
		for j in LEADERS:
			var o:=field[j]
			if o==b or o.dq or o.finished: continue
			if o.prev_s<=b.prev_s and o.s>b.s:
				if b.advancing and o.group==front_lid: continue
				if _hold_position(b):
					b.yielding_to=-1
					continue
				_give_way(b,o)

func _line_tail(head:Bike) -> Bike:
	var tail:=head
	for k in [1,2]:
		var next:=field[head.group*3+k]
		if next.dq or next.finished or next.s>tail.s or tail.s-next.s>15: break
		tail=next
	return tail

# 離れた選手を延々と待たず、つながっている最後尾が前に入れるまで引く。
func _yield_tail(b:Bike) -> Bike:
	if b.yielding_to<0: return null
	var tail:=field[b.yielding_to*3]
	if b.s<FINAL_STRAIGHT and not tail.dq and not tail.finished and (tail.s>b.s or b.conceding) and frame<b.yield_until:
		tail=_line_tail(tail)
		if tail.s-b.s<WHEEL: return tail
		# 最後尾の直後を別線が埋めていたら、再加速して併走せず、その列の後ろへ。
		if b.conceding and b.offset>=MERGE_OFFSET:
			for o in field:
				if o.group==b.group or o.group==tail.group or o.dq or o.finished: continue
				if o.offset>b.offset-SIDE_GAP+0.00001 or absf(o.s-b.s)>=GAP: continue
				var head:=field[o.group*3]
				if head.dq or head.finished or head.v<b.v-3.0/KMH_PER_UNIT: continue
				var next_tail:=_line_tail(head)
				if next_tail.s-b.s>=WHEEL: continue
				_give_way(b,head,true)
				return next_tail
	b.yielding_to=-1
	return null

# 引く間は番手を追い直さず、相手の最後尾が入るまで元の進路を保つ。
func _yield_speed(b:Bike) -> float:
	# 高速でも一車身以上離されて引くと決めた後は、すぐ番手に飛びつかない。
	var beaten:=b.yielding_to>=0 and field[b.yielding_to*3].s-b.s>=WHEEL
	if b==me or b.slot!=0 or b.s>=FINAL_STRAIGHT or (_hold_position(b) and not beaten and not b.conceding):
		b.yielding_to=-1
		return INF
	var tail:=_yield_tail(b)
	if tail:
		# 内側の選手がコーナーで追いつかないよう、走路に沿った進み方で比較する。
		var pace:=tail.v*corner_factor(tail.s,tail.offset)/corner_factor(b.s,b.offset)
		var space:=WHEEL-(tail.s-b.s)
		var drop:=clampf(0.08+space*0.075,0.09,0.33)
		if b.conceding or (beaten and b.offset>tail.offset+SIDE_GAP-0.00001):
			return maxf(27.0/KMH_PER_UNIT,minf(b.v,pace-minf(drop,9.0/KMH_PER_UNIT)))
		return maxf(27.0/KMH_PER_UNIT,minf(pace-drop,maxf(b.v,CRUISE)))
	# 誘導員の後ろで並んだまま両者が頭打ちになる前に、内側が少し緩める。
	if pacer and ch_lid>=0 and ch_lid!=b.group:
		var challenger:=field[ch_lid*3]
		if guide.s-challenger.s<GAP+4 and absf(b.s-challenger.s)<4:
			return guide.v-0.18
	return INF

static func _aim(b:Bike, desired:float, limit:float) -> float:
	return clampf((desired-b.offset)*0.32,-limit,limit)

# 自動追走に入るときだけ横ずれと速度差を見る。前の車を飛び越えて選ばない。
func _pick_wheel(b:Bike, others:Array[Bike]) -> Bike:
	var nearest:Bike
	for o in others:
		var gap:=o.s-b.s
		if gap<=0.5 or gap>=PICKUP_GAP or absf(o.offset-b.offset)>PICKUP_SIDE: continue
		# 前を切られた先頭が、無操作のまま相手の番手へ割り込まないようにする。
		if b==me and b.slot==0 and o!=guide and o.group!=b.group and o.slot==0:
			var mate:=field[o.group*3+1]
			if not mate.dq and not mate.finished and mate.offset>=MERGE_OFFSET and absf(mate.s-b.s)<GAP+2.5:
				continue
		if not nearest or o.s<nearest.s: nearest=o
	if not nearest or nearest==eased_from: return null
	if absf(nearest.v-b.v)*KMH_PER_UNIT>PICKUP_DIFF_KMH+0.000001: return null
	return nearest

# 追走中の相手は横ずれや速度差で取り替えない。表示と入力解除時で共有する。
func _release_wheel(b:Bike, others:Array[Bike]) -> Bike:
	if follow_target and follow_target in others:
		var gap:=follow_target.s-b.s
		if gap>0.5 and gap<40: return follow_target
	return _pick_wheel(b,others)

func release_target() -> Bike:
	if me.finished or me.dq: return null
	var others:Array[Bike]=[]
	for o in riders:
		if o!=me and not o.dq and not o.finished: others.append(o)
	if pacer: others.append(guide)
	return _release_wheel(me,others)

# 低速域は全員共通。上の4段階は各選手の最高速度に合わせる。
static func _pace_speed(b:Bike, level:int) -> float:
	var kmh:float=PACE_KMH[level-1]
	if level<=6: return kmh/KMH_PER_UNIT
	return lerpf(52.0/KMH_PER_UNIT,b.max_sp,(kmh-52.0)/18.0)

# 選手ごとの設定速度へ逆変換。段階の境界付近では細かな速度の揺れを吸収。
static func _speed_level(b:Bike, previous:int=0) -> int:
	var lower:=_pace_speed(b,1)
	for level in range(1,MAX_PACE):
		var upper:=_pace_speed(b,level+1)
		var threshold:=(lower+upper)*0.5
		if previous==level: threshold+=0.3/KMH_PER_UNIT
		elif previous==level+1: threshold-=0.3/KMH_PER_UNIT
		if b.v<threshold: return level
		lower=upper
	return MAX_PACE

# 高速の先頭は並ばれても踏み続ける。スタミナが回復域に近いときだけ譲る。
static func _hold_position(b:Bike) -> bool:
	return not b.tired and b.energy>0.08 and _speed_level(b)>=7

func _update_pace_readout():
	if me.following:
		pace_level=_speed_level(me,pace_level)
		pace_readout=pace_level
	elif me.tired or me.stagger>0:
		pace_readout=_speed_level(me,pace_readout)
	elif pace_direction!=0 and pace_ticks>=2:
		pace_readout=_speed_level(me,pace_readout)
		pace_level=pace_readout
	else:
		pace_readout=MAX_PACE if me.sprint else pace_level

func _adjust_pace(b:Bike, direction:int):
	if direction!=pace_direction:
		if pace_direction!=0 and pace_ticks>=2:
			pace_level=_speed_level(b,pace_level)
		pace_direction=direction
		pace_ticks=0
	if direction==0: return
	if pace_ticks==0:
		pace_level=clampi(pace_level+direction,1,MAX_PACE)
	pace_ticks+=1

func _manual_pace(b:Bike, direction:=0) -> float:
	# 押し続けている間は重い物理加速／ブレーキで目標を追い、離した速度帯を維持する。
	if direction>0 and pace_ticks>=2:
		# 最終直線で踏んでいる間は、CPUのスパートと同じ伸びを使う。
		b.sprint=not b.tired and b.st>0 and (b.s>=FINAL_STRAIGHT or _speed_level(b,pace_level)>=MAX_PACE)
		return b.max_sp
	if direction<0 and pace_ticks>=2:
		b.sprint=false
		return START_SPEED
	b.sprint=pace_level==MAX_PACE and not b.tired and b.st>0
	return _pace_speed(b,pace_level)

func _player_target(b:Bike, others:Array[Bike], buttons:int) -> float:
	var steering:=bool(buttons&(IN|OUT))
	var direction:=int(bool(buttons&PACE_UP))-int(bool(buttons&EASE))
	_adjust_pace(b,direction)
	b.following=false
	b.sprint=false
	if eased_from and (eased_from not in others or eased_from.s<=b.s or eased_from.s-b.s>=PICKUP_GAP):
		eased_from=null
	if steering or direction>0:
		eased_from=null
	elif direction<0 and not eased_from:
		eased_from=follow_target if follow_target else _pick_wheel(b,others)
	if steering:
		b.steer=0.35*(int(bool(buttons&OUT))-int(bool(buttons&IN)))
	if steering or direction!=0:
		follow_target=null
		return _manual_pace(b,direction)
	follow_target=_release_wheel(b,others)
	if follow_target: return _follow(b,follow_target)
	return _manual_pace(b)

# Positioning moves finish at the front. Save the full effort for the run home.
func _advance(b:Bike, active:Array[Bike]) -> float:
	var rival:=_leader(active,b.group)
	var pace:=guide.v if pacer else CRUISE
	# 前輪だけ出た段階で緩めると、内へ戻れず番手もブレーキを踏んでしまう。
	var contest:=contest_ticks>0 and b.group==ch_lid
	var clearance:=WHEEL if rival==me or (b.group==me.group and team_order==Order.CUT) else 0.0
	if contest or (rival==me and not pacer):
		# 内が譲らないときは、自分のラインの最後尾まで通してから内に戻る。
		clearance=WHEEL+b.s-_line_tail(b).s
	var ahead:=not rival or b.s-rival.s>clearance
	var desired:=PACK_OFFSET+4.5
	var target:=minf(b.max_sp,pace+RISE_DELTA)
	if ahead:
		desired=PACK_OFFSET
		target=pace
		if pacer: target+=clampf((guide.s-b.s-WHEEL)*0.06,-0.15,0.3)
	else:
		for o in active:
			if o!=b and o.s>b.s and o.s-b.s<GAP+5 and absf(o.offset-b.offset)<SIDE_GAP:
				desired=maxf(desired,o.offset+3.6)
		# Both leaders can be speed-limited at the guide. Leave space to merge.
		if pacer and guide.s-b.s<GAP+4 and rival.s-b.s<4 and rival!=me:
			target=guide.v+0.06
	if contest:
		var inside:=field[front_lid*3]
		# 最初の踏み合いは抑え、外が追い上げている間は出切るためのもう一踏みを許す。
		var match_speed:=inside.v*corner_factor(inside.s,inside.offset)/corner_factor(b.s,b.offset)
		var cap:=RISE_SPEED
		if contest_ticks>FPS and b.energy>0.20 and b.s>=inside.s-WHEEL:
			cap=minf(b.max_sp,58.0/KMH_PER_UNIT)
		target=minf(cap,maxf(target,match_speed+5.5/KMH_PER_UNIT))
	# 追い上げにかかった時間ではなく、相手に対して実際に詰めているかを見る。
	# 出切った後は、内に戻る途中で減速しても負け扱いにしない。
	if rival and not ahead:
		var gain:=_forward(b)-_forward(rival)
		b.stalled_ticks=b.stalled_ticks+1 if gain<1.0/KMH_PER_UNIT else 0
		var need:=clearance+rival.s-b.s
		var closing:=target*corner_factor(b.s,b.offset)-_forward(rival)
		# 最後尾まで通す余力がないときは、脚を使い切る前に勝負を降りる。
		var fuel:=b.st-need/maxf(closing,0.01)*_effort(target)
		var costly:=contest and contest_ticks>=FPS*2 and need>WHEEL and fuel<b.st_max*0.19
		if b.stalled_ticks>=FPS*2 or (costly and FINISH-b.s>LAP):
			_concede_rise(b,field[rival.group*3])
			var drop:=_yield_speed(b)
			return drop if drop<INF else pace
	else:
		b.stalled_ticks=0
	b.steer=_aim(b,minf(desired,OUTER),0.25)
	return target

func _dash(b:Bike, active:Array[Bike]) -> float:
	b.sprint=not b.tired and b.st>0
	b.sprinting=true
	b.boxed_ticks=0
	b.winding=false
	b.yielding_to=-1
	var desired:=Strategy.opening(b,active,minf(FINISH-b.s,GAP+10.0))
	# 捲り切った後に外を回り続けない。前輪に重なる間は進路を保つ。
	if b.slot==0 and b!=me and b.s<FINAL_STRAIGHT and b.offset>PACK_OFFSET:
		var clear:=true
		for other in active:
			if other!=b and other.group!=b.group and other.s>b.s-WHEEL:
				clear=false
				break
		if clear: desired=PACK_OFFSET
	b.steer=_aim(b,desired,0.35)
	return b.max_sp

func _follow(b:Bike, wheel:Bike) -> float:
	b.following=true
	b.steer=_aim(b,wheel.offset,0.28)
	# Match progress around a bend, leaving merge clearance while offset.
	# 誘導員だけ先に移動済みなので、同じ時点の座標で車間を測る。
	var front_s:=wheel.prev_s if wheel==guide else wheel.s
	var pace:=wheel.v*corner_factor(front_s,wheel.offset)/corner_factor(b.s,b.offset)
	var room:=smoothstep(1.5,SIDE_GAP,absf(wheel.offset-b.offset))*0.8
	return minf(b.max_sp,pace+clampf((front_s-b.s-WHEEL-room)*0.07,-0.22,0.38))

func _support(b:Bike, mate:Bike, active:Array[Bike]) -> float:
	# On the last bend a fresher third rider can line up beside the rear
	# wheel. Match the second rider's pace until the individual sprint.
	if b.slot==2 and mate.slot==1 and b.s>=FINAL_STRAIGHT-30.0 and not b.tired and b.energy>mate.energy+0.05:
		var gap:=mate.s-b.s
		if gap>0.0 and gap<WHEEL*1.5:
			b.following=true
			b.steer=_aim(b,Strategy.opening(b,active,GAP+10.0),0.35)
			var pace:=mate.v*corner_factor(mate.s,mate.offset)/corner_factor(b.s,b.offset)
			return minf(b.max_sp,pace+clampf((gap-WHEEL*0.5)*0.09,-0.25,0.38))
	var target:=_follow(b,mate)
	# Once abreast, wait for clearance before merging onto the original wheel.
	for o in active:
		if o==mate or o==b or o.s>=mate.s or o.s<b.s-GAP-0.45: continue
		if absf(o.offset-mate.offset)>=SIDE_GAP and absf(o.offset-b.offset)>=SIDE_GAP: continue
		if o.s<=b.s and (absf(o.offset-mate.offset)>=SIDE_GAP or absf(o.offset-b.offset)<SIDE_GAP): continue
		b.recovering=true
		var path:=Strategy.opening(b,active,minf(mate.s-b.s,GAP+8.0),mate)
		b.steer=_aim(b,path,0.32)
		break
	return target

func _must_launch(b:Bike, instructed:=false) -> bool:
	return Strategy.must_launch(b,field,pacer,bell,instructed)

# 最後方のままでは先行争いが始まってから届かない。全開の前に外で加速する。
func _wind_up(b:Bike, active:Array[Bike]) -> float:
	if b.slot!=0 or not bell or b.tired: return INF
	var front:=_leader(active)
	var gap:=front.s-b.s
	var rem:=FINISH-b.s
	if not b.winding:
		if b.style==1 and rem>Strategy.prepare_sweep(gap): return INF
		if b.energy<0.4 or gap<WHEEL*1.8: return INF
		if b.style!=1 and front.v>=RISE_SPEED: return INF
		if rem>LAP*(0.89-0.16*b.patience)+minf(4.5*gap,135.0): return INF
		b.winding=true
		b.boxed_ticks=0
	# 捲りの助走は一度始めたら前の加速に合わせ、そのまま本仕掛けにつなぐ。
	if front==b or (front.v>RISE_SPEED and gap<WHEEL*2 and rem<1.30*_range_left(b)):
		return _dash(b,active)
	if b.style!=1 and front.v>RISE_SPEED and gap>=WHEEL*2:
		b.winding=false
		return INF
	var desired:=Strategy.opening(b,active,GAP+10)
	b.steer=_aim(b,desired,0.30)
	if b.style==1:
		# 速い前走者がいる間は風よけで助走する。
		var wheel:=b.shelter_source
		if wheel and b.draft and wheel.v>=RISE_SPEED and wheel.v>=b.v-1.0/KMH_PER_UNIT:
			b.steer=0.0
		return clampf(front.v+3.0/KMH_PER_UNIT,RISE_SPEED,62.0/KMH_PER_UNIT)
	return maxf(RISE_SPEED,front.v)

# 打鐘後、後方の先頭がコーナー手前で外へ上がり、頂点付近から踏み下ろす。
# 明示されたライン指示が優先。1つのコーナーで仕掛けるのは1ライン。
func _bank_attack(b:Bike, active:Array[Bike]) -> float:
	if not bell or pacer or b.slot!=0 or b.tired or b.stagger>0 or b.advancing or (b.group==me.group and team_order!=Order.NONE):
		b.bank_apex=-1.0
		return INF
	if b.bank_apex<0:
		if b.energy<0.38 or b.yielding_to>=0 or b.s<FINISH-LAP-24.0: return INF
		# 残り半周からの登り返しは、下りに入るまで脚を保てる場合に限る。
		if b.s>FINISH-LAP*0.5-24.0 and b.st<60.0: return INF
		var apex:=floorf((b.s+24.0)/(LAP*0.5))*LAP*0.5+LAP*0.25
		if apex-b.s<66.0 or apex>=FINAL_STRAIGHT: return INF
		var front:=_leader(active)
		if front.s-b.s<2.0*WHEEL or (_leaders_ahead(b)<2 and b.style!=1): return INF
		for i in LEADERS:
			if field[i].bank_apex==apex: return INF
		b.bank_apex=apex
	var distance:=b.bank_apex-b.s
	if distance< -ARC*0.47:
		b.bank_apex=-1.0
		return INF
	if distance>14.0:
		if _leaders_ahead(b)==0:
			b.bank_apex=-1.0
			return _dash(b,active)
		b.winding=not b.sprinting
		b.sprint=b.sprinting
		var high:=16.5 if b.style==1 else 14.0
		b.steer=_aim(b,high,0.34)
		return b.max_sp if b.sprinting else RISE_SPEED
	# 横にいる車や、この先追いつく車の外側に寄せる。合流可否は通常の接触判定に任せる。
	var path:=PACK_OFFSET
	for o in active:
		if o==b or o.offset>=b.offset or o.s<b.s-WHEEL or o.s>b.s+WHEEL*3: continue
		path=maxf(path,o.offset+PASS_WIDTH)
	_dash(b,active)
	if b.steer<=0:
		b.steer=_aim(b,minf(path,b.offset),0.35)
	return b.max_sp

# 外で内の番手と並んだまま、入れない前輪を追い続けない。
func _settle(b:Bike, active:Array[Bike]) -> float:
	var inside:Bike
	if b.offset>=MERGE_OFFSET:
		for o in active:
			if o.group==b.group or b.offset-o.offset<SIDE_GAP-0.00001: continue
			if absf(o.s-b.s)<WHEEL and _forward(b)-_forward(o)<2.0/KMH_PER_UNIT:
				if not inside or o.offset>inside.offset: inside=o
	b.boxed_ticks=b.boxed_ticks+1 if inside else 0
	if b.boxed_ticks<FPS: return INF
	var head:=field[inside.group*3]
	if head.dq or head.finished: return INF
	if bell and FINISH-b.s<=Strategy.prepare_sweep(_leader(active).s-b.s) and b.energy>0.18:
		return _dash(b,active)
	_give_way(b,head,true)
	return _yield_speed(b)

func _lead(b:Bike, active:Array[Bike]) -> float:
	if CPU_BANK_ATTACKS:
		var bank_target:=_bank_attack(b,active)
		if bank_target<INF: return bank_target
	if b.sprinting:
		# 同じ「仕掛ける」でも、早ければペース9で出て先頭で8に落ち着く。
		# 踏み切れる距離に入るか相手の圧力が強まれば、そのまま全力に移る。
		if b.group==me.group and team_order==Order.GO:
			if not _must_launch(b,true):
				_dash(b,active)
				return _pace_speed(b,9 if _leaders_ahead(b)>0 else 8)
			team_order=Order.NONE
		return _dash(b,active)
	if b.group==me.group:
		if team_order==Order.HOLD:
			b.steer=_aim(b,PACK_OFFSET,0.2)
			return _pace_speed(b,9)
		if team_order==Order.CUT:
			if b.advancing: return _advance(b,active)
			b.steer=_aim(b,PACK_OFFSET,0.2)
			return CRUISE
	if not b.advancing:
		var pace:=_yield_speed(b)
		if pace<INF: return pace
	if _must_launch(b):
		if b.advancing: _end_rise(b)
		return _dash(b,active)
	if b.advancing: return _advance(b,active)
	var build:=_wind_up(b,active)
	if build<INF: return build
	var settle:=_settle(b,active)
	if settle<INF: return settle
	var wheel:Bike=guide if pacer else null
	for o in active:
		if o==b or o.s-b.s<GAP or (wheel and o.s>=wheel.s): continue
		if absf(o.offset-b.offset)>=SIDE_GAP and o.s-b.s<WHEEL: continue
		# 別線の番手・3番手を追って一緒に外へ上がらない。
		if o.group==b.group or field[o.group*3].advancing: continue
		if o.offset>=MERGE_OFFSET and o.offset-b.offset>SIDE_GAP*0.5: continue
		wheel=o
	# 別線の先頭が横にいる間、追走先が一瞬なくても周回速度まで落とさない。
	if _hold_position(b):
		for i in LEADERS:
			var rival:=field[i]
			if rival!=b and not rival.dq and not rival.finished and rival.s>=b.s and rival.s-b.s<WHEEL:
				return b.v
	if wheel:
		var follow_speed:=_follow(b,wheel)
		return minf(follow_speed,Strategy.chase_limit(b)) if b.slot==0 and wheel!=guide else follow_speed
	b.steer=_aim(b,PACK_OFFSET,0.20)
	return CRUISE

func _cpu_target(b:Bike, active:Array[Bike]) -> float:
	b.following=false
	b.recovering=false
	b.sprint=false
	if b.s>=FINAL_STRAIGHT: return _dash(b,active)
	for k in range(b.slot-1,-1,-1):
		var mate:=field[b.group*3+k]
		if not mate.dq and not mate.finished: return _support(b,mate,active)
	return _lead(b,active)

func _targets(active:Array[Bike], buttons:int):
	for b in active:
		b.shelter=0.0
		b.shelter_source=null
		b.steer=0.0
		var others:Array[Bike]=active.duplicate()
		others.erase(b)
		if pacer: others.append(guide)
		for o in others:
			var gap:=o.s-b.s
			var side:=absf(o.offset-b.offset)
			var gain:=shelter_at(gap,side,pacer)
			if gain>b.shelter:
				b.shelter=gain
				b.shelter_source=o
		if b==me: b.target=_player_target(b,others,buttons)
		else: b.target=_cpu_target(b,active)

# 左右を押し続けて斜め後ろの別線を牽制。位置は直接動かさず、通常の回避と制動を通す。
func _pressure(active:Array[Bike],buttons:int):
	pressed_rider=null
	var dir:=int(bool(buttons&OUT))-int(bool(buttons&IN))
	if dir!=press_dir:
		press_dir=dir
		press_left=PRESS_TICKS
	if dir==0 or me.finished or me.dq or me.stagger>0 or me.block_cd>0: return
	# The input layer has already distinguished steering from short taps.
	if press_left<=0 or me.tired or me.st<0.12 or me.side_v*dir<0: return
	var nearest:=SIDE_GAP+0.65
	for other in active:
		if other.group==me.group or other.stagger>0 or not _block_speed_ok(me,other): continue
		var gap:=me.s-other.s
		var side:=(other.offset-me.offset)*dir
		if gap<=0.0 or gap>=GAP or side<SIDE_GAP-0.00001 or side>=nearest: continue
		nearest=side
		pressed_rider=other
	if not pressed_rider: return
	press_left-=1
	my_pressure_ticks+=1
	me.st-=0.12
	pressed_rider.steer=dir*maxf(0.18,pressed_rider.steer*dir)

func _steer(active:Array[Bike]):
	for b in active:
		b.blocked=false
		if b.finished:
			b.side_v=0.0
			continue
		if b.stagger>0:
			b.steer=b.knock*0.30*smoothstep(0.0,20.0,float(b.stagger))
			b.stagger-=1
		var limit:=sqrt(2.0*SIDE_ACCEL*maxf(0.0,OUTER-b.offset if b.steer>0 else b.offset-INNER))
		b.side_v=move_toward(b.side_v,clampf(b.steer,-limit,limit),SIDE_ACCEL)

	# 牽制中でも車輪が重なる方向へは進めない。外端や他車に挟まれたら止まる。
	for b in active:
		for o in active:
			if b.no>=o.no: continue
			var side:=o.offset-b.offset
			if absf(side)<SIDE_GAP-0.000001: continue
			var dir:=signf(side)
			var left:=maxf(0.0,b.side_v*dir)
			var right:=maxf(0.0,-o.side_v*dir)
			var closing:=left+right
			if closing<=0.0: continue
			var gap:=o.s-b.s
			var need:=_reserve(b,o) if gap>=0 else _reserve(o,b)
			if absf(gap)>GAP+0.45+need: continue
			var space:=maxf(0.0,absf(side)-SIDE_GAP)
			var allowed:=minf(space,sqrt(2*SIDE_ACCEL*space))
			if closing<=allowed: continue
			if left>0: b.side_v*=allowed/closing
			if right>0: o.side_v*=allowed/closing
	for b in active:
		if not gone and absf(guide.s-b.s)<GAP+0.5 and b.offset>=guide.offset+SIDE_GAP:
			b.side_v=maxf(b.side_v,guide.offset+SIDE_GAP-b.offset)
		b.offset=clampf(b.offset+b.side_v,INNER,OUTER)
		b.side_v=b.offset-b.prev_offset

func _move(active:Array[Bike]):
	var movers:Array[Bike]=active.duplicate()
	movers.sort_custom(func(a,b): return a.prev_s>b.prev_s if a.prev_s!=b.prev_s else a.no<b.no)
	for i in movers.size():
		var b:=movers[i]
		var matching_wheel:=false
		# 並走中は同ラインの前走者がこのフレームに進んだ分だけ踏み合わせる。横移動、手動操作、
		# 割り込みへの対処を優先し、加速度・最高速・接触の制約は通常通り通す。
		if contest_ticks>0 and b.slot>0 and b.following and not b.recovering and (b.group==front_lid or b.group==ch_lid):
			var mate:=field[b.group*3+b.slot-1]
			var gap:=mate.prev_s-b.s
			if (b!=me or follow_target==mate) and not mate.dq and gap>=GAP and gap<WHEEL*2 and absf(mate.offset-b.offset)<1.5:
				matching_wheel=b.draft
				var advance:=mate.s-mate.prev_s
				var factor:=corner_factor(b.s+b.v*0.5,b.offset)
				b.target=maxf(b.target,(advance+0.07*(gap-WHEEL))/factor)
		if b.st<=0: b.tired=true
		if b.tired: b.target=minf(b.target,TIRED_SP)
		if b==pressed_rider:
			b.target=minf(b.target,maxf(27.0/KMH_PER_UNIT,b.v-0.006))
		if b.stagger>0: b.target=minf(b.target,maxf(27.0/KMH_PER_UNIT,b.v-0.012))
		if b.finished: b.target=maxf(27.0/KMH_PER_UNIT,b.v-0.01)
		b.target=minf(b.target,b.max_sp)
		var ceiling:=INF
		var safe_speed:=INF
		for j in i:
			var o:=movers[j]
			if absf(o.offset-b.offset)>=SIDE_GAP-0.000001: continue
			safe_speed=minf(safe_speed,_pace(b,o))
			ceiling=minf(ceiling,o.s-GAP)
		# CPU riders stay behind the guide even when moving to the outside.
		var lined_up:=not gone and guide.prev_s>=b.prev_s and absf(guide.offset-b.offset)<SIDE_GAP
		if (pacer and b!=me) or lined_up:
			safe_speed=minf(safe_speed,_pace(b,guide))
			ceiling=minf(ceiling,guide.s-GAP)
		# At high speed, less power is left for acceleration.
		var accel:=_accel(b,b.v,matching_wheel)
		# A sustained effort softens as reserves run down. On the home
		# straight a rider with energy left can accelerate out of the draft.
		if b.s>=FINAL_STRAIGHT and b.sprint:
			accel+=0.0075*smoothstep(0.0,0.24,b.energy)
		if b.sprint or (not b.following and b.target>=PACE_KMH[5]/KMH_PER_UNIT):
			var fade:=1.0-smoothstep(0.0,FADE_FROM,b.energy)
			b.target=minf(b.target,b.max_sp-fade*FADE_KMH/KMH_PER_UNIT)
		var pedal:=b.pedal_speed if not b.finished else b.v
		var drive:=pedal+clampf(b.target-pedal,-BRAKE,accel)
		b.v=_bank_speed(b,drive,safe_speed,ceiling)
		var ds:=_forward(b)
		if b.s+ds>ceiling:
			var allowed:=maxf(0.0,ceiling-b.s)
			b.v*=allowed/maxf(ds,0.00001)
			b.bank_v2=0.0
			ds=allowed
			b.blocked=true
		b.s+=ds
		if b==me and not b.finished:
			# 記録するのは実際に踏み込んだ区間。ゴール後の惰走では上書きしない。
			if b.prev_s>=FINAL_STRAIGHT:
				if b.blocked or (b.sprint and safe_speed<drive-0.001): straight_blocked+=1
				if b.sprint: straight_drive+=1
			if b.sprint and attack_at<0: attack_at=(FINISH-b.prev_s)*METRES
			var prior:=throw_gain
			b.s+=_throw_step(ceiling)
			if throw_frame>=0 and b.s>=FINISH:
				var fraction:=clampf((FINISH-b.prev_s)/maxf(b.s-b.prev_s,0.00001),0.0,1.0)
				throw_at_line=lerpf(prior,throw_gain,fraction)
		if b.finished: continue
		if b.bank_apex>=0 and b.offset>10.5 and b.prev_s<b.bank_apex-14.0 and b.s>=b.bank_apex-14.0:
			_say("%d番車が山下ろし！"%b.no,FPS)
		# Aerodynamic power grows approximately with the cube of speed.
		# Normalize excess effort at the pace of a lead rider's sprint.
		# 追突回避後に確定した位置から、実際に登った高さだけを消費に反映する。
		var climb:=maxf(0.0,bank_height(b.s,b.offset)-bank_height(b.prev_s,b.prev_offset))
		b.climbing=climb>0.008
		var drain:=_effort(b.pedal_speed)
		drain*=lerpf(1.0,DRAFT_K,b.shelter)
		drain+=climb*CLIMB_COST
		if drain>0: b.st=maxf(0.0,b.st-drain)
		else: b.st=minf(b.st_max,b.st+0.067)
		if b.st<=0:
			b.tired=true
			if b.spent_at<0: b.spent_at=(FINISH-b.s)*METRES
		elif b.st>=b.st_max*0.08: b.tired=false

func _rank_before(a:Bike,b:Bike) -> bool:
	if a.dq!=b.dq: return b.dq
	if a.finished!=b.finished: return a.finished
	if a.finished:
		if a.fin_key!=b.fin_key: return a.fin_key<b.fin_key
	elif a.s!=b.s: return a.s>b.s
	return a.no<b.no

# Interpolate the passage within the 30 Hz step, using the same reference
# point on each bike for the final back line, home straight and finish.
func _crossing_key(b:Bike,mark:float)->float:
	return frame-(b.s-mark)/maxf(b.s-b.prev_s,0.00001)

func _check_finish(active:Array[Bike]):
	var crossed:=false
	for b in active:
		if pacer and b==me and b.s>guide.s+1:
			b.dq=true
			b.sprint=false
			b.following=false
			pending_order=Order.NONE
			team_order=Order.NONE
			finish_frame=frame
			continue
		if b.prev_s<FINAL_HOME and b.s>=FINAL_HOME:
			b.home_key=_crossing_key(b,FINAL_HOME)
		if b.prev_s<FINAL_BACK and b.s>=FINAL_BACK:
			b.back_key=_crossing_key(b,FINAL_BACK)
			if not back_leader or b.back_key<back_leader.back_key: back_leader=b
		if b.prev_s<FINAL_CORNER4 and b.s>=FINAL_CORNER4:
			b.c4_key=_crossing_key(b,FINAL_CORNER4)
		if b.prev_s<FINAL_STRAIGHT and b.s>=FINAL_STRAIGHT:
			b.straight_key=_crossing_key(b,FINAL_STRAIGHT)
		if b.s>=FINISH:
			b.finished=true
			b.sprint=false
			b.fin_key=_crossing_key(b,FINISH)
			crossed=true
			if b==me:
				finish_frame=frame
				if throw_frame>=0: throw_ticks=frame-throw_frame+1
	var all_done:=true
	for b in riders:
		if not b.finished and not b.dq: all_done=false
		if not b.dq: b.crank+=b.v*0.22
	order.sort_custom(_rank_before)
	if crossed:
		# Snapshot the following riders at each arrival. A later finisher
		# replaces the previous reference even within the same tick.
		var fraction:=-1.0
		for b in order:
			if b.dq: continue
			if fraction>=0.0:
				b.gap_m=maxf(0.0,FINISH-lerpf(b.prev_s,b.s,fraction))*METRES
			if b.finished and b.prev_s<FINISH:
				fraction=clampf(b.fin_key-(frame-1),0.0,1.0)
	if all_done:
		results=order.duplicate()

# 最終周の主導権（H〜B）・風よけ率・追走相手を毎フレーム記録する。
func _record_move_stats(active:Array[Bike]):
	var front:=_leader(active)
	for b in active:
		if b.s<FINAL_HOME: continue
		if b.s<FINAL_BACK:
			b.hb_ticks+=1
			if b==front: b.home_lead_ticks+=1
		else:
			b.bg_ticks+=1
			b.shelter_sum_bg+=b.shelter
			if b.shelter<0.35: b.wind_ticks_bg+=1
			if b.shelter_source and b.shelter_source.no>0 and b.shelter>=0.3:
				b.shelter_from[b.shelter_source.no-1]+=b.shelter

func _rank_at_home(b:Bike) -> int:
	if b.home_key<0: return -1
	var rank:=0
	for o in riders:
		if o.home_key>=0 and o.home_key<b.home_key: rank+=1
	return rank

func _rank_at_back(b:Bike) -> int:
	var rank:=0
	for o in riders:
		if o.back_key>=0 and o.back_key<b.back_key: rank+=1
	return rank

func _rank_at_c4(b:Bike) -> int:
	var key:=b.c4_key if b.c4_key>=0 else b.straight_key
	var use_c4:=b.c4_key>=0
	var rank:=0
	for o in riders:
		var okey:=o.c4_key if use_c4 else o.straight_key
		if okey>=0 and okey<key: rank+=1
	return rank

func _rank_at_straight(b:Bike) -> int:
	var rank:=0
	for o in riders:
		if o.straight_key>=0 and o.straight_key<b.straight_key: rank+=1
	return rank

func _is_escape_leader(b:Bike) -> bool:
	var home_rank:=_rank_at_home(b)
	var back_rank:=_rank_at_back(b)
	if b.hb_ticks>0 and float(b.home_lead_ticks)/float(b.hb_ticks)>=0.5:
		return home_rank==0 or back_rank==0
	if home_rank>=0:
		return home_rank==0 and back_rank==0
	return back_rank==0

func _shelter_ratio_bg(b:Bike) -> float:
	return b.shelter_sum_bg/float(b.bg_ticks) if b.bg_ticks>0 else -1.0

func _wind_heavy_bg(b:Bike) -> bool:
	return b.bg_ticks>0 and float(b.wind_ticks_bg)/float(b.bg_ticks)>=0.70 and _shelter_ratio_bg(b)<0.25

func _passed_teammate_late(b:Bike) -> bool:
	if b.slot<=0: return false
	var use_c4:=b.c4_key>=0
	var my_key:=b.c4_key if use_c4 else b.straight_key
	for k in range(b.slot-1,-1,-1):
		var mate:=field[b.group*3+k]
		if not mate.finished: continue
		var mate_key:=mate.c4_key if use_c4 else mate.straight_key
		if mate_key>=0 and mate_key<my_key and b.fin_key<mate.fin_key:
			return true
	return false

# 1着は「逃・捲・差」、2着は「逃・捲・差・マ」。
# H〜Bの主導権、4角〜直線の順位変化、最終B〜ゴールの風よけ相手から判定する。
func winning_move(b:Bike)->String:
	if not b.finished or b.back_key<0 or b.straight_key<0: return ""
	var place:=results.find(b)
	if place<0 or place>1: return ""
	var c4_rank:=_rank_at_c4(b)
	var straight_rank:=_rank_at_straight(b)
	var shelter_avg:=_shelter_ratio_bg(b)
	var wind_sweep:=_wind_heavy_bg(b)
	var has_stats:=b.bg_ticks>0
	if place==0:
		# H〜Bで先頭でも、B以降で明確に番手へ下げて脚を溜め、4角〜直線で差し返したなら「差」。
		if not wind_sweep and has_stats and c4_rank>0 and shelter_avg>=0.45:
			return "差"
		if _is_escape_leader(b): return "逃"
		if not wind_sweep and (_passed_teammate_late(b) or (c4_rank>0 and (not has_stats or shelter_avg>=0.35 or straight_rank>0))):
			return "差"
		return "捲"
	# 2着：1着選手との関係と主導権を先に見る。
	var winner:=results[0]
	if _is_escape_leader(b): return "逃"
	var shadowed:=b.bg_ticks>0 and b.shelter_from[winner.no-1]>=maxf(6.0,float(b.bg_ticks)*0.25)
	# 3番手が直線で番手を差して2着になった場合など、1着から直接風よけを受けていなければ「差」。
	if not shadowed and not wind_sweep and _passed_teammate_late(b):
		return "差"
	var close_gap:=b.gap_m>=0.0 and b.gap_m<=MARK_GAP_M
	if close_gap:
		var w_c4:=winner.c4_key if b.c4_key>=0 else winner.straight_key
		var b_c4:=b.c4_key if b.c4_key>=0 else b.straight_key
		var same_line_follow:=b.group==winner.group and b.slot==winner.slot+1 and winner.back_key>=0 and winner.back_key<b.back_key and w_c4>=0 and w_c4<b_c4
		if shadowed or (not has_stats and same_line_follow) or (same_line_follow and shelter_avg>=0.25):
			return "マ"
	if not wind_sweep and (_passed_teammate_late(b) or (c4_rank>1 and (not has_stats or shelter_avg>=0.35 or straight_rank>1))):
		return "差"
	# H〜直線までずっと2位のまま大差でゴールした場合は「捲」ではなく前受け粘りの「逃」。
	if not close_gap and has_stats and _rank_at_home(b)==1 and _rank_at_back(b)==1 and c4_rank==1 and straight_rank==1:
		return "逃"
	return "捲"

# Fixed simulation tick. pressed contains new press edges.
func step(buttons:int, pressed:=0):
	if not results.is_empty(): return
	frame+=1
	var active:Array[Bike]=[]
	var moving:Array[Bike]=[]
	for b in riders:
		b.prev_s=b.s
		b.prev_offset=b.offset
		b.prev_crank=b.crank
		if b.dq: continue
		# Coast through the same collision solver after the finish.
		moving.append(b)
		if not b.finished: active.append(b)
	var remaining:=FINISH-_leader(riders).s
	_update_guide(remaining)
	_events(active,remaining)
	_blocks(active,pressed)
	_action(active,pressed)
	_positioning(active,remaining)
	_contest(buttons)
	# 離してすぐ押し直したタップも、長押しの継続と区別する。
	if pressed&(PACE_UP|EASE): pace_ticks=0
	_targets(active,buttons)
	_pressure(active,buttons)
	_steer(moving)
	_move(moving)
	_record_move_stats(active)
	_update_pace_readout()
	_record_passes()
	_check_finish(active)
