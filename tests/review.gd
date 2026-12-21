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
	game.set_process(false)
	race.draw_field(42)
	_audio()
	_wind()
	_hill()
	_moves()
	_feedback()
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

func _moves():
	race.reset(1)
	var a:=race.field[0]
	var b:=race.me
	var c:=race.field[3]
	race.results.assign([a,b,c])
	for r in race.results:
		r.finished=true
		r.fin_key=300+race.results.find(r)
		r.straight_key=200+race.results.find(r)
		r.back_key=100+race.results.find(r)
	assert(race.winning_move(a)=="逃" and race.winning_move(b)=="マ")
	c.back_key=99
	assert(race.winning_move(a)=="捲" and race.winning_move(b)=="マ")
	race.results.assign([c,b,a])
	c.fin_key=299
	a.fin_key=302
	assert(race.winning_move(b)=="差")
	race.results.assign([b,a,c])
	c.fin_key=303
	a.back_key=98
	assert(race.winning_move(b)=="差" and race.winning_move(a)=="逃")
	print("PASS teammate pass, followed sweep, escape and second place")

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
		r.s+=R.FINISH-150
	assert(race.attack_hint()=="全力で")
	b.s=R.FINAL_STRAIGHT+1
	game.pending=R.ACTION
	game._race_tick(R.ACTION)
	assert(game.kick_frame==race.frame)
	print("PASS order preview, block miss, impact and final kick")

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
			game.press(game.skip_rect().get_center(),0)
			assert(game.fast_forward)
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
