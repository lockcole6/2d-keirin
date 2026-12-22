extends RefCounted
# 位置取り、進路、踏み切りの判断。状態は変更せず、レースと操作ヒントから共有する。
const R=preload("res://riding.gd")
const SWEEP_RANGE:=R.LAP*0.54

# 捲り型は先に外を走り続けず、前との距離に応じて加速の準備を始める。
static func prepare_sweep(gap:float) -> float:
	return SWEEP_RANGE+R.LAP*0.13+minf(gap*2.0,48.0)

static func rise_priority(b:R.Bike,front:R.Bike,guide:R.Bike,remaining:float,rank:int) -> float:
	# 打鐘後の捲り型は、位置取りのために脚を使わず助走を待つ。
	if b.style==1 and remaining<=R.JAN_REM: return 0.0
	var gap:=front.s-b.s
	# 上昇して前に入るまでの時間と消耗を概算。逃げを打つ余地を残す。
	var pace:=guide.v if guide else front.v
	var rise_speed:=(guide.v if guide else R.CRUISE)+R.RISE_DELTA
	var gain:=rise_speed-pace
	if gain<0.15: return 0.0
	var ticks:=(gap+R.WHEEL)/gain+24.0
	var fuel:=b.st-ticks*R._effort(rise_speed)
	if fuel<0.35*b.st_max: return 0.0
	var settle:=(0.73 if b.style==0 else 0.83)+b.patience*0.43
	if remaining-ticks*pace<R.LAP*settle: return 0.0
	# 後方で待つほど動きたくなる。捲り型は中団で脚を残しやすい。
	var wait:=b.patience*84.0+(20.0 if b.style==1 else 0.0)
	if rank==1: wait+=46.0
	return b.rear_wait+minf(18.0,gap*0.55)-wait

# 位置取りの追走で最高速まで使わない。風よけの中なら多少の踏み増しを許す。
static func chase_limit(b:R.Bike) -> float:
	var reserve:=smoothstep(0.16,0.51,b.energy)
	return lerpf(R.DRAIN_START,(55.0+3.0*b.shelter)/R.KMH_PER_UNIT,reserve)

# Candidate paths run just clear of each wheel. Reject closed gaps and
# choose the least lateral travel, preferring the inside on a tie.
static func opening(b:R.Bike, active:Array[R.Bike], reach:float, mate:R.Bike=null) -> float:
	var candidates:Array[float]=[]
	var obstacles:Array[R.Bike]=[]
	var obstructed:=false
	for o in active:
		if o==b or o==mate or o.s-b.s>reach or o.s-b.s< -R.GAP-0.45: continue
		obstacles.append(o)
		if o.s>b.s and absf(o.offset-b.offset)<R.SIDE_GAP:
			obstructed=true
		candidates.append(o.offset-R.PASS_WIDTH)
		candidates.append(o.offset+R.PASS_WIDTH)
	if not obstructed: return b.offset
	var best:=b.offset
	var cost:=INF
	for x in candidates:
		if x<R.INNER or x>R.OUTER: continue
		var travel:=absf(x-b.offset)
		if travel>cost+0.00001: continue
		var free:=true
		for o in obstacles:
			var beside:=absf(o.s-b.s)<R.GAP+0.45 and absf(o.offset-b.offset)>=R.SIDE_GAP
			if absf(o.offset-x)<R.SIDE_GAP or (beside and (o.offset-b.offset)*(o.offset-x)<0):
				free=false
				break
		if free and (travel<cost-0.00001 or x<best):
			best=x
			cost=travel
	return best

# 後方から詰める距離と、後ろから迫る先頭が並ぶまでの時間を比較する。
static func must_launch(b:R.Bike,field:Array[R.Bike],pacer:bool,bell:bool,instructed:bool) -> bool:
	if pacer or b.tired or b.st<=0: return false
	var rem:=R.FINISH-b.s
	if rem>R.LAP*1.25: return false
	var reach:=R._range_left(b)
	if b.slot!=0 or not bell: return rem<=reach
	var lead_gap:=0.0
	var threat:=0.0
	var defending_ahead:=false
	for i in R.LEADERS:
		var o:=field[i]
		if o==b or o.dq or o.finished: continue
		var behind:=b.s-o.s
		if behind<0:
			if behind> -R.WHEEL*2 and o.v>R.RISE_SPEED: defending_ahead=true
			lead_gap=maxf(lead_gap,-behind)
			continue
		var closing:=o.v*R.corner_factor(o.s,o.offset)-b.v*R.corner_factor(b.s,b.offset)
		if closing>0.07:
			# 同じ車間でも速度差が大きければ、並ばれるまでの時間は短い。
			var reaction:=lerpf(55.0,12.0,b.patience)
			threat=maxf(threat,1.0-smoothstep(9.0,reaction,behind/closing))
	# 前が空いていても待ち過ぎれば加速が間に合わない。後方では
	# 前のラインを越える時間も必要なので、脚を使い切る危険を受け入れる。
	if not instructed and defending_ahead and b.advancing and rem<R.LAP*1.06:
		return true
	# 打鐘後の自力捲りは最終B線の手前を目安にする。指示や踏み合いの判断は優先。
	if b.style==1 and lead_gap>0 and not instructed:
		# 助走中の消耗で仕掛けの目標がゴール側へ逃げ続けないようにする。
		var launch:=minf(reach,SWEEP_RANGE)+minf(lead_gap*3.0,65.0)
		if b.winding:
			launch=maxf(launch,R.FINISH-R.FINAL_BACK+minf(lead_gap*3.0,100.0))
		return rem<=launch
	var attack:=reach*(1.0-0.18*b.patience)
	attack+=minf(lead_gap*3.6,reach*0.26)*lerpf(1.0,0.65,b.patience)
	var cover:=reach*lerpf(0.70,1.44-0.72*b.patience,threat)
	return rem<=maxf(attack,cover)
