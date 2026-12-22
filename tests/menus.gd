extends SceneTree
const Game=preload("res://game.gd")
var g:=Game.new()
var vp:=SubViewport.new()

func _init():
	call_deferred("run")

func tap(r:Rect2):
	g.press(r.get_center()+Vector2(0,g.menu_y),0)

func key(code:Key):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	g._input(event)

func run():
	root.add_child(vp)
	vp.size=Vector2i(400,812)
	g.options_path="user://menu-test-%d.cfg"%Time.get_ticks_usec()
	vp.add_child(g)
	g.set_process(false)
	g.missions.save_enabled=false
	g.missions.cleared={"first_win":true}
	g.missions.fixed_cleared={}
	for h in [748,812,900]:
		vp.size=Vector2i(400,h)
		g.switch(Game.TITLE)
		tap(Game.HOME_RECTS[1])
		assert(g.state==Game.MISSIONS)
		for i in Game.Missions.LIST.size():
			tap(g.tier_rect(floori(i/4.0)))
			tap(g.mission_tile_rect(i))
			assert(g.mission_cursor==i)
			tap(Game.MENU_ACTION)
			assert(g.state==Game.GRID and g.active_mission==Game.Missions.LIST[i])
			assert(g.selected==g.active_mission.preset.pick)
			g.open_missions(Game.GRID)
		tap(Game.BACK_RECT)
		assert(g.state==Game.GRID)
		key(KEY_ESCAPE)
		tap(Game.HOME_RECTS[0])
		assert(g.state==Game.GRID and g.active_mission.is_empty() and g.fixed_card.is_empty())
		key(KEY_ESCAPE)
		tap(Game.HOME_RECTS[2])
		assert(g.state==Game.GUIDE)
		key(KEY_RIGHT)
		assert(g.guide_tab==1)
		tap(Game.BACK_RECT)
		assert(g.state==Game.TITLE and g.missions.cleared_count()==1)
	print("PASS 12 missions, navigation, selections and free race at three heights")
	key(KEY_S)
	await process_frame
	assert(g.state==Game.SETTINGS_PAGE and g.audio.music.playing and g.audio.music.stream.loop)
	tap(g.setting_rect(0))
	await process_frame
	assert(not g.audio.music.playing and g.audio.enabled)
	tap(g.setting_rect(1))
	assert(not g.audio.enabled)
	tap(g.setting_rect(0))
	await process_frame
	assert(g.audio.music.playing and not g.audio.enabled)
	for i in [2,3]: tap(g.setting_rect(i))
	g.can_vibrate=false
	tap(g.setting_rect(4))
	assert(not g.prefs.vibrate and not g.prefs.visual and not g.prefs.guide)
	var loaded:=Game.new()
	loaded.options_path=g.options_path
	vp.add_child(loaded)
	assert(loaded.prefs==g.prefs and not loaded.audio.enabled)
	loaded.free()
	g.sound=false
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.options_path))
	print("PASS independent music and effects, preferences persistence and vibration fallback")
	tap(Game.MENU_ACTION)
	assert(g.state==Game.TITLE)
	key(KEY_M)
	key(KEY_LEFT)
	key(KEY_DOWN)
	assert(g.mission_cursor==5)
	key(KEY_ENTER)
	assert(g.state==Game.GRID)
	var baseline:=[]
	for visual in [true,false]:
		g.prefs.visual=visual
		g.start()
		g.ready_frame=91
		var held:=false
		for i in 2400:
			g._process(Game.DT)
			held=held or g.finish.presenting
			if g.state==Game.RESULT: break
		assert(g.state==Game.RESULT and held==visual)
		var result:=[]
		for b in g.race.results: result.append([b.no,b.fin_key])
		if visual: baseline=result
		else: assert(result==baseline)
	print("PASS identical nine finish times with presentation on or off")
	g.sound=false
	await create_timer(0.15).timeout
	vp.free()
	quit()

