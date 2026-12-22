extends SceneTree
const G=preload("res://game.gd")
const R=preload("res://race.gd")
const M=preload("res://missions.gd")
var game:=G.new()
var race:=game.race

func _init():
	call_deferred("run")

func run():
	root.add_child(game)
	game.set_process(false)
	game.missions.save_enabled=false
	game.sound=false
	for entry in M.LIST:
		game.pick_mission(entry)
		var pick:=game.selected
		assert(pick==game.recommended_index())
		game.press(Vector2(290,594),0)
		assert(game.selected==pick and game.active_mission==entry)
		game.select_rider(race.field[(pick+1)%9])
		assert(game.active_mission.is_empty())
		game.press(Vector2(290,594),0)
		assert(game.selected==pick and game.active_mission==entry)
	game.shuffle_field()
	assert(game.fixed_card.is_empty() and game.recommended_index()==1)
	print("PASS 12 fixed cards, alternate rider and restore")
	for delay in [16,10,8,5,3,2]:
		game.pick_mission(M.LIST[0])
		game.start()
		game.ready_frame=100
		race.pacer=false
		race.gone=true
		for b in race.field:
			if b!=race.me: b.dq=true
		race.me.s=R.FINISH-36
		race.me.v=1.6
		while not race.me.finished:
			if race.throw_ready() and race.ticks_to_line()<=delay and race.throw_frame<0:
				assert(race.throw_window()==(delay in [10,8,5]))
				game.pending=R.ACTION
			game._race_tick(R.PACE_UP)
		assert(race.throw_ticks>0)
		if delay in [10,8,5]: assert(race.throw_success())
		if delay==16: assert(race.throw_at_line<0)
	print("PASS throw cue, full extension, early and late throws")
	for trail in [0.22,-0.3,1.6]:
		var watched:=photo(trail,false)
		var skipped:=photo(trail,true)
		assert(watched==skipped and watched.size()==2)
	print("PASS photo finish, freeze, both placings, wide margin, skip and identical times")
	quit()

func photo(trail:float, skip:bool)->Array:
	game.pick_mission(M.LIST[0])
	game.start()
	game.ready_frame=100
	race.pacer=false
	race.gone=true
	var me:=race.me
	var foe:=race.field[3]
	for b in race.field:
		if b!=me and b!=foe:
			b.dq=true
			continue
		b.s=R.FINISH-21.0
		b.v=1.58
		b.back_key=1
		b.straight_key=2
	foe.offset=7
	foe.s-=trail
	# Match the free-road acceleration of the CPU.
	me.max_sp=foe.max_sp
	game.keys[KEY_RIGHT]=R.PACE_UP
	race.pace_direction=1
	race.pace_ticks=3
	for i in 32:
		game._process(G.DT)
		if game.finish.active: break
	assert(game.finish.hold>0 and me.finished)
	var frame:=race.frame
	game._process(0.1)
	assert(frame==race.frame)
	var seen:=false
	for i in 160:
		game._process(G.DT)
		if game.finish.photo_time>=G.Finish.SLOW_TIME and not seen:
			seen=true
			var pair:=game.finish.pair
			assert(pair[0].fin_key<pair[1].fin_key)
			assert(absf(game.finish.sample(pair[0]).x-R.FINISH)<0.001)
			var gap:=(R.FINISH-game.finish.sample(pair[1]).x)*R.METRES
			assert(absf(gap-pair[1].gap_m)<0.001)
			if skip: game.press(Vector2(200,400),0)
		if game.state==G.RESULT: break
	assert(game.state==G.RESULT and seen==(absf(trail)<1))
	assert((race.results[0]==me)==(trail>0))
	assert(not game.race_tip(race.results.find(me)+1).is_empty())
	return [me.fin_key,foe.fin_key]
