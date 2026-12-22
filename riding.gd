extends RefCounted

# Pyxel_Keirin の1人用レース。作戦・入力は30Hz、走行は距離と速度から算出。
# s は内側基準の距離、offset は走路内の連続座標。
const FPS := 30
const STRAIGHT := 110.0
const R_C := 46.0
const ARC := PI*R_C
const LAP := 2*STRAIGHT+2*ARC
const FINISH := 3*LAP
const METRES := 400.0/LAP
# One v unit is 10 m/s. The simulation clock runs faster than wall time.
const STEP_SEC := METRES/10.0
const KMH_PER_UNIT := 36.0
const LATERAL_M := 0.28
const BEND_COST := 0.60
const LATERAL_COST := 0.80
const MERGE_MARGIN := 0.50
const BANK_ANGLE := 31.0*PI/180.0
const CPU_BANK_ATTACKS := false  # 山下ろしを狙う作戦だけ休止。カントの物理は共通。
# v=1 は10m/s。高低差1mを速度の二乗に換算する。
const GRAVITY_V2 := 2.0*9.81/100.0
const MAX_BANK_V2 := GRAVITY_V2*(OUTER-PACK_OFFSET)*LATERAL_M*sin(BANK_ANGLE)
const CLIMB_COST := 3.5
const SIDE_GAP := 3.0
const SIDE_ACCEL := 0.050
const BRAKE := 0.025
const APPROACH := 0.014
const HEADWAY_TICKS := 15.0
const EMERGENCY_BRAKE := 0.042
const JAN_REM := LAP*1.5-STRAIGHT*0.3
const FINAL_HOME := FINISH-LAP
const FINAL_BACK := FINISH-JAN_REM+LAP
const FINAL_CORNER4 := FINISH-70.0
const FINAL_STRAIGHT := FINISH-STRAIGHT*0.5
const MARK_GAP_M := 6.8
const WHEEL := 5.4
const PASS_WIDTH := SIDE_GAP+0.2
const GAP := 4.85
# Keep the 400 m measurement path fixed when adjusting the rideable width.
const MEASURE_OFFSET := 0.5
const INNER := -0.25
const PACK_OFFSET := 1.25
const MERGE_OFFSET := PACK_OFFSET + SIDE_GAP*0.5
const OUTER := 22.0
const CRUISE := 35.0/KMH_PER_UNIT
const ACCEL_BASE := 40.0/KMH_PER_UNIT
const LEADERS := [0,3,6]
const DECISION_TICKS := 6
const RISE_DELTA := 14.0/KMH_PER_UNIT
const RISE_SPEED := 54.0/KMH_PER_UNIT  # 打鐘後の仕掛け
const TOP_SPEED := 70.0/KMH_PER_UNIT
const TIRED_SP := 33.0/KMH_PER_UNIT
const LEAD_SPRINT := 60.0/KMH_PER_UNIT
const MIN_KMH := [58.0,64.5,67.5]
const MAX_KMH := [60.5,67.5,70.0]
const FADE_FROM := 0.50
const FADE_KMH := 15.0
const DRAIN_START := 41.3/KMH_PER_UNIT
const DRAIN_K := 0.85
const DRAFT_K := 0.4
const BLOCK_MAX_DIFF_KMH := 8.0
const BLOCK_COST := 6.0
const BLOCK_CD := 45
const BLOCK_TAP_WIN := 18
const STAGGER_FRAMES := 24
const IN := 1
const OUT := 2
const PACE_UP := 4
const PACE_KMH := [30.0,35.0,40.0,44.0,48.0,52.0,56.0,60.0,65.0,70.0]
const MAX_PACE := 10
const START_PACE := 1
const START_SPEED := PACE_KMH[START_PACE-1]/KMH_PER_UNIT
const POSITIONING_REM := LAP*2.35
const RUN_UP := LAP*0.16
# 誘導員はバックストレッチの中央から出る。9人とも直線に並び、残り約1000mで始まる。
const START_S := LAP*0.5
# ハンドル投げ。押してから THROW_PEAK フレーム後に最も前へ出て、その後は戻って少し失速する。
const THROW_REACH := 1.5
const THROW_PEAK := 5
const THROW_HOLD_END := 10
const THROW_RECOVER := 6
const THROW_CUE_END := 3
const THROW_LOSS := 0.4
const THROW_READY := 20.0  # ゴールまでこのフレーム数以内なら受け付ける。
const PACE_HOLD := 10
const PACE_REPEAT := 6
const PICKUP_GAP := 14.0
const PICKUP_SIDE := 2.5
const PICKUP_DIFF_KMH := 6.0
const EASE := 8
const ACTION := 16
enum Order { NONE, CUT, HOLD, GO, CANCEL }
const ORDER_NAMES := ["上昇中","前を切れ","突っ張れ","仕掛ける","予約中"]

const NAMES := ["神谷 蓮","黒田 翼","赤城 隼人","青山 陸","片桐 悠","森川 凪","橘 翔太","桜井 岳","紫藤 司"]
const STYLES := ["先行","捲り","追込"]
const LINES := ["A","B","C"]
const POSITIONS := ["先頭","番手","３番手"]
const HINTS := ["長く踏める。仕掛けどころを読もう","前の動きを見て、外から捲ろう","脚をためて、最後の直線で差そう"]

class Bike:
	var no: int
	var group: int
	var slot: int
	var style: int
	var max_sp: float
	var st_max: float
	var launch_margin: float
	var power: int:
		get: return roundi(max_sp/TOP_SPEED*99)
	var endurance: int:
		get: return roundi(st_max/130*99)
	var energy: float:
		get: return st/st_max
	var s := 0.0
	var offset := PACK_OFFSET
	var v := START_SPEED
	var bank_v2 := 0.0  # 下りで得た分。ペダルの設定速度と分けて減衰させる。
	var pedal_speed:float:
		get: return sqrt(maxf(0.0,v*v-bank_v2))
	var bank_apex := -1.0  # CPUが山下ろしを狙うコーナーの中央
	var climbing := false
	var st := 0.0
	var prev_s := 0.0
	var prev_offset := 0.0
	var target := 0.0
	var following := false
	var advancing := false
	var stalled_ticks := 0
	var boxed_ticks := 0
	var rear_wait := 0
	var winding := false
	var patience := 0.0  # 0なら早めに動き、1なら脚をためる。再走では同じ値。
	var yielding_to := -1
	var yield_until := 0
	var conceding := false  # 外で勝負を降りたときは、内の最後尾まで引き切る
	var recovering := false
	var shelter := 0.0
	var shelter_source: Bike
	var draft:bool:
		get: return shelter>=0.9
	var side_draft:bool:
		get: return shelter>0.0 and not draft
	var blocked := false
	var block_cd := 0
	var stagger := 0
	var steer := 0.0
	var side_v := 0.0
	var knock := 0.0
	var tired := false
	var prev_crank := 0.0
	var sprinting := false
	var sprint := false
	var dq := false
	var finished := false
	var fin_key := 0.0
	var home_key := -1.0
	var back_key := -1.0
	var c4_key := -1.0
	var straight_key := -1.0
	var home_lead_ticks := 0
	var hb_ticks := 0
	var bg_ticks := 0
	var wind_ticks_bg := 0
	var shelter_sum_bg := 0.0
	var shelter_from: Array[float] = []
	var gap_m := -1.0
	var closing_time: float:
		get: return (fin_key-back_key)*STEP_SEC if finished and back_key>=0 else -1.0
	var time: float:
		get: return fin_key*STEP_SEC if finished else -1.0
	var spent_at := -1.0
	var crank := 0.0

	func reset(i: int):
		s = START_S-(i+1)*WHEEL
		v = START_SPEED
		bank_v2 = 0.0
		bank_apex = -1.0
		climbing = false
		offset = PACK_OFFSET
		st = st_max
		following = false
		advancing = false
		stalled_ticks = 0
		boxed_ticks = 0
		rear_wait = 0
		winding = false
		yielding_to = -1
		yield_until = 0
		conceding = false
		recovering = false
		shelter = 0.0
		shelter_source = null
		blocked = false
		block_cd = 0
		stagger = 0
		steer = 0
		side_v = 0
		knock = 0
		tired = false
		prev_s = s
		prev_offset = offset
		target = v
		sprinting = false
		sprint = false
		dq = false
		finished = false
		fin_key = 0
		home_key = -1
		back_key = -1
		c4_key = -1
		straight_key = -1
		home_lead_ticks = 0
		hb_ticks = 0
		bg_ticks = 0
		wind_ticks_bg = 0
		shelter_sum_bg = 0.0
		shelter_from.resize(9)
		shelter_from.fill(0.0)
		gap_m = -1
		spent_at = -1
		crank = no*2.1
		prev_crank = crank

# コーナー中央ほど傾斜が強く、直線では平坦。通常の隊列を高さの基準にする。
static func bank_angle(s:float) -> float:
	var x:=absf(fposmod(s,LAP*0.5)-LAP*0.25)
	return BANK_ANGLE*(1.0-smoothstep(ARC*0.14,ARC*0.5,x))

static func bank_height(s:float, offset:float) -> float:
	return maxf(0.0,offset-PACK_OFFSET)*LATERAL_M*sin(bank_angle(s))

static func corner_factor(s:float, offset:float) -> float:
	var x:=fposmod(s,LAP*0.5)
	var bend:=smoothstep(-10.0,10.0,minf(x,LAP*0.5-x)-STRAIGHT*0.5)
	var radius_m:=R_C*METRES
	var width:=(maxf(INNER,offset)-MEASURE_OFFSET)*LATERAL_M
	return radius_m/(radius_m+BEND_COST*bend*width*cos(bank_angle(s)))

# 直後で最大、横並びや遠い車輪ではゼロ。複数の風よけは重ねない。
static func shelter_at(gap:float, side:float, guided:bool) -> float:
	var edge:=5.0 if guided else 4.25
	if gap<=1.0 or gap>=14.0 or side>=edge: return 0.0
	var longitudinal:=smoothstep(1.0,GAP,gap)*(1.0-smoothstep(9.0,14.0,gap))
	var strength:=longitudinal*(1.0-smoothstep(1.6,edge,side))
	return strength if strength>=0.03 else 0.0

static func _forward(b:Bike) -> float:
	return _travel(b,b.v)

static func _travel(b:Bike,speed:float) -> float:
	# Lateral and forward components share one speed budget.
	var lateral:=(b.offset-b.prev_offset)*LATERAL_M*LATERAL_COST/METRES
	var along:=sqrt(maxf(0.0,speed*speed-lateral*lateral))
	return along*corner_factor(b.s+along*0.5,(b.offset+b.prev_offset)*0.5)

static func _effort(speed:float) -> float:
	var base:=DRAIN_START
	var effort:=maxf(0.0,speed*speed*speed-base*base*base)*DRAIN_K/(LEAD_SPRINT*LEAD_SPRINT+LEAD_SPRINT*base+base*base)
	# 60km/hを基準に高速域だけ消費の伸びを抑える。仕掛け距離の見積もりも共通。
	return effort*(1.0-0.12*smoothstep(LEAD_SPRINT,TOP_SPEED,speed))

static func _accel(b:Bike, speed:float, matching_wheel:=false) -> float:
	var accel:=lerpf(0.014,0.006,smoothstep(ACCEL_BASE,b.max_sp,speed))
	if b.style==1 or matching_wheel:
		accel*=1.0+0.16*smoothstep(CRUISE,ACCEL_BASE,speed)*(1.0-smoothstep(RISE_SPEED,b.max_sp,speed))
	return accel

# 踏み始めの加速を含め、風よけなしで走り切れる距離を推定。
static func _range_left(b:Bike) -> float:
	var fuel:=b.st
	var speed:=b.v
	var distance:=0.0
	while speed<b.max_sp:
		speed=minf(b.max_sp,speed+_accel(b,speed))
		fuel-=_effort(speed)
		if fuel<0: break
		distance+=speed
	return (distance+maxf(fuel,0.0)*b.max_sp/_effort(b.max_sp))*b.launch_margin

# Extra spacing required to absorb a closing speed without an abrupt stop.
static func _reserve(rear:Bike, front:Bike) -> float:
	var closing:=maxf(0.0,rear.v-front.v)
	# 横から入るときの余白だけ縮め、急な速度差を吸収する制動距離は残す。
	var margin:=MERGE_MARGIN*maxf(HEADWAY_TICKS*closing,2*closing+closing*closing/(2.0*APPROACH))
	return maxf(margin,closing*closing/(2.0*EMERGENCY_BRAKE))

static func _pace(b:Bike,front:Bike) -> float:
	var gap:=front.prev_s-b.s-GAP
	# Leave two ticks for the tyre gap to settle while braking.
	var free:=maxf(0.0,gap-0.25)
	var closing:=sqrt(4*APPROACH*APPROACH+2*APPROACH*free)-2*APPROACH
	# Compare progress along the inner reference, including the different
	# radii when the two riders are entering or leaving a bend.
	var ahead:=front.s-front.prev_s
	var safe:=(ahead+minf(closing,free/HEADWAY_TICKS))/corner_factor(b.s+b.v*0.5,b.offset)
	if safe<b.target:
		b.target=safe
		if gap<2.0: b.blocked=true
	return safe

# 脚で出した速度に下りの余力を重ねる。追走・ブレーキ・前輪の制約で
# 失った分は捨て、進路が空いたときに再加速させない。
static func _bank_speed(b:Bike, drive:float, safe:float, ceiling:=INF) -> float:
	var limit:=maxf(b.v-EMERGENCY_BRAKE,safe)
	var normal:=minf(drive,limit)
	if b.finished:
		# ゴール後の惰性走行でも、平地上限を超える間は下りの残りとして記録。
		b.bank_v2=minf(b.bank_v2,maxf(0.0,normal*normal-b.max_sp*b.max_sp))
		return normal
	var old_height:=bank_height(b.prev_s,b.prev_offset)
	var along:=minf(_travel(b,normal),maxf(0.0,ceiling-b.s))
	var dh:=bank_height(b.s+along,b.offset)-old_height
	# 余力は空気抵抗で減少。上り返しでは最初にこの余力を消費する。
	var extra:=minf(MAX_BANK_V2,b.bank_v2*0.986-GRAVITY_V2*dh)
	if dh>0.0:
		# 上りで失った速度を同じペースのまま瞬時には取り戻せない。
		if not b.following:
			normal=minf(normal,b.v+maxf(0.0,b.target-b.v)*0.05)
	if extra<=0:
		b.bank_v2=0.0
		return sqrt(maxf(0.0,normal*normal+extra))
	if b.following or b.stagger>0 or b.target<drive-0.001:
		limit=minf(limit,maxf(normal,maxf(b.target,b.v-BRAKE)))
	var speed:=minf(sqrt(normal*normal+extra),limit)
	b.bank_v2=maxf(0.0,speed*speed-normal*normal)
	return speed
