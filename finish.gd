extends RefCounted
# 判定画像は、実際の着順と同じ補間時刻で前輪を止める。シミュレーションには書き戻さない。
const R=preload("res://race.gd")
const PHOTO_GAP:=0.67
const SLOW_TIME:=0.82
const STILL_TIME:=1.3
const REPLAY_TICKS:=6.0
var frames:Array[PackedVector2Array]=[]
var first_frame:=-1
var hold:=0.0
var photo_time:=-1.0
var reviewed:=false
var pair:Array[R.Bike]=[]
var rank:=0
var close_call:=false
var active:bool:
	get: return hold>0 or photo_time>=0
var presenting:bool:
	get: return active or (close_call and not reviewed)

func capture(race):
	if race.me.dq or race.me.s<R.FINISH-32.0: return
	if race.me.finished and race.frame!=race.finish_frame: return
	if frames.is_empty(): first_frame=race.frame
	var frame:=PackedVector2Array()
	for bike in race.riders:
		frame.append(Vector2(bike.s,bike.crank))
	frames.append(frame)
	if frames.size()>12:
		frames.pop_front()
		first_frame+=1
	if race.me.finished:
		rank=race.order.find(race.me)+1
		close_call=rank>1 and race.me.gap_m>=0 and race.me.gap_m<=PHOTO_GAP
		if rank<race.order.size():
			var next:R.Bike=race.order[rank]
			if not next.dq and next.gap_m>=0 and next.gap_m<=PHOTO_GAP: close_call=true
		hold=0.55 if rank==1 and not close_call else 0.32

func advance(delta:float):
	if hold>0: hold=maxf(0.0,hold-delta)
	elif photo_time>=0:
		photo_time+=delta
		if photo_time>=SLOW_TIME+STILL_TIME: photo_time=-1

func dismiss():
	hold=0
	photo_time=-1
	reviewed=true

# 直後の選手が僅差で未着なら、その着順が確定するまで通常の固定ステップで進める。
func check_photo(race)->bool:
	if reviewed or rank==0 or active: return false
	var me:R.Bike=race.me
	var behind:R.Bike=race.order[rank] if rank<race.order.size() else null
	if behind and not behind.dq and not behind.finished and behind.gap_m>=0 and behind.gap_m<=PHOTO_GAP:
		return false
	reviewed=true
	if rank>1 and me.gap_m>=0 and me.gap_m<=PHOTO_GAP:
		pair.assign([race.order[rank-2],me])
	if behind and behind.finished and behind.gap_m>=0 and behind.gap_m<=PHOTO_GAP:
		if pair.is_empty() or behind.gap_m<me.gap_m: pair.assign([me,behind])
	if pair.is_empty() or frames.size()<2 or pair[0].fin_key<first_frame: return false
	photo_time=0
	return true

func sample(b:R.Bike)->Vector2:
	var progress:=clampf(photo_time/SLOW_TIME,0,1)
	var time:=pair[0].fin_key-REPLAY_TICKS*(1.0-progress)-first_frame
	time=clampf(time,0,frames.size()-1)
	var a:=floori(time)
	var z:=mini(a+1,frames.size()-1)
	return frames[a][b.no-1].lerp(frames[z][b.no-1],time-a)
