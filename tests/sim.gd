extends SceneTree
const Race = preload("res://race.gd")
var race:=Race.new()

func _init():
	assert(Race.corner_factor(0,18)==1.0)
	assert(Race.corner_factor(Race.LAP/4,18)<Race.corner_factor(Race.LAP/4,2))
	assert(Race.corner_factor(Race.LAP/4,Race.INNER)>Race.corner_factor(Race.LAP/4,Race.PACK_OFFSET))
	assert(is_equal_approx(Race.STEP_SEC*Race.LAP*10.0,400.0))
	var count:=0
	var cuts:=0
	var replies:=0
	var peak_kmh:=0.0
	for seed_value in [10,11,12,13,14,15]:
		race.draw_field(seed_value)
		var leaders:=[]
		for b in race.field:
			assert(race.riders[b.no-1]==b)
			if b.slot==0: leaders.append(b.style)
			else: assert(b.style==2)
		leaders.sort()
		assert(leaders==[0,0,1])
		for index in 9:
			race.reset(index)
			assert(is_equal_approx(race.me.v*Race.KMH_PER_UNIT,30.0))
			assert(race.guide.s==Race.START_S and is_equal_approx(race.me.s,Race.START_S-(index+1)*Race.WHEEL))
			var prev:=0
			var launch:=-1
			while race.results.is_empty() and race.frame<1700:
				var held:=0
				# 誘導員が残る展開では退避を待つ。追い抜き失格は下で別に検証。
				if race.frame>630 and not race.pacer:
					if launch<0: launch=race.frame
					held=Race.PACE_UP
					if race.frame-launch<15: held|=Race.OUT
				if race.me.s>=Race.FINAL_STRAIGHT:
					held=Race.ACTION if race.frame%5==0 else 0
				elif race.frame in [230,420,910]:
					held|=Race.ACTION
				var last_speed:=race.guide.v
				race.step(held,held&~prev)
				if not race.akaban:
					assert(race.guide.v>=last_speed and race.guide.v<=Race.CRUISE)
					assert(race.guide.v-last_speed<0.006)
					for rider in race.riders:
						if rider==race.me: continue
						var kmh:=rider.v*Race.KMH_PER_UNIT
						assert(kmh>29.6 and kmh<35.8)
				elif race.pacer:
					assert(is_equal_approx(race.guide.v*Race.KMH_PER_UNIT,35.0))
				prev=held
				for r in race.riders:
					assert(r.bank_apex<0)
					assert(r.bank_v2>=0.0 and r.bank_v2<=Race.MAX_BANK_V2+0.00001)
					assert(r.v*r.v<=r.max_sp*r.max_sp+r.bank_v2+0.00001)
					peak_kmh=maxf(peak_kmh,r.v*Race.KMH_PER_UNIT)
					assert(r.st>=0 and r.st<=r.st_max and r.offset>=Race.INNER and r.offset<=Race.OUTER)
					# カントが緩む区間も含め、最小半径から進める距離の上限を計算。
					var radius:=Race.R_C*Race.METRES
					var max_step:=r.v*radius/(radius+(Race.INNER-Race.MEASURE_OFFSET)*Race.LATERAL_M)
					# ハンドル投げの伸びは最初の1フレームが最大。
					if r==race.me and race.throw_frame>=0: max_step+=Race.THROW_REACH*sin(PI*0.5/Race.THROW_PEAK)
					assert(r.s>=r.prev_s and r.s-r.prev_s<=max_step+0.00001)
					assert(absf(r.offset-r.prev_offset)<=0.35001)
					if r.finished: assert(r.time>0 and r.fin_key<=race.frame)
					for other in race.riders:
						if other.no<=r.no or r.dq or other.dq: continue
						assert(absf(other.s-r.s)>=Race.GAP-0.00001 or absf(other.offset-r.offset)>=Race.SIDE_GAP-0.00001)
			assert(race.results.size()==9 and race.bell and race.last_lap and race.gone)
			assert(race.me.finished and not race.me.dq)
			assert(race.back_leader!=null and race.results[0].gap_m<0)
			for place in 9:
				var b:=race.results[place]
				if not b.finished:
					assert(b.closing_time<0)
					continue
				assert(b.back_key>=race.back_leader.back_key and b.back_key<b.straight_key)
				assert(b.straight_key<b.fin_key and b.closing_time>0 and b.closing_time<b.time)
				if place>0: assert(b.gap_m>=0)
				assert(race.winning_move(b).is_empty()==(place>=2))
			if race.cut_count>0: cuts+=1
			if race.cut_count>1: replies+=1
			count+=1
	assert(replies>0)
	print("PASS no planned CPU bank attacks")
	assert(peak_kmh>69.0 and peak_kmh<=sqrt(Race.TOP_SPEED*Race.TOP_SPEED+Race.MAX_BANK_V2)*Race.KMH_PER_UNIT+0.00001)
	print("PASS 30 to 35 km/h guide, peak %.2f km/h"%peak_kmh)
	print(count," races, ",cuts," with a cut, ",replies," with a counter")
	race.reset(1)
	assert(race.guide.offset==Race.PACK_OFFSET and race.me.offset==Race.PACK_OFFSET)
	for i in 120:
		race.step(Race.IN|Race.PACE_UP)
		assert(race.me.s<=race.field[0].s-Race.GAP+0.00001)
	assert(is_equal_approx(race.me.offset,Race.INNER))
	for i in 60: race.step(0)
	assert(is_equal_approx(race.me.offset,Race.PACK_OFFSET))
	print("PASS inside limit, blocked sprint and return to wheel")
	race.reset(0)
	while race.results.is_empty() and race.frame<200:
		race.step(Race.PACE_UP|Race.OUT)
	assert(race.me.dq and race.results.is_empty() and race.frame-race.finish_frame>90)
	while race.results.is_empty() and race.frame<2000: race.step(0)
	assert(race.results.size()==9 and race.results.back()==race.me)
	for rider in race.results:
		assert(rider==race.me or rider.finished)
	print("PASS early disqualification, eight timed finishes")
	race.reset(1)
	var b:=race.me
	var rival:=race.field[3]
	rival.s=b.s
	rival.offset=b.offset+3.5
	race.step(Race.OUT,Race.OUT)
	race.step(0)
	race.step(Race.OUT,Race.OUT)
	assert(b.block_cd==45 and rival.stagger==23)
	assert(absf(rival.offset-rival.prev_offset)<=Race.SIDE_ACCEL+0.00001)
	print("PASS motion and clearance including finish")
	print("PASS disqualification and double tap")
	quit()

