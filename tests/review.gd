extends SceneTree
const Game=preload("res://game.gd")
const R=preload("res://race.gd")
const Sound=preload("res://race_audio.gd")
const Cue=Sound.Cue
var game:=Game.new()
var race:=game.race

func _init():
	call_deferred("check")

func check():
	root.add_child(game)
	game.missions.save_enabled=false
	game.set_process(false)
	race.draw_field(42)
	_audio()
	_wind()
	_hill()
	_moves()
	_missions()
	_feedback()
	_release_marker()
	_pad_taps()
	_input_timing()
	_skip()
	quit()

func _audio():
	var voices:=game.audio.voices
	assert(voices.size()==Cue.size())
	for channel in voices:
		var wave:AudioStreamWAV=channel.stream
		assert(wave.get_length()>0.05)
		var data:=wave.data
		var peak:=0
		for i in range(0,data.size(),2):
			peak=maxi(peak,absi(data.decode_s16(i)))
		assert(peak>300 and peak<32767)
	assert(voices[Cue.BELL].max_polyphony>=ceili(voices[Cue.BELL].stream.get_length()*10))
	assert(voices[Cue.HIT].stream.data!=voices[Cue.FOUL].stream.data)
	game.audio.play(Cue.HIT)
	for i in 10: game.audio.play(Cue.BELL)
	game.audio.crowd(true)
	assert(voices[Cue.BELL].playing and voices[Cue.HIT].playing and voices[Cue.CROWD].playing)
	game.sound=false
	for channel in voices: assert(not channel.playing)
	print("PASS distinct effects, reserved bell, crowd, mute and PCM levels")

func _wind():
	assert(R.shelter_at(0.0,0,true)==0)
	assert(R.shelter_at(14.0,0,true)==0)
	assert(R.shelter_at(R.WHEEL,0,false)==1)
	for guided in [true,false]:
		var side:=R.shelter_at(R.WHEEL,R.SIDE_GAP,guided)
		assert(side>0.0 and side<0.9)
		assert(R.shelter_at(1.1,R.SIDE_GAP,guided)==0)
		var prev:=1.0
		for i in 60:
			var protection:=R.shelter_at(R.WHEEL,i*0.1,guided)
			assert(protection<=prev and protection>=0)
			prev=protection
	var costs:=[]
	for lateral in [0.0,3.0,5.0]:
		race.reset(1)
		race.pacer=false
		race.gone=true
		var head:=race.field[0]
		var b:=race.me
		head.offset+=lateral
		head.prev_offset=head.offset
		head.v=R.LEAD_SPRINT
		b.v=R.LEAD_SPRINT
		race.pace_level=8
		var pair:Array[R.Bike]=[head,b]
		race._targets(pair,R.OUT)
		assert(b.draft==(lateral==0) and b.side_draft==(lateral==3))
		b.target=b.v
		head.target=head.v
		race._move(pair)
		costs.append(b.st_max-b.st)
	assert(is_equal_approx(costs[0]/costs[2],R.DRAFT_K))
	assert(costs[0]<costs[1] and costs[1]<costs[2])
	print("PASS full, partial and absent wind protection ",costs)

func _hill():
	race.reset(1)
	race.pacer=false
	race.gone=true
	var b:=race.me
	var head:=race.field[0]
	b.prev_s=77
	b.s=77
	b.prev_offset=16
	b.offset=16
	head.s=b.s+R.GAP
	head.prev_s=head.s
	head.offset=b.offset
	head.prev_offset=b.offset
	head.v=0
	head.target=0
	b.v=R.START_SPEED
	b.target=b.v
	var pair:Array[R.Bike]=[head,b]
	race._move(pair)
	assert(b.blocked and is_equal_approx(b.s,b.prev_s))
	assert(is_equal_approx(b.st,b.st_max) and not b.climbing and b.bank_v2==0)
	print("PASS no phantom climb at a blocked wheel")

func _set_move_marks(r:R.Bike, home:float, back:float, c4:float, straight:float, fin:float, gap:float):
	r.finished=true
	r.home_key=home
	r.back_key=back
	r.c4_key=c4
	r.straight_key=straight
	r.fin_key=fin
	r.gap_m=gap

func _moves():
	# 1) 逃げ1着＋番手マーク2着（差せなかったワンツー）
	race.reset(1)
	var a:=race.field[0]
	var b:=race.me
	var c:=race.field[3]
	race.results.assign([a,b,c])
	_set_move_marks(a,50,100,180,200,300,-1.0)
	_set_move_marks(b,51,101,181,201,301,1.2)
	_set_move_marks(c,52,102,182,202,302,3.0)
	a.hb_ticks=40; a.home_lead_ticks=40
	b.bg_ticks=80; b.shelter_sum_bg=70.0; b.shelter_from[a.no-1]=70.0
	assert(race.winning_move(a)=="逃" and race.winning_move(b)=="マ")

	# 2) 逃げを直線（4角後）で番手が差し切る → 1着：差 / 2着：逃
	race.results.assign([b,a,c])
	_set_move_marks(b,51,101,181,201,299,-1.0)
	_set_move_marks(a,50,100,180,200,300,0.4)
	assert(race.winning_move(b)=="差" and race.winning_move(a)=="逃")

	# 3) Bの瞬間だけ先頭（H〜Bの主導権なし）は「逃」ではなく「捲」
	race.reset(1)
	a=race.field[0]; b=race.me; c=race.field[3]
	var t3:=race.field[2]
	race.results.assign([a,t3,c])
	_set_move_marks(c,49,102,185,205,305,4.0)
	_set_move_marks(a,55,100,180,200,300,-1.0)
	_set_move_marks(t3,56,101,181,201,301,1.0)
	c.hb_ticks=40; c.home_lead_ticks=26
	a.hb_ticks=40; a.home_lead_ticks=10; a.bg_ticks=80; a.wind_ticks_bg=70; a.shelter_sum_bg=5.0
	t3.bg_ticks=80; t3.shelter_sum_bg=60.0; t3.shelter_from[a.no-1]=55.0
	# 同ライン3番手が先頭の捲りに付いて2着 → マーク
	assert(race.winning_move(a)=="捲" and race.winning_move(t3)=="マ")

	# 4) 別ライン切り替え2着（1着からしっかり風よけ＋近い着差）→ マ
	race.reset(1)
	a=race.field[0]; b=race.me; c=race.field[3]
	race.results.assign([a,c,b])
	_set_move_marks(a,55,100,180,200,300,-1.0)
	_set_move_marks(c,54,101,181,201,301,1.5)
	_set_move_marks(b,56,102,182,202,302,3.0)
	a.hb_ticks=40; a.home_lead_ticks=8; a.bg_ticks=80; a.wind_ticks_bg=68; a.shelter_sum_bg=6.0
	c.bg_ticks=80; c.shelter_sum_bg=60.0; c.shelter_from[a.no-1]=50.0
	assert(race.winning_move(a)=="捲" and race.winning_move(c)=="マ")

	# 5) 同じ後ろ2位でも、1着から離れすぎた大差は「マ」にならない
	c.gap_m=R.MARK_GAP_M+2.0
	assert(race.winning_move(c)!="マ")

	# 6) 番手まくり（4角より前に自力で先頭＋風を切る）→ 1着：捲 / 2着：逃
	race.reset(1)
	a=race.field[0]; b=race.me; c=race.field[3]
	race.results.assign([b,a,c])
	_set_move_marks(a,50,100,182,202,302,2.0)
	_set_move_marks(b,51,101,179,199,299,-1.0)
	_set_move_marks(c,52,102,185,205,305,4.0)
	a.hb_ticks=40; a.home_lead_ticks=38
	b.hb_ticks=40; b.bg_ticks=80; b.wind_ticks_bg=65; b.shelter_sum_bg=10.0
	assert(race.winning_move(b)=="捲" and race.winning_move(a)=="逃")

	# 7) 捲り追い込み（4角〜直線で抜いたが、ほぼ外で風を切り続けた）→ 捲
	race.reset(1)
	a=race.field[0]; b=race.me; c=race.field[3]
	race.results.assign([c,a,b])
	_set_move_marks(a,50,100,180,200,301,0.5)
	_set_move_marks(b,51,101,181,201,303,1.5)
	_set_move_marks(c,56,105,183,202,300,-1.0)
	a.hb_ticks=40; a.home_lead_ticks=40
	c.hb_ticks=40; c.bg_ticks=80; c.wind_ticks_bg=70; c.shelter_sum_bg=4.0
	assert(race.winning_move(c)=="捲" and race.winning_move(a)=="逃")

	# 8) H〜B主導権でもB以降で番手に下げて風よけを使い、直線で差し返した1着 → 差
	race.reset(1)
	a=race.field[0]; b=race.me; c=race.field[3]
	race.results.assign([a,c,b])
	_set_move_marks(a,50,101,181,201,300,-1.0)
	_set_move_marks(c,52,100,180,200,301,0.5)
	_set_move_marks(b,51,102,182,202,302,1.5)
	a.hb_ticks=40; a.home_lead_ticks=24; a.bg_ticks=80; a.shelter_sum_bg=52.0
	assert(race.winning_move(a)=="差")

	# 9) 3番手が番手の風よけを受け、直線で番手を差して2着（1着から直接風よけなし）→ 差
	race.reset(1)
	a=race.field[0]; b=race.me; t3=race.field[2]
	race.results.assign([a,t3,b])
	_set_move_marks(a,50,100,180,200,300,-1.0)
	_set_move_marks(b,51,101,181,201,303,2.2)
	_set_move_marks(t3,52,102,182,202,302,1.5)
	a.hb_ticks=40; a.home_lead_ticks=40
	t3.bg_ticks=80; t3.shelter_sum_bg=60.0; t3.shelter_from[b.no-1]=60.0
	assert(race.winning_move(a)=="逃" and race.winning_move(t3)=="差")

	# 10) 最終H〜直線までずっと2位のまま大差でゴール → 捲ではなく逃
	race.reset(1)
	a=race.field[0]; b=race.me; c=race.field[3]
	race.results.assign([a,c,b])
	_set_move_marks(a,50,100,180,200,300,-1.0)
	_set_move_marks(c,51,101,181,201,305,16.0)
	_set_move_marks(b,52,102,182,202,308,20.0)
	a.hb_ticks=40; a.home_lead_ticks=35
	c.hb_ticks=40; c.home_lead_ticks=5; c.bg_ticks=80; c.wind_ticks_bg=70; c.shelter_sum_bg=5.0
	assert(race.winning_move(a)=="逃" and race.winning_move(c)=="逃")
	print("PASS realistic escape, mark (3rd wheel & switch), pass, sweep, bantemakuri, re-pass, 3rd sashi and wide 2nd")

func _missions():
	var M=preload("res://missions.gd")
	var tracker:=M.new()
	tracker.save_enabled=false
	# タイトル → 上級タブ → 3番手 → 指定車の出走表へ
	game.switch(Game.TITLE)
	assert(game.state==Game.TITLE)
	game.press(Game.HOME_RECTS[1].get_center()+Vector2(0,game.menu_y),0)
	assert(game.state==Game.MISSIONS)
	var shift:=Vector2(0,game.menu_y)
	game.press(game.tier_rect(2).get_center()+shift,0)
	var third_idx:int=M.index_of("third_win")
	game.press(game.mission_tile_rect(third_idx).get_center()+shift,0)
	assert(game.state==Game.MISSIONS and game.mission_cursor==third_idx)
	game.press(Game.MENU_ACTION.get_center()+shift,0)
	assert(game.state==Game.GRID and race.field[game.selected].slot==2)
	assert(game.active_mission.get("id","")=="third_win")
	# 強い逃げ（初）と最弱の逃げ（上）の固定編成を確認
	var easy_esc:Dictionary=M.find_by_id("win_escape")
	game.pick_mission(easy_esc)
	var easy_me:=race.field[game.selected]
	assert(easy_me.style==0 and easy_me.power>race.field[3].power)
	var hard_esc:Dictionary=M.find_by_id("weak_escape")
	game.pick_mission(hard_esc)
	var hard_me:=race.field[game.selected]
	assert(hard_me.style==0 and hard_me.power<race.field[3].power and M.is_weakest_escaper(race))
	# 走り方2タブ確認
	game.open_guide(Game.TITLE)
	assert(game.state==Game.GUIDE and game.guide_tab==0)
	game.press(Vector2(300,80+game.menu_y),0)
	assert(game.guide_tab==1)
	# 通常レースでもトロフィー獲得可（fixed_cleared は未点灯のまま）
	race.load_preset(M.find_by_id("first_win")["preset"])
	race.reset(1)
	var a:=race.field[0]
	var b:=race.me
	var t3:=race.field[2]
	race.results.assign([b,a,t3])
	_set_move_marks(a,50,100,180,200,301,0.3)
	_set_move_marks(b,51,101,181,201,300,-1.0)
	_set_move_marks(t3,52,102,182,202,302,0.8)
	a.hb_ticks=40; a.home_lead_ticks=40
	b.bg_ticks=80; b.shelter_sum_bg=65.0; b.shelter_from[a.no-1]=60.0
	race.my_blocks=1
	race.my_pressure_ticks=3
	var newly:=tracker.evaluate(race,{})
	assert(newly.size()>=5)
	assert(tracker.is_cleared("first_win") and not tracker.is_fixed_cleared("first_win"))
	assert(tracker.is_cleared("win_sashi") and tracker.is_cleared("first_block"))
	assert(tracker.is_cleared("pressure_top") and tracker.is_cleared("line_one_two") and tracker.is_cleared("line_sweep"))
	assert(not tracker.is_cleared("third_win") and not tracker.is_cleared("weak_escape"))
	# 通常クリア後でも、同じ目標を固定レースで達成すれば fixed_cleared が新規点灯する
	var fixed_new:=tracker.evaluate(race,M.find_by_id("first_win"))
	assert(fixed_new.size()==1 and fixed_new[0]["id"]=="first_win")
	assert(tracker.is_fixed_cleared("first_win"))
	# 同じ固定結果の2回目は新規点灯しない
	assert(tracker.evaluate(race,M.find_by_id("first_win")).is_empty())
	# 最弱先行で「逃」1着 → weak_escape も点灯する
	race.load_preset(hard_esc["preset"])
	a=race.field[0]; b=race.field[3]; t3=race.field[6]
	race.results.assign([a,b,t3])
	_set_move_marks(a,50,100,180,200,300,-1.0)
	_set_move_marks(b,51,101,181,201,302,1.5)
	_set_move_marks(t3,52,102,182,202,304,3.0)
	a.hb_ticks=40; a.home_lead_ticks=40
	var weak_new:=tracker.evaluate(race,hard_esc)
	assert(tracker.is_cleared("weak_escape") and tracker.is_fixed_cleared("weak_escape"))
	assert(weak_new.size()>=1)
	print("PASS collection grid, fixed presets (strong vs weak escape), trophy vs fixed clear")

func _feedback():
	game.selected=1
	game.start()
	game.ready_frame=91
	game.pending=R.OUT
	game._race_tick(R.OUT)
	game._race_tick(0)
	game.pending=R.OUT
	game._race_tick(R.OUT)
	assert(race.missed_block==race.frame and race.block_until==0)
	game.start()
	var b:=race.me
	var o:=race.field[3]
	o.s=b.s
	o.offset=b.offset+3.5
	game.pending=R.OUT
	game._race_tick(R.OUT)
	game._race_tick(0)
	game.pending=R.OUT
	game._race_tick(R.OUT)
	assert(game.hit_frame==race.frame and race.block_until>race.frame)
	race.gone=true
	race.pacer=false
	race.bell=true
	assert(race.attack_hint()=="先に踏む")
	for r in race.riders:
		r.s+=R.FINISH-150-(R.START_S-25)
	assert(race.attack_hint()=="全力で")
	b.s=R.FINAL_STRAIGHT+1
	game.pending=R.ACTION
	game._race_tick(R.ACTION)
	assert(race.throw_frame<0)
	b.s=R.FINISH-10
	b.v=1.7
	game.pending=R.ACTION
	game._race_tick(R.ACTION)
	assert(race.throw_frame==race.frame and game.throw_fx==race.frame)
	print("PASS order preview, block miss, impact and handlebar throw")

func _release_marker():
	game.selected=1
	game.start()
	game.ready_frame=91
	var b:=race.me
	var head:=race.field[0]
	game._race_tick(R.PACE_UP)
	assert(not race.follow_target and race.release_target()==head)
	assert(not race.follow_target and not b.following)
	game._race_tick(0)
	assert(race.follow_target==head and race.release_target()==head)
	game._race_tick(R.EASE)
	assert(not race.release_target() and race.eased_from==head)
	race.eased_from=null
	race.pacer=false
	head.s=b.s+R.PICKUP_GAP+0.1
	assert(not race.release_target())
	head.s=b.s+R.WHEEL
	head.v=b.v+6.1/R.KMH_PER_UNIT
	assert(not race.release_target())
	head.v=b.v
	head.offset=b.offset+R.PICKUP_SIDE+0.01
	assert(not race.release_target())
	head.offset=b.offset
	assert(race.release_target()==head)
	head.finished=true
	assert(not race.release_target())
	game.selected=0
	game.start()
	assert(race.release_target()==race.guide)
	race.pacer=false
	assert(not race.release_target())
	print("PASS wheel preview, actual lock, release exclusion, gap, side, speed, finish and guide")

func _touch(action:int,down:bool):
	var e:=InputEventScreenTouch.new()
	e.index=2
	e.pressed=down
	e.position=game.to_global(Game.PAD[action].get_center()+Vector2(0,game.bottom_shift+Game.PAD_SHIFT))
	game._input(e)

func _pad_taps():
	game.selected=1
	for side in [R.IN,R.OUT]:
		game.start()
		game.ready_frame=91
		var b:=race.me
		race.guide.offset=7.0
		for i in 3: race.field[i].offset=7.0
		var rival:=race.field[3]
		rival.s=b.s-0.7
		rival.offset=b.offset+(-3.4 if side==R.IN else 3.4)
		game._process(Game.DT)
		var lane:=b.offset
		var wheel:=race.follow_target
		assert(wheel==race.field[0])
		# 1回目から即横へ動き出しつつ、2連打でブロックも発動する。
		_touch(side,true)
		game._process(Game.DT)
		assert((b.offset-lane)*(1 if side==R.OUT else -1)>0)
		_touch(side,false)
		game._process(Game.DT)
		_touch(side,true)
		game._process(Game.DT)
		_touch(side,false)
		assert(rival.stagger>0 and race.block_until>race.frame)
		# 長押し後はダブルタップ待機が解除される。
		game.start()
		game.ready_frame=91
		_touch(side,true)
		for tick in Game.STEER_HOLD_CLEAR+1: game._process(Game.DT)
		_touch(side,false)
		assert(race.tap_hist[side]<0)
		game.set_contact(1,Vector2(134,632+game.bottom_shift+Game.PAD_SHIFT))
		assert(game.controls()==0)
		game.set_contact(1,Game.PAD[R.ACTION].get_center()+Vector2(0,game.bottom_shift+Game.PAD_SHIFT))
		assert(game.controls()==0)
	# 左手↑↓＝内/外、右手→←＝踏む/引く が同時に効く。
	game.start()
	game.ready_frame=91
	assert(Game.KEY_ACTION[KEY_UP]==R.IN and Game.KEY_ACTION[KEY_DOWN]==R.OUT)
	assert(Game.KEY_ACTION[KEY_RIGHT]==R.PACE_UP and Game.KEY_ACTION[KEY_LEFT]==R.EASE)
	game.contacts[5]=R.OUT
	game.contacts[6]=R.PACE_UP
	assert(game.controls()==(R.PACE_UP|R.OUT))
	game.contacts.clear()
	game.start()
	game.ready_frame=91
	for tap in 2:
		_touch(R.OUT,true)
		_touch(R.OUT,false)
	game._process(Game.DT)
	assert(race.missed_block==race.frame)
	print("PASS instant steering with double-tap block, two-thumb layout, hold clear and slide protection")

func _input_timing():
	game.selected=1
	for side in [R.IN,R.OUT]:
		game.start()
		game.ready_frame=91
		race.guide.offset=7.0
		for i in 3: race.field[i].offset=7.0
		var rival:=race.field[3]
		rival.s=race.me.s-1.0
		rival.offset=7.0+(-3.25 if side==R.IN else 3.25)
		_touch(side,true)
		# 横移動も牽制も1フレーム目から即反応する。
		game._process(Game.DT)
		assert(race.me.offset!=7.0)
		assert(race.pressed_rider==rival and race.press_left==R.PRESS_TICKS-1)
		_touch(side,false)
		for delay in [R.BLOCK_TAP_WIN,R.BLOCK_TAP_WIN+1]:
			game.start()
			game.ready_frame=91
			_touch(side,true)
			_touch(side,false)
			for tick in delay: game._process(Game.DT)
			var valid:bool=delay==R.BLOCK_TAP_WIN
			assert(race.can_second_tap(side,race.frame+1)==valid)
			_touch(side,true)
			_touch(side,false)
			game._process(Game.DT)
			assert((race.missed_block==race.frame)==valid)
			assert((race.tap_hist[side]==race.frame)!=valid)
	print("PASS instant steering and pressure on tick 1, double-tap deadline on ticks 18/19")

func _result_keys()->Array:
	var keys:=[]
	for r in race.results:
		assert(r.dq or (r.finished and r.closing_time>0))
		keys.append([r.no,r.fin_key,r.gap_m,r.closing_time,r.dq,race.winning_move(r)])
	return keys

func _skip():
	var baseline:=[]
	game.selected=0
	for skip in [false,true]:
		game.start()
		game.ready_frame=91
		while not race.me.dq and race.frame<180: game._race_tick(R.PACE_UP|R.OUT)
		assert(race.me.dq and game.focus_rider()!=race.me)
		game.request_results()
		assert(not game.fast_forward)
		for i in 100: game._race_tick(0)
		assert(race.results.is_empty() and game.state==Game.RUN)
		if skip:
			game.accumulator=Game.DT*0.75
			game.press(game.skip_rect().get_center(),0)
			assert(game.fast_forward and is_zero_approx(game.accumulator))
			for i in 40:
				game._process(Game.DT)
				if game.state==Game.RESULT: break
			assert(game.state==Game.RESULT and baseline==_result_keys())
		else:
			while race.results.is_empty() and race.frame<2100: race.step(0)
			baseline=_result_keys()
			assert(baseline.size()==9)
	game.start()
	assert(not game.fast_forward and race.finish_frame<0)
	race.gone=true
	race.pacer=false
	race.me.s=R.FINISH-0.1
	race.me.back_key=0.5
	race.me.straight_key=0.75
	race.frame=10
	game._race_tick(0)
	assert(race.me.finished and not race.me.dq)
	for i in 100: race.step(0)
	assert(race.results.is_empty())
	game.request_results()
	for tick in 40:
		game._process(Game.DT)
		if game.state==Game.RESULT: break
	assert(race.results.size()==9 and race.results[0]==race.me)
	for r in race.results: assert(r.finished)
	print("PASS identical skipped and watched results, no timeout on a runaway win")
