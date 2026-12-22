extends "res://menu.gd"
const Finish = preload("res://finish.gd")
var finish:=Finish.new()
const DT := 1.0/Race.FPS
enum {TITLE, MISSIONS, GUIDE, GRID, RUN, PAUSE, RESULT, SETTINGS_PAGE}
var state := TITLE
var return_state := TITLE
var guide_tab := 0
const OPTIONS_PATH:="user://settings.cfg"
var music_started:=false
var menu_y:=0.0
var title_tick:=0.0
var options_path:=OPTIONS_PATH
var active_mission := {}
var fixed_card := {}  # 別の選手を選んでも、同じ出走表なら指定車に戻せる。
var newly_cleared: Array[Dictionary] = []
var race := Race.new()
var selected := 1
const Audio=preload("res://race_audio.gd")
const Cue=Audio.Cue
var audio:=Audio.new()
var sound:=true:
	set(value):
		sound=value
		audio.enabled=value and prefs.effects
		if audio.is_node_ready(): _music()
		if not value: audio.silence()
var fast_forward:=false
var hit_frame:=-100
var throw_fx:=-100
const SKIP_DELAY:=18
const READY_FRAMES:=15  # 号砲までの短い間。0.5秒。
var contacts := {}
var ready_frame := 0
var pending := 0
const SIDE_MASK:=Race.IN|Race.OUT
const STEER_HOLD_CLEAR:=6
var steer_input:=0
var steer_ticks:=0
var rapid_taps:=0
var show_keys:=not DisplayServer.is_touchscreen_available()
const KEY_ACTION := {KEY_UP:Race.IN, KEY_DOWN:Race.OUT, KEY_RIGHT:Race.PACE_UP, KEY_LEFT:Race.EASE, KEY_Z:Race.ACTION}
const PAD_NAMES := {Race.IN:"内へ",Race.OUT:"外へ",Race.PACE_UP:"踏む",Race.EASE:"引く"}
const PAD_TOP:=548.0
# 左手＝奥(上)/手前(下)のレーン移動、右手＝引く(左)/踏む(右)のペダル、上段＝指示・ハンドル投げ。
const PAD := {
	Race.IN:Rect2(14,554,112,75),
	Race.OUT:Rect2(14,637,112,75),
	Race.ACTION:Rect2(142,554,244,48),
	Race.EASE:Rect2(142,612,92,100),
	Race.PACE_UP:Rect2(242,612,144,100),
}
var keys := {}
var accumulator := 0.0
var blend := 0.0
var elapsed := 0.0
var banner := ""
var expires := 0.0
var lock_until := 0.0
# 400 logical units across. The lower panel stays anchored to the bottom.
var page_h:=748.0
var bottom_shift:=0.0
var bank_y:=210.0
var bank_ry:=154.0
const HEADER_H:=44.0
var close_h:=0.0
var white_path:=PackedVector2Array()
var yellow_path:=PackedVector2Array()
const HUD_H:=68.0
const PAD_SHIFT:=14.0
var camera_y:=0.0
const BANK := preload("res://radar/bank.png")

func _ready():
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	missions.load_progress()
	race.draw_field(randi())
	selected=race.field.find(race.riders[0])
	get_viewport().size_changed.connect(resize)
	resize()
	add_child(audio)
	can_vibrate=OS.has_feature("android") or OS.has_feature("ios")
	if OS.has_feature("web"):
		# WebのJavaScriptBridgeは真偽値を0/1で返す場合がある。
		can_vibrate=bool(JavaScriptBridge.eval("typeof navigator.vibrate === 'function'"))
	_load_options()
	audio.enabled=prefs.effects

# Webでは仮想ファイルの同期を待たず、再読み込みの直前でも設定を残す。
func _load_options():
	if OS.has_feature("web"):
		var raw=JavaScriptBridge.eval("try { localStorage.getItem('2DKeirin.settings.v1') } catch (e) { null }")
		if raw is String:
			var values=JSON.parse_string(raw)
			if values is Dictionary:
				for key in prefs:
					if values.get(key) is bool: prefs[key]=values[key]
		return
	var config:=ConfigFile.new()
	if config.load(options_path)==OK:
		for key in prefs:
			var stored=config.get_value("options",key,prefs[key])
			if stored is bool: prefs[key]=stored

func _save_options()->bool:
	if OS.has_feature("web"):
		var data:=JSON.stringify(JSON.stringify(prefs))
		return bool(JavaScriptBridge.eval("try { localStorage.setItem('2DKeirin.settings.v1', %s); true } catch (e) { false }"%data))
	var config:=ConfigFile.new()
	for key in prefs: config.set_value("options",key,prefs[key])
	return config.save(options_path)==OK

func _music():
	audio.sync_music(music_started and sound and prefs.music and state!=PAUSE and not fast_forward,state==RUN)

func _vibrate():
	if not can_vibrate or not prefs.vibrate: return
	if OS.has_feature("web"): JavaScriptBridge.eval("navigator.vibrate(35)")
	else: Input.vibrate_handheld(35)

func toggle_pref(index:int):
	var key:String=SETTINGS[index][0]
	if key=="vibrate" and not can_vibrate: return
	prefs[key]=not prefs[key]
	if key=="vibrate": _vibrate()
	if key in ["effects","music"] and prefs[key]:
		sound=true
	audio.enabled=sound and prefs.effects
	if not audio.enabled: audio.silence()
	_music()
	audio.play(Cue.CHANGE)
	settings_saved=_save_options()
	queue_redraw()

func open_home(index:int):
	match index:
		0: shuffle_field()
		1: open_missions(TITLE)
		2: open_guide(TITLE)
		3:
			audio.play(Cue.SELECT)
			setting_cursor=-1
			switch(SETTINGS_PAGE)

func choose_mission(index:int):
	mission_cursor=index
	audio.play(Cue.SELECT)
	queue_redraw()


func resize():
	var size:=get_viewport_rect().size
	var playing:=state==RUN or state==PAUSE
	page_h=clampf(roundf(400*size.y/size.x),656.0,900.0) if playing else 748.0
	if state in [TITLE,MISSIONS,SETTINGS_PAGE,GUIDE]:
		page_h=clampf(roundf(400*size.y/size.x),748.0,900.0)
		menu_y=(page_h-(812.0 if state==TITLE else 748.0))*0.5
	else: menu_y=0
	bottom_shift=page_h-748
	# Keep the control area fixed and give the tracking view slightly more room.
	var stats_y:=PAD_TOP+bottom_shift+PAD_SHIFT-7-HUD_H
	close_h=roundf((stats_y-HEADER_H)*0.53)
	camera_y=stats_y-close_h
	bank_ry=(camera_y-HEADER_H)/2*140/150
	bank_y=(HEADER_H+camera_y)/2
	white_path=marking_path(OUTER_BAND)
	yellow_path=marking_path(YELLOW_LINE)
	var zoom:=minf(size.x/400,size.y/page_h)
	scale=Vector2.ONE*zoom
	position=(size-Vector2(400,page_h)*zoom)*0.5
	queue_redraw()

func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == RUN:
		switch(PAUSE)

func switch(next: int):
	state = next
	if next==TITLE: home_cursor=-1
	if next!=RUN and next!=PAUSE: fast_forward=false
	_music()
	if next==RESULT:
		audio.crowd(false)
	elif next!=RUN:
		audio.silence()
	contacts.clear()
	keys.clear()
	race.tap_hist = {Race.IN:-9999, Race.OUT:-9999}
	steer_input=0
	steer_ticks=0
	rapid_taps=0
	pending=0
	resize()

func start():
	audio.silence()
	finish=Finish.new()
	fast_forward=false
	hit_frame=-100
	throw_fx=-100
	newly_cleared.clear()
	race.reset(selected)
	accumulator = 0
	ready_frame = 0
	elapsed = 0
	banner = "自動追走　誘導員の追い抜きは失格"
	expires = 2.0
	switch(RUN)

func open_missions(from_state:int):
	return_state=from_state
	if from_state!=TITLE and not active_mission.is_empty():
		mission_cursor=Missions.index_of(active_mission["id"])
	audio.play(Cue.SELECT)
	switch(MISSIONS)

func open_guide(from_state:int):
	return_state=from_state
	guide_tab=0
	audio.play(Cue.SELECT)
	switch(GUIDE)

func pick_mission(entry:Dictionary):
	fixed_card=entry
	active_mission=entry
	mission_cursor=Missions.index_of(entry["id"])
	race.load_preset(entry["preset"])
	selected=int(entry["preset"]["pick"])
	audio.play(Cue.CHANGE)
	switch(GRID)

func shuffle_field():
	fixed_card={}
	active_mission={}
	race.draw_field(randi())
	selected = race.field.find(race.riders[0])
	audio.play(Cue.CHANGE)
	switch(GRID)

func press(p: Vector2,id: int):
	if state == RESULT and Time.get_ticks_msec()<lock_until: return
	p.y-=menu_y
	var audio_center:=Vector2(364,32) if state in [GUIDE,GRID,SETTINGS_PAGE] else Vector2(333,HEADER_H-22)
	if state in [GUIDE,GRID,RUN,SETTINGS_PAGE] and p.distance_to(audio_center)<22:
		if not prefs.effects and not prefs.music:
			toggle_pref(1)
		else:
			sound=not sound
			audio.play(Cue.CHANGE)
		queue_redraw()
		return
	match state:
		TITLE:
			for i in HOME_RECTS.size():
				if HOME_RECTS[i].has_point(p):
					open_home(i)
					break
		SETTINGS_PAGE:
			if BACK_RECT.has_point(p) or MENU_ACTION.has_point(p):
				audio.play(Cue.SELECT)
				switch(TITLE)
			else:
				for i in SETTINGS.size():
					if setting_rect(i).has_point(p):
						toggle_pref(i)
						break
		MISSIONS:
			if BACK_RECT.has_point(p):
				audio.play(Cue.SELECT)
				switch(return_state)
			elif MENU_ACTION.has_point(p):
				pick_mission(Missions.LIST[mission_cursor])
			else:
				for i in 3:
					if tier_rect(i).has_point(p):
						if i!=Missions.LIST[mission_cursor].tier: choose_mission(i*4)
						return
				for i in Missions.LIST.size():
					if Missions.LIST[i].tier==Missions.LIST[mission_cursor].tier and mission_tile_rect(i).has_point(p):
						choose_mission(i)
						return
		GUIDE:
			if BACK_RECT.has_point(p):
				audio.play(Cue.SELECT)
				switch(return_state)
			elif Rect2(20,58,360,46).has_point(p):
				guide_tab=0 if p.x<200 else 1
				audio.play(Cue.SELECT)
				queue_redraw()
			elif Rect2(14,672,180,56).has_point(p) or Rect2(206,672,180,56).has_point(p):
				if p.x < 200:
					audio.play(Cue.SELECT)
					switch(return_state)
				else:
					shuffle_field()
		GRID:
			if p.y < 58 and p.x < 148:
				audio.play(Cue.SELECT)
				switch(TITLE)
			elif p.y < 58 and p.x>=148 and p.x<=218:
				open_missions(GRID)
			elif p.y < 58 and p.x>218 and p.x<341:
				shuffle_field()
			elif p.y>=579 and p.y<=607 and p.x>=200:
				select_rider(race.field[recommended_index()])
			elif p.y>668:
				start()
			elif absf(p.y-LINEUP_Y)<=23:
				for i in race.field.size():
					if absf(p.x-lineup_x(i))<17:
						select_rider(race.field[i])
						break
			elif p.x>=12 and p.x<=388:
				var row:=floori((p.y-row_y(0)+ROW_H/2)/ROW_H)
				if row>=0 and row<race.riders.size():
					select_rider(race.riders[row])
		RUN:
			if Rect2(355,HEADER_H-44,45,44).has_point(p):
				switch(PAUSE)
			elif finish.active:
				if finish.photo_time>=0.2: finish.dismiss()
			elif race.finish_frame>=0:
				if skip_rect().has_point(p): request_results()
			elif p.y >= PAD_TOP+bottom_shift+PAD_SHIFT-3:
				set_contact(id,p)
		PAUSE:
			p.y-=bottom_shift*0.5
			if Rect2(52,329,296,54).has_point(p):
				switch(RUN)
			elif Rect2(52,393,296,53).has_point(p):
				start()
			elif Rect2(52,453,296,55).has_point(p):
				switch(GRID)
		RESULT:
			if p.y < 56 and p.x < 160:
				audio.play(Cue.SELECT)
				switch(TITLE)
			elif p.y < 56 and p.x >= 180 and p.x <= 290:
				open_missions(RESULT)
			elif p.y >= 664:
				start()
			elif p.y>=596:
				if p.x<200: switch(GRID)
				else: shuffle_field()

func action_down(action: int):
	if ready_frame<=READY_FRAMES: return
	rapid_taps|=pending&action&SIDE_MASK
	pending|=action

func set_contact(id: int,p: Vector2):
	# 指示はタッチ開始時に決定。押している間にボタンの構成が変わっても再発動しない。
	if contacts.get(id,0)==Race.ACTION: return
	p.y-=bottom_shift+PAD_SHIFT
	var action:=0
	for a in PAD:
		if PAD[a].grow(3).has_point(p):
			action=a
			if a==Race.ACTION and contacts.has(id): return
			break
	# 横移動中の指のぶれやスライドを新しいタップとして数えない。
	if contacts.get(id,0)!=action and action:
		if not contacts.has(id) or not (action&SIDE_MASK): action_down(action)
	contacts[id]=action

func controls()->int:
	var mask:=0
	for a in contacts.values(): mask|=a
	for a in keys.values(): mask|=a
	return mask

func _input(event):
	# Webでは最初の操作を受けてからBGMを開始する。
	var button:=event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch
	if not music_started and button and event.pressed:
		music_started=true
		_music()
	if event is InputEventKey:
		var k = event.keycode
		if not event.pressed:
			keys.erase(k)
			return
		if event.echo: return
		show_keys=true
		if k in [KEY_ESCAPE,KEY_P]:
			if state==RUN: switch(PAUSE)
			elif state==PAUSE: switch(RUN)
			elif state==RESULT: switch(GRID)
			elif state in [MISSIONS,GUIDE]: switch(return_state)
			elif state in [GRID,SETTINGS_PAGE]: switch(TITLE)
		elif state==TITLE:
			if k in [KEY_ENTER,KEY_SPACE]: open_home(maxi(home_cursor,0))
			elif k==KEY_M: open_missions(TITLE)
			elif k==KEY_H: open_guide(TITLE)
			elif k==KEY_S: open_home(3)
			elif k in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:
				if home_cursor<0: home_cursor=0
				elif k in [KEY_LEFT,KEY_RIGHT]: home_cursor=2 if k==KEY_LEFT else 3
				elif k==KEY_UP: home_cursor=1 if home_cursor>=2 else posmod(home_cursor-1,3)
				else: home_cursor=0 if home_cursor>=2 else home_cursor+1
				queue_redraw()
		elif state==SETTINGS_PAGE:
			if k in [KEY_UP,KEY_DOWN]:
				var count:=SETTINGS.size() if can_vibrate else SETTINGS.size()-1
				setting_cursor=posmod(maxi(setting_cursor,0)-1 if k==KEY_UP else setting_cursor+1,count)
				queue_redraw()
			elif k in [KEY_ENTER,KEY_SPACE]: toggle_pref(maxi(setting_cursor,0))
		elif state==MISSIONS:
			var tier:int=Missions.LIST[mission_cursor].tier
			if k in [KEY_ENTER,KEY_SPACE]: pick_mission(Missions.LIST[mission_cursor])
			elif k in [KEY_LEFT,KEY_RIGHT]:
				choose_mission(4*posmod(tier+(1 if k==KEY_RIGHT else -1),3))
			elif k in [KEY_UP,KEY_DOWN]:
				choose_mission(4*tier+posmod(mission_cursor+(1 if k==KEY_DOWN else -1),4))
		elif state==GUIDE:
			if k in [KEY_LEFT,KEY_RIGHT]:
				guide_tab=1-guide_tab
				audio.play(Cue.SELECT)
				queue_redraw()
			elif k in [KEY_ENTER,KEY_SPACE]: shuffle_field()
		elif state==RUN:
			if finish.active:
				if k in [KEY_ENTER,KEY_SPACE] and finish.photo_time>=0.2: finish.dismiss()
			elif race.finish_frame>=0:
				if k in [KEY_ENTER,KEY_SPACE]: request_results()
			elif KEY_ACTION.has(k):
				keys[k]=KEY_ACTION[k]
				action_down(keys[k])
		elif state==GRID:
			if k in [KEY_ENTER,KEY_SPACE]: start()
			elif k==KEY_R: shuffle_field()
			elif k==KEY_M: open_missions(GRID)
			elif k in [KEY_UP,KEY_DOWN]:
				var row:=race.field[selected].no-1
				select_rider(race.riders[posmod(row+(1 if k==KEY_DOWN else -1),9)])
			elif k in [KEY_LEFT,KEY_RIGHT]:
				select_rider(race.field[posmod(selected+(1 if k==KEY_RIGHT else -1),9)])
		elif state==RESULT and Time.get_ticks_msec()>lock_until:
			if k in [KEY_ENTER,KEY_SPACE]: start()
			elif k==KEY_R: shuffle_field()
		elif state==PAUSE and k in [KEY_ENTER,KEY_SPACE]: switch(RUN)
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
		if event is InputEventScreenTouch: show_keys=false
		var id: int = event.index if event is InputEventScreenTouch else -1
		var p: Vector2 = to_local(event.position)
		if not event.pressed:
			contacts.erase(id)
		elif p.x>=0 and p.x<=400 and p.y>=0 and p.y<=page_h:
			press(p,id)
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		var p: Vector2 = to_local(event.position)
		var id: int = event.index if event is InputEventScreenDrag else -1
		if contacts.has(id): set_contact(id,p)

func skip_rect()->Rect2:
	return Rect2(24,page_h-95,352,60)

func request_results():
	if race.finish_frame>=0 and race.frame-race.finish_frame>=SKIP_DELAY:
		finish.dismiss()
		fast_forward=true
		_music()
		accumulator=0.0
		audio.silence()

func _race_tick(buttons:int):
	var cuts:=race.cut_count
	var block:=race.block_until
	var last:=race.last_lap
	var red:=race.akaban
	var thrown:=race.throw_frame
	# 横移動は押した瞬間から即反応。2連打ブロックは1回目で動きつつ受け付け、長押し後は待機を解除する。
	var held:=buttons&SIDE_MASK
	if held!=steer_input or pending&SIDE_MASK:
		steer_input=held
		steer_ticks=0
	if held: steer_ticks+=1
	for side in [Race.IN,Race.OUT]:
		if rapid_taps&side: race.tap_hist[side]=race.frame
		if held&side and steer_ticks>STEER_HOLD_CLEAR: race.tap_hist[side]=-9999
	var input:=buttons|pending
	race.step(input,pending)
	finish.capture(race)
	if not prefs.visual and race.frame==race.finish_frame:
		finish.dismiss()
		finish.close_call=false
	rapid_taps=0
	pending=0
	elapsed=race.frame*DT
	if race.frame==race.finish_frame:
		contacts.clear()
		keys.clear()
		if race.me.dq:
			audio.play(Cue.FOUL)
		else:
			_vibrate()
			banner="%d 着でフィニッシュ！"%(race.order.find(race.me)+1)
			if not finish.close_call: audio.play(Cue.WIN if finish.rank==1 else Cue.FINISH)
			if race.throw_success(): audio.play(Cue.THROW_OK)
		return
	if race.bell_strike: audio.play(Cue.BELL)
	if race.last_lap and not last: audio.play(Cue.LAST)
	if race.cut_count!=cuts or (race.akaban and not red): audio.play(Cue.CHANGE)
	if race.finish_frame>=0: return
	if race.block_until!=block:
		hit_frame=race.frame
		_vibrate()
		audio.play(Cue.HIT)
	elif race.missed_block==race.frame:
		audio.play(Cue.MISS)
	if race.throw_frame!=thrown:
		throw_fx=race.frame
		audio.play(Cue.KICK)

func _process(delta):
	if state==TITLE:
		menu_clock+=delta
		title_tick+=delta
		if title_tick>=DT:
			title_tick=fmod(title_tick,DT)
			queue_redraw()
		return
	if state!=RUN: return
	if finish.active:
		var before:=finish.photo_time
		finish.advance(delta)
		if before<Finish.SLOW_TIME and finish.photo_time>=Finish.SLOW_TIME:
			audio.play(Cue.SHUTTER)
			audio.play(Cue.WIN if finish.rank==1 else Cue.FINISH)
		queue_redraw()
		return
	if finish.check_photo(race):
		queue_redraw()
		return
	if fast_forward:
		# 着順・着差は通常の固定ステップで計算し、描画ごとに処理を分割する。
		for i in 60:
			if not race.results.is_empty(): break
			race.step(0)
	else:
		accumulator += minf(delta,0.25)
	var buttons:=controls()
	while not fast_forward and accumulator>=DT and race.results.is_empty():
		accumulator-=DT
		if ready_frame<=READY_FRAMES:
			if ready_frame==READY_FRAMES: audio.play(Cue.START)
			ready_frame+=1
			continue
		_race_tick(buttons if race.finish_frame<0 else 0)
		if finish.active or finish.check_photo(race):
			queue_redraw()
			return
	audio.crowd(not fast_forward and race.last_lap and race.results.is_empty())
	if not race.results.is_empty():
		newly_cleared=missions.evaluate(race,active_mission)
		if not newly_cleared.is_empty() and finish.rank!=1: audio.play(Cue.LAST)
		lock_until=Time.get_ticks_msec()+400
		switch(RESULT)
	queue_redraw()

func _draw():
	box(0,0,400,page_h,INK)
	if state in [TITLE,MISSIONS,SETTINGS_PAGE,GUIDE]:
		box(0,0,400,page_h,BG)
		draw_set_transform(Vector2(0,menu_y))
		if state==TITLE: title_screen()
		elif state==MISSIONS: missions_screen()
		elif state==GUIDE: guide_screen()
		else: settings_screen(sound and (prefs.effects or prefs.music))
		draw_set_transform(Vector2.ZERO)
	elif state==GRID: grid_screen()
	elif state==RESULT: result_screen()
	else:
		race_screen()
		if finish.presenting: finish_overlay()
		if state==PAUSE:
			box(0,0,400,page_h,Color("001008ce"))
			draw_set_transform(Vector2(0,bottom_shift*0.5))
			panel(32,206,336,324,CARD,LIME,16)
			txt("一時停止",200,235,21,WHITE,true,0)
			if race.finish_frame>=0:
				txt("レースに戻ると観戦を再開します",200,286,13,WHITE,true,0)
			else:
				txt("↑↓ 内へ（奥）・外へ（手前）　２連打ブロック",200,258,11,WHITE,true,0)
				txt("→ 踏む（加速）・← 引く（減速）　離して保つ",200,276,11,MUTED,false,0)
				txt("上ボタン（Z）で味方に指示　ゴール前はハンドル投げ",200,294,11,CYAN,false,0)
				txt("後輪に緑の点線が出たら、離すと自動追走",200,312,11,LIME,false,0)
			button(52,329,296,54,"レースに戻る",true)
			button(52,393,296,53,"最初から走る")
			button(52,453,296,55,"出走表に戻る")

func button(x: int,y: int,w: int,h: int,t: String,accent:=false):
	var c:=LIME if accent else CARD
	panel(x,y,w,h,c,Color("bcffca") if accent else Color("439261"),10)
	txt(t,x+w*0.5,y+h*0.5-1,20 if accent else 15,INK if accent else WHITE,true,0)
	if accent:
		for i in 3:
			var a:=x+w-46+i*8
			poly([a,y+h/2+7,a+10,y+h/2-7,a+15,y+h/2-7,a+5,y+h/2+7],INK)


func header():
	logo(17,32)
	box(344,12,40,40,CARD,20)
	speaker(364,32,sound and (prefs.effects or prefs.music))

func guide_screen():
	menu_header("遊び方")
	box(344,12,40,40,CARD,20)
	speaker(364,32,sound and (prefs.effects or prefs.music))
	for i in 2:
		var tx:=20+i*180
		var active:bool=(guide_tab==i)
		box(tx,100,180,3 if active else 1,GR if active else EDGE)
		txt("操作" if i==0 else "レース",tx+90,81,16,GR if active else SUB,true,0)
	if guide_tab==0:
		# 操作パッドのミニ図解
		panel(14,116,372,148,Color("061810"),Color("2f6045"),10)
		var sx:=0.72
		var ox:=62.0
		var oy:=126.0
		for a in [[Rect2(14,10,112,75),"内へ ↑",Color("0a2c40"),Color("6bdeff")],[Rect2(14,93,112,75),"外へ ↓",Color("0a2c40"),Color("6bdeff")],[Rect2(142,10,244,48),"指示・ハンドル投げ (Z)",Color("d99116"),Color("ffcb5a")],[Rect2(142,68,92,100),"引く ←",Color("0b231b"),Color("7bc59a")],[Rect2(242,68,144,100),"踏む →",Color("12472f"),LIME]]:
			var r:Rect2=a[0]
			var rx:=ox+r.position.x*sx
			var ry:=oy+r.position.y*sx
			var rw:=r.size.x*sx
			var rh:=r.size.y*sx
			panel(rx,ry,rw,rh,a[2],a[3],6)
			txt(a[1],rx+rw*0.5,ry+rh*0.5,11 if r.size.x>120 else 10,INK if a[2]==Color("d99116") else WHITE,true,0)
		var rows := [
			["内へ・外へ（↑↓）","奥が内、手前が外。相手側を長押しして牽制",CYAN],
			["２連打ブロック","内か外を２連打で相手をはじく（速度差8km/h以内）",CYAN],
			["踏む・引く（→←）","長押しで加速・減速し、離すとその速さを保つ",LIME],
			["ペース色分け","緑 ため(1-6)　金 ペース(7-9)　赤 全力(10)",AMBER],
			["指示（Z）","先頭は番手へ指示、番手・３番手は先頭へ指示",AMBER],
			["ハンドル投げ（Z）","構えて → もうすぐ → 今だ！ 緑の帯で１回タップ",AMBER],
			["自動追走","後輪に緑の点線が出ているときに離すと自動追走",LIME],
		]
		for i in rows.size():
			var y:=280.0+i*52.0
			panel(14,y,372,44,CARD,Color("26513a"),7)
			box(14,y+6,4,32,rows[i][2],2)
			txt(rows[i][0],28,y+15,13,rows[i][2],true)
			txt(rows[i][1],28,y+32,12,WHITE,false)
	else:
		panel(14,116,372,82,Color("061810"),Color("2f6045"),10)
		txt("レースの流れ（400m × 2周半）",28,135,12,MUTED,true)
		var steps := [["誘導中",LIME],["赤板",RED],["打鐘",AMBER],["最終周",LIME],["ゴール",WHITE]]
		for i in 5:
			var bx:=26+i*71
			box(bx,152,60,26,Color("123a28"),5,steps[i][1],1)
			txt(steps[i][0],bx+30,164,11,steps[i][1],true,0)
			if i<4: txt("→",bx+65.5,164,10,MUTED,true,0)
		var cards := [
			["ライン戦","3人1組。先頭が風を切って走り、番手と３番手が追う",LIME],
			["先頭（先行・捲り）","前を切って主導権を取るか、後ろから一気に捲る",CYAN],
			["番手・３番手","先頭の後ろで脚をため、ブロックで守り直線で差す",AMBER],
			["風よけ","前走者の後ろで消費が最大60%減。横並びはなし",LIME],
			["山下ろし","コーナー手前で外へ上がり、中央から内へ下って加速",CYAN],
			["失格","誘導員 P が退避する前に追い抜くと失格",RED],
			["ミッション","全12種。フリーレースでも複数まとめて達成できます",AMBER],
		]
		for i in cards.size():
			var y:=212.0+i*62.0
			panel(14,y,372,53,CARD,Color("26513a"),7)
			box(14,y+8,4,37,cards[i][2],2)
			txt(cards[i][0],28,y+18,14,cards[i][2],true)
			txt(cards[i][1],28,y+38,12,WHITE,false)
	button(14,672,180,56,"戻る")
	card(Rect2(206,672,180,56),GR,GR)
	txt("フリーレース",296,699,17,INK,true,0)

# selected is an index into race.field (line order), not the car number.
const ROW_H:=40.0
const LINEUP_Y:=631.0

func row_y(i:int)->float:
	return 238+i*ROW_H

func lineup_x(i:int)->float:
	return 73+i*34+floori(i/3.0)*10

func recommended_index()->int:
	return 1 if fixed_card.is_empty() else int(fixed_card["preset"]["pick"])

func select_rider(rider:Race.Bike):
	var idx:=race.field.find(rider)
	active_mission=fixed_card if idx==recommended_index() else {}
	selected=idx
	audio.play(Cue.SELECT)
	queue_redraw()

func recommendation(x:float,y:float):
	var star:=PackedVector2Array()
	for i in 10:
		star.append(Vector2(x,y)+Vector2.from_angle(i*PI/5-PI/2)*(6.3 if i%2==0 else 3.2))
	draw_colored_polygon(star,AMBER)

func grid_screen():
	box(10,16,32,32,CARD,16,Color("3b7454"),1)
	ln(29,25,21,32,WHITE,2.1)
	ln(21,32,29,39,WHITE,2.1)
	logo(46,32,96)
	var m_done:=missions.cleared_count()
	var m_total:=Missions.LIST.size()
	box(148,13,70,38,CARD,19,LIME if m_done==m_total else Color("439261"),1)
	medal(165,31,AMBER if m_done else SUB,0.66)
	txt("%d/%d"%[m_done,m_total],188,31,13,WHITE,true,0)
	box(344,12,40,40,CARD,20)
	speaker(364,32,sound and (prefs.effects or prefs.music))
	box(222,13,112,38,CARD,19)
	draw_arc(Vector2(243,32),7,-0.7,4.55,24,CYAN,1.7,true)
	poly([249,23,250,31,242,29],CYAN)
	txt("組み替え",258,31,14,WHITE,true)
	var sel:=race.field[selected]
	var pick:=recommended_index()
	var fixed:=not fixed_card.is_empty()
	draw_texture_rect(CITY,Rect2(14,63,372,94),false)
	poly([14,63,223,63,182,157,14,157],Color("00160cf7"))
	brackets(14,63,372,94)
	draw_set_transform(Vector2(197,65),0,Vector2(0.81,0.81))
	cyclist(sel.no)
	draw_set_transform(Vector2.ZERO)
	box(0,157,400,47,INK)
	txt("%sライン  /  %s"%[Race.LINES[sel.group],Race.POSITIONS[sel.slot]],27,79,12,GROUPS[sel.group],true)
	number(sel.no,42,108,30)
	txt(Race.NAMES[sel.no-1],67,106,21,WHITE,true)
	txt("%s    持久 %d    瞬発 %d"%[Race.STYLES[sel.style],sel.endurance,sel.power],27,137,12,MUTED,true)
	txt("出走表",15,174,19,WHITE,true)
	if fixed:
		txt("目標　"+str(fixed_card.desc),383,176,12,AMBER,true,1)
	else:
		txt("400m × 2周半    9車立て",383,176,13,MUTED,false,1)
	box(12,191,376,27,Color("123a28"),4)
	for column in [["車",32],["選手名",88],["ライン",181],["脚質",242],["持久",298],["瞬発",357]]:
		txt(column[0],column[1],203,12,MUTED,true,0)
	for i in race.riders.size():
		var b:=race.riders[i]
		var y:=row_y(i)
		table_row(y,ROW_H,i,b==sel)
		number(b.no,32,y,26)
		txt(Race.NAMES[b.no-1],57,y-1,15,WHITE,true)
		if b==race.field[pick]: recommendation(133,y)
		txt(Race.LINES[b.group],153,y-1,14,GROUPS[b.group],true,0)
		txt(Race.POSITIONS[b.slot],188,y-1,13,WHITE,true,0)
		txt(Race.STYLES[b.style],242,y-1,13,LIME if b==sel else MUTED,true,0)
		for j in 2:
			var x:=298+59*j
			var stat:=b.endurance if j==0 else b.power
			txt(str(stat),x,y-4,16,WHITE,true,0)
			box(x-19,y+9,38,3,Color("31553f"),1)
			box(x-19,y+9,stat*38.0/99,3,CYAN if j==0 else Color("ffb570"),1)
	txt("初期並び",16,594,15,WHITE,true)
	if fixed:
		txt("フリーレース" if active_mission.is_empty() else str(fixed_card.name),89,595,11,RED if active_mission.is_empty() else AMBER,true)
	else:
		txt("← → で選択" if show_keys else "タップで選択",89,595,11,MUTED)
	box(204,582,184,25,Color("2d2816"),5)
	recommendation(217,595)
	var caption:="おすすめ　A番手　%d番車"%race.field[1].no
	if fixed:
		caption="指定の%d番車に戻す"%race.field[pick].no if active_mission.is_empty() else "指定 %d番車・変更で解除"%sel.no
	txt(caption,231,594,12,Color("ffce72"),true)
	arrow(31,LINEUP_Y,-1,LIME)
	for group in 3:
		var left:=lineup_x(group*3)-17
		box(left,LINEUP_Y-19,102,38,CARD,6)
		box(left+6,LINEUP_Y+20,90,2,GROUPS[group],1)
		if group>0: dot(left-5,LINEUP_Y,1.8,MUTED)
	for i in race.field.size():
		var x:=lineup_x(i)
		if i==selected: box(x-17,LINEUP_Y-17,34,34,INK,6,LIME,2)
		number(race.field[i].no,x,LINEUP_Y,26)
	var start_text:="%d番車でスタート"%sel.no
	if fixed: start_text=("%d番車でフリーレース" if active_mission.is_empty() else "%d番車で挑戦")%sel.no
	button(14,671,372,58,start_text,true)

func table_row(y:float,h:float,i:int,highlight:bool):
	if highlight:
		box(12,y-h/2,376,h,Color("10462c"),5,LIME,1)
		box(12,y-h/2+3,3,h-6,LIME,1)
	else:
		box(12,y-h/2,376,h,CARD if i%2==0 else Color("082015"))
		ln(16,y+h/2-0.5,384,y+h/2-0.5,Color("234834"),0.65)

const HALF_STRAIGHT:=74.0
const BANK_RX:=119.0
const BACK_LINE:=Race.FINAL_BACK-Race.LAP
# Both cameras use the same lateral coordinates for the two painted lines.
const OUTER_BAND:=3.0
const YELLOW_LINE:=10.5
const LINE_YELLOW:=Color("e4bc50")

func marking_path(offset:float)->PackedVector2Array:
	var path:=PackedVector2Array()
	for i in 257:
		path.append(track_pos(i*Race.LAP/256.0,offset))
	return path

func track_radius(offset:float)->float:
	return 59.0+offset*2.55

func track_pos(s:float,offset:float)->Vector2:
	var rx:=track_radius(offset)
	var ry:=bank_ry*rx/BANK_RX
	var d:=fposmod(s+Race.STRAIGHT/2,Race.LAP)
	var straight:=2*HALF_STRAIGHT
	if d<Race.STRAIGHT: return Vector2(200-HALF_STRAIGHT+straight*d/Race.STRAIGHT,bank_y+ry)
	d-=Race.STRAIGHT
	if d<Race.ARC:
		return Vector2(200+HALF_STRAIGHT+rx*sin(d/Race.R_C),bank_y+ry*cos(d/Race.R_C))
	d-=Race.ARC
	if d<Race.STRAIGHT: return Vector2(200+HALF_STRAIGHT-straight*d/Race.STRAIGHT,bank_y-ry)
	d-=Race.STRAIGHT
	return Vector2(200-HALF_STRAIGHT-rx*sin(d/Race.R_C),bank_y-ry*cos(d/Race.R_C))

func track_surface():
	# The artwork spans 400 x 300, with the outer rim 10 units from the top.
	draw_texture_rect(BANK,Rect2(0,HEADER_H,400,camera_y-HEADER_H),false)
	# Soft sweep underneath all live data and riders.
	var theta:=elapsed*0.74-1.1
	var points:=PackedVector2Array([Vector2(200,bank_y)])
	var shades:=PackedColorArray([Color("42ff9000")])
	for j in 15:
		var a:=theta-j*0.022
		points.append(Vector2(200+172*cos(a),bank_y+bank_ry*sin(a)))
		shades.append(Color(0.23,1,0.53,0.26*pow(1.0-j/14.0,2)))
	draw_polygon(points,shades)
	draw_polyline(white_path,Color("d8fbe4"),0.85,true)
	draw_polyline(yellow_path,Color(LINE_YELLOW,0.69),1.0,true)
	var back_x:=track_pos(BACK_LINE,0).x
	ln(back_x,bank_y-bank_ry*0.96,back_x,bank_y-bank_ry*0.49,Color("c5ffcf"),1.15)
	var start_y:float=bank_y+bank_ry*0.49
	var tiles:=roundi(bank_ry*0.47/4)
	var tile_h:float=bank_ry*0.47/tiles
	for i in tiles:
		for j in 2:
			box(196+j*4,start_y+i*tile_h,4,tile_h+0.2,INK if (i+j)%2==0 else WHITE)
	box(back_x-10,bank_y-bank_ry-6,20,15,INK,4,LIME)
	txt("B",back_x,bank_y-bank_ry+1,10,WHITE,true,0)
	box(178,bank_y+bank_ry-10,44,15,INK,4,LIME)
	txt("GOAL",200,bank_y+bank_ry-3,10,WHITE,true,0)

func stadium(status:String):
	track_surface()
	var gap:=clampf(bank_ry*0.262,22,46)
	var size:=clampi(roundi(gap*1.08),28,41)
	var b:=focus_rider()
	var label_size:=mini(17,mini(maxi(12,roundi(gap*0.49)),floori(212.0/maxi(1,status.length()))))
	var half:=minf(113,status.length()*label_size*0.5+11)
	if half<96:
		for side in [-1,1]:
			ln(200+side*half,bank_y-gap,200+side*97,bank_y-gap,MUTED,0.9)
	txt(status,200,bank_y-gap,label_size,WHITE,true,0,0.09)
	txt("-" if b.dq else str(race.order.find(b)+1),147,bank_y-2,size,WHITE,true,1,0.16)
	txt("位",162,bank_y+size*0.16,roundi(size*0.46),WHITE,true,0,0.1)
	ln(187,bank_y+size*0.42,199,bank_y-size*0.42,LIME,0.75)
	txt(str(roundi(b.v*Race.KMH_PER_UNIT)),254,bank_y-2,size,WHITE,true,1,0.15)
	txt("km/h",285,bank_y+size*0.16,roundi(size*0.38),WHITE,true,0,0.1)
	draw_order(b,bank_y+gap-2)
	draw_pack()

func draw_order(b:Race.Bike,y:float):
	var first:=0
	for i in 9:
		var x:=104+i*24
		var item:=race.order[i]
		var tint:Color=GROUPS[item.group]
		if item.dq:
			box(x-9,y-8,18,16,Color("2b1510"),3,RED)
			txt("失",x,y-1,11,RED,true,0)
			first=i+1
			continue
		elif item==b:
			glow(x,y,42,35,Color("ffab0080"))
			box(x-11,y-11,22,22,INK,5,AMBER,2)
			box(x-8,y-8,16,16,AMBER,3)
			txt(str(item.no),x,y-1,14,INK,true,0)
		else:
			box(x-9,y-8,18,16,INK.lerp(tint,0.15),3,Color(tint,0.7))
			box(x-6,y+6,12,2,COLORS[item.no-1])
			txt(str(item.no),x,y-2,12,WHITE,true,0)
		# 順位は並べ替えず、現在隣り合う同ラインだけを色でつなぐ。
		if i==8 or race.order[i+1].dq or race.order[i+1].group!=item.group:
			var left:=104+first*24-9
			var width:=x+9-left
			if bank_ry>=96:
				var middle:=left+width*0.5
				if i>first:
					box(left,y+13,width/2.0-8,2,tint,1)
					box(middle+8,y+13,width/2.0-8,2,tint,1)
				txt(Race.LINES[item.group],middle,y+14,10,tint,true,0)
			else:
				box(left,y+11,width,2,tint,1)
			first=i+1


# Simulation runs at 30 Hz. Sample the same instant for the two cameras,
# the track markings and the pedals, including on high refresh displays.
func retire_progress() -> float:
	return clampf((race.frame-race.finish_frame+blend)/42.0,0.0,1.0)

func focus_rider() -> Race.Bike:
	if race.finish_frame>=0 and not finish.presenting:
		for rider in race.order:
			if not rider.finished and not rider.dq: return rider
	return race.me

func view_s(b:Race.Bike) -> float:
	if b.dq:
		var t:=retire_progress()
		return b.s+b.v*42*t*(1.0-0.52*t)
	return lerpf(b.prev_s,b.s,blend)

func view_side(b:Race.Bike) -> float:
	if b.dq: return lerpf(b.offset,Race.OUTER,smoothstep(0.0,0.84,retire_progress()))
	return lerpf(b.prev_offset,b.offset,blend)

func view_crank(b:Race.Bike) -> float:
	return lerpf(b.prev_crank,b.crank,blend)

func draw_pack():
	var riders:=race.order.duplicate()
	riders.sort_custom(func(a,b): return track_pos(view_s(a),view_side(a)).y<track_pos(view_s(b),view_side(b)).y)
	if not race.gone: miniature(view_s(race.guide),view_side(race.guide),0,view_crank(race.guide),false)
	for b in riders:
		if b!=race.me and not b.dq: miniature(view_s(b),view_side(b),b.no,view_crank(b),b.sprint)
	var me:=race.me
	if not me.dq or retire_progress()<1:
		miniature(view_s(me),view_side(me),me.no,view_crank(me),me.sprint)

func miniature(s:float,offset:float,no:int,crank:float,attack:bool):
	var p:=track_pos(s,offset)
	var bike:=race.riders[no-1] if no else race.guide
	var ds:=maxf(bike.s-bike.prev_s,0.01)
	var slope:=(bike.offset-bike.prev_offset)/ds
	var dir:=(track_pos(s+0.4,offset+0.4*slope)-track_pos(s-0.4,offset-0.4*slope)).normalized()
	var radial:=Vector2(-dir.y,dir.x)
	if bike.dq:
		var alpha:=1.0-smoothstep(0.62,1.0,retire_progress())
		draw_line(p-dir*6,p+dir*6,Color(INK,alpha),4.5,true)
		draw_circle(p,3,Color(COLORS[no-1],alpha))
		draw_arc(p,8,0,TAU,24,Color(RED,alpha),1.5,true)
		return
	var mine:=no==race.me.no
	# True overhead projection, keeping the rider centered on the simulated line.
	var kit:Color=COLORS[no-1] if no else CYAN
	if mine:
		glow(p.x,p.y,36,36,Color("ff9e00b0"))
		draw_arc(p,9,0,TAU,28,AMBER,1.45,true)
	draw_line(p-dir*6.6,p+dir*6.6,INK,2.3,true)
	draw_line(p-dir*4,p+dir*2.5,INK,6.8,true)
	draw_line(p+dir*3-radial*3,p+dir*3+radial*3,WHITE,0.9,true)
	for side in [-1,1]:
		var foot:Vector2=p+dir*cos(crank)*side*1.65+radial*side*2.25
		draw_line(foot-dir*2,foot,kit.lightened(0.32),1.2,true)
	draw_line(p-dir*2,p+dir,kit,4.6,true)
	draw_circle(p+dir*3.4,2.5,INK,true,-1,true)
	draw_circle(p+dir*3.4,1.9,kit.lightened(0.23),true,-1,true)
	if attack: draw_line(p-dir*7,p-dir*11,AMBER,1.4,true)
	if mine:
		if offset>13: radial=-radial
		var marker:=p+radial*21
		draw_colored_polygon(PackedVector2Array([marker+dir*7,marker-dir*7,marker-radial*11]),INK)
		draw_colored_polygon(PackedVector2Array([marker+dir*5-radial,marker-dir*5-radial,marker-radial*9]),AMBER)

# Oblique view looking in from outside the track. Only the longitudinal
# coordinate tracks the player. Depth is shared by paint and tyre contacts.
# Leave room for both 68 px bicycles at the minimum following distance.
const TRACK_SCALE:=15.85
const CLOSE_SCALE:=1.12
const FRONT_TIP:=21.0+WHEEL_RADIUS+1.3
const CAMERA_X:=182.0
const INNER_EDGE:=-1.0/2.55  # track_radius(INNER_EDGE) == 58 in the overview
const OUTER_EDGE:=(BANK_RX-59.0)/2.55
const SURFACE:=preload("res://radar/surface.png")
var camera_s:=0.0
const SKYLINE:=preload("res://radar/skyline.png")

func depth_scale(offset:float)->float:
	return 1.0+0.18*(offset-Race.PACK_OFFSET)/Race.OUTER

func road_y(x:float,offset:float)->float:
	var depth:=(offset-INNER_EDGE)/(OUTER_EDGE-INNER_EDGE)
	var dx:=(x-CAMERA_X)/TRACK_SCALE
	# Approximate the curvature about the camera tangent. On a straight
	# the painted lines stay parallel and exactly stationary.
	# Sample into the bend so the leading edge enters the curve first.
	var phase:=fposmod(camera_s+dx/3.0,Race.LAP*0.5)
	var turn:=smoothstep(-15,15,minf(phase,Race.LAP*0.5-phase)-Race.STRAIGHT*0.5)
	return close_h*(0.49+0.46*depth*(0.91+0.09*depth))-turn*dx*dx*0.064

func road_point(s:float,offset:float)->Vector2:
	var x:=CAMERA_X+(s-camera_s)*TRACK_SCALE*depth_scale(offset)
	return Vector2(x,road_y(x,offset))

func road_path(offset:float)->PackedVector2Array:
	var path:=PackedVector2Array()
	for x in range(0,401,16):
		path.append(Vector2(x,road_y(x,offset)))
	return path

# Use the nearest copy of each track mark, including across the lap boundary.
func nearby_mark(mark:float)->float:
	return camera_s+wrapf(mark-camera_s,-Race.LAP/2,Race.LAP/2)

func draw_road():
	var inner:=road_path(INNER_EDGE)
	var outer:=road_path(OUTER_EDGE)
	var apron:=road_path(-3.6)
	var floor_edge:=PackedVector2Array([Vector2(400,close_h),Vector2(0,close_h)])
	draw_colored_polygon(apron+floor_edge,Color("793e2d"))
	draw_polyline(apron,Color("e79b6f"),0.95,true)
	draw_colored_polygon(outer+floor_edge,Color("071c14"))
	var uvs:=PackedVector2Array()
	for p in inner: uvs.append(Vector2(p.x/400,0))
	var bottom:=outer.duplicate()
	bottom.reverse()
	for p in bottom: uvs.append(Vector2(p.x/400,1))
	draw_polygon(inner+bottom,PackedColorArray([Color.WHITE]),uvs,SURFACE)
	# Short flecks move past at the same speed as the track.
	for i in 36:
		var offset:=fmod(i*7.61,22.0)
		var x:=fposmod(i*127-camera_s*TRACK_SCALE*depth_scale(offset),422)-21
		var y:=road_y(x,offset)
		ln(x,y,x+13,road_y(x+13,offset),Color("caffea32"),0.8)
	# The light pools follow the floodlights, independently of road texture.
	for i in 3:
		var lamp:=fposmod(70-camera_s*1.45,280)-280+i*280
		if lamp> -62 and lamp<462:
			glow(lamp,road_y(lamp,10),135,close_h*0.41,Color("caffbc25"))
	draw_polyline(inner,Color("e5f5eb"),1.65,true)
	draw_polyline(road_path(OUTER_BAND),Color("e3f2e6"),1.45,true)
	draw_polyline(road_path(YELLOW_LINE),LINE_YELLOW,1.65,true)
	draw_polyline(outer,Color("73c08c"),1.4,true)
	var back:=nearby_mark(BACK_LINE)
	if absf(back-camera_s)<19:
		var far_edge:=road_point(back,INNER_EDGE)
		var near_edge:=road_point(back,OUTER_EDGE)
		draw_line(far_edge,near_edge,Color("f5fff7"),2.6,true)
		box(near_edge.x-12,near_edge.y-12,24,20,INK,4,LIME)
		txt("B",near_edge.x,near_edge.y-3,15,WHITE,true,0)
	# Both ends of the chequered stripe follow the same perspective as the pack.
	# 判定座標は前輪の先端。追跡カメラの車体は中央が原点。
	var goal:=nearby_mark(0.0)+FRONT_TIP*CLOSE_SCALE/TRACK_SCALE
	if absf(goal-camera_s)<19:
		var count:=roundi(close_h*0.46/5)
		for i in count:
			var a:=lerpf(INNER_EDGE,OUTER_EDGE,float(i)/count)
			var b:=lerpf(INNER_EDGE,OUTER_EDGE,float(i+1)/count)
			for j in [-1,0]:
				var s:float=goal+j*0.39
				draw_colored_polygon(PackedVector2Array([road_point(s,a),road_point(s+0.39,a),
					road_point(s+0.39,b),road_point(s,b)]),WHITE if (i+j)%2 else INK)

func tracking_camera(wheel:Race.Bike=null):
	camera_s=view_s(focus_rider())
	if race.finish_frame>=0:
		camera_s=lerpf(view_s(race.me),camera_s,smoothstep(0.15,0.8,retire_progress()))
	var shift:=fposmod(camera_s*1.45,560)
	for i in 2:
		draw_texture_rect(SKYLINE,Rect2(i*560-shift,0,560.25,close_h*0.51),false)
	draw_road()
	var riders:=race.order.duplicate()
	if not race.gone: riders.append(race.guide)
	riders.sort_custom(func(a,b): return view_side(a)<view_side(b))
	for b in riders:
		if not b.dq or retire_progress()<1: close_rider(b,b==wheel)
	if race.finish_frame<0:
		var p:=road_point(camera_s,view_side(race.me))
		var y:=p.y-65*CLOSE_SCALE*depth_scale(view_side(race.me))
		poly([p.x-7,y,p.x+7,y,p.x,y+11],INK)
		poly([p.x-5,y+1,p.x+5,y+1,p.x,y+9],AMBER)
	if prefs.visual: feedback()
	if race.finish_frame<0:
		camera_alerts()
		throw_gauge()
	# Keep passing riders inside the portrait canvas on wider screens.
	box(-500,0,500,close_h,Color("000906"))
	box(400,0,500,close_h,Color("000906"))

# 集団やタッチ位置を揺らさず、追跡ビューの縁だけに手応えを出す。
func feedback():
	if race.finish_frame>=0: return
	var impact:=1.0-clampf((race.frame-hit_frame+blend)/9.0,0,1)
	if impact>0:
		var p:=road_point(camera_s,view_side(race.me))-Vector2(0,24)
		glow(p.x,p.y,168,96,Color(CYAN,impact*0.44))
		draw_arc(p,34+25*(1.0-impact),0,TAU,40,Color(CYAN,impact*0.85),2.0,true)
	var push:=1.0-clampf((race.frame-throw_fx+blend)/6.0,0,1)
	if push<=0: return
	for i in 8:
		var x:=float((i*71+throw_fx*7)%90)+(0.0 if i<4 else 320.0)
		var y:=close_h*(0.15+0.098*((i*3)%8))
		ln(x-50*(1-push),y,x+16+26*push,y-1,Color(AMBER if i%2 else WHITE,0.65*push),1.6)

# 印が右の明るい帯に入ってゴール線を越えるよう、押す目安を帯で示す。
func throw_gauge():
	if race.me.dq or race.me.s<Race.FINAL_STRAIGHT: return
	const SPAN:=30.0
	var y:=close_h-24
	panel(60,y-9,280,20,Color("00130ff2"),AMBER,6)
	var zone:=func(ticks:float)->float: return 330.0-260.0*clampf(ticks/SPAN,0.0,1.0)
	box(70,y-2,260,6,Color("304b40"),2)
	var from:float=zone.call(Race.THROW_HOLD_END)
	var to:float=zone.call(Race.THROW_CUE_END)
	box(from,y-5,to-from,12,LIME,2)
	var x:float=zone.call(race.ticks_to_line())
	box(x-2,y-7,4,16,AMBER if race.throw_frame>=0 else WHITE,1)

func camera_badge(text:String,tint:Color,right:=false):
	var w:=B.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+35
	var x:=390.0-w if right else 10.0
	panel(x,7,w,23,Color("00130ff2"),Color(tint,0.80),5)
	for i in 2:
		var a:=x+7+i*6
		poly([a,24,a+4,13,a+8,13,a+4,24],tint)
	txt(text,x+25,18,13,tint,true)

func camera_alerts():
	var b:=race.me
	if b.stagger>0: camera_badge("ブロックを受けた",RED)
	elif race.block_until>race.frame: camera_badge("ブロック成功",CYAN)
	elif race.frame-race.missed_block<16: camera_badge("ブロック空振り",AMBER)
	elif race.pressed_rider: camera_badge("牽制中",CYAN)
	elif b.blocked and b.sprint: camera_badge("前が詰まっています",RED)
	if b.tired: camera_badge("スタミナ切れ",RED,true)
	elif race.throw_frame>=0: camera_badge("ハンドル投げ！",AMBER,true)
	elif b.bank_v2>0.065: camera_badge("山下ろし",CYAN,true)
	elif b.climbing and not b.following: camera_badge("上り",AMBER,true)
	elif b.sprint: camera_badge("スパート！",AMBER,true)

func close_rider(b:Race.Bike,marked:=false):
	var s:=view_s(b)
	var offset:=view_side(b)
	var p:=road_point(s,offset)
	if p.x< -54 or p.x>454: return
	var sz:=CLOSE_SCALE*depth_scale(offset)
	# Use the actual lateral velocity so the front wheel leads the rear
	# into a move. When blocked, the bike points along the track again.
	var slope:=(b.offset-b.prev_offset)/maxf(b.s-b.prev_s,0.1)
	var tangent:=road_point(s+0.5,offset+slope*0.5)-road_point(s-0.5,offset-slope*0.5)
	var dir:=tangent.normalized()
	if b.dq:
		# 退避後は外側の画面下へ抜ける。レースの座標には書き戻さない。
		p.y+=smoothstep(0.63,1.0,retire_progress())*90.0
	if b==race.me and not b.dq:
		glow(p.x,p.y,112*sz,25,Color("ffba00a0"))
		for side in [-1,1]:
			var contact:Vector2=p+dir*side*21*sz
			glow(contact.x,contact.y+2,30,9,Color("ffaf08ce"))
	elif b==race.pressed_rider:
		glow(p.x,p.y+2,92*sz,20,Color("7deed2cf"))
		var normal:=dir.orthogonal()*float(-race.press_dir)
		var mark:=p+normal*6.0
		draw_line(mark-dir*7,mark+normal*3,CYAN,1.8,true)
		draw_line(mark+dir*7,mark+normal*3,CYAN,1.8,true)
	# Crank phase accumulates travelled distance, even on a wider bend.
	var wheel_turn:=view_crank(b)*TRACK_SCALE/(0.22*WHEEL_RADIUS*CLOSE_SCALE)
	racer(p,dir,sz,b.no,view_crank(b),b.sprint,true,wheel_turn)
	if marked:
		# racer が描いた後輪の中心。追走開始前は明るい弧、追走中は控えめな輪。
		var center:=pt(-21,WHEEL_RADIUS)
		var locked:=race.follow_target==b and race.me.following
		var radius:=(WHEEL_RADIUS+2.0)*sz
		glow(center.x,center.y,48*sz,48*sz,Color(LIME,0.22 if locked else 0.46))
		if locked:
			draw_arc(center,radius,0,TAU,32,Color(LIME,0.55),1.4,true)
		else:
			for i in 4:
				var angle:=i*PI/2
				draw_arc(center,radius,angle-0.53,angle+0.53,10,LIME,2.2,true)


func action_pad(rect:Rect2,down:bool):
	var x:=rect.position.x
	var y:=rect.get_center().y
	var b:=race.me
	var straight:=b.s>=Race.FINAL_STRAIGHT
	var head:=race.field[b.group*3]
	var label:=""
	var hint:="先頭に指示"
	var disabled:=b.finished or b.dq
	var ready:=false
	if straight:
		label="ハンドル投げ"
		if race.throw_frame>=0:
			disabled=true
			hint="投げた"
		elif not race.throw_ready():
			disabled=true
			hint="まだ"
		elif race.throw_window():
			ready=true
			hint="今だ！"
		elif race.ticks_to_line()<Race.THROW_CUE_END: hint="押せ！"
		elif race.ticks_to_line()<=Race.THROW_HOLD_END+5: hint="もうすぐ"
		else: hint="構えて"
	elif b.slot==0:
		label="ブロック"
		hint="番手に指示"
		if race.command_until>race.frame:
			disabled=true
			hint="あと %.1f 秒"%((race.command_until-race.frame)/float(Race.FPS))
		elif race.block_chance():
			ready=true
			hint="今だ！"
	else:
		var order:=race.team_action()
		label=Race.ORDER_NAMES[order]
		match order:
			Race.Order.GO:
				hint=race.attack_hint()
				disabled=head.tired or head.st<=0 or head.stagger>0
			Race.Order.CANCEL: hint=Race.ORDER_NAMES[race.pending_order]+"・解除"
			Race.Order.CUT: hint="出切って緩める"
			Race.Order.HOLD: hint="前を守る"
			Race.Order.NONE:
				disabled=true
				hint="先頭"
				if head.dq: label="失格"
				elif head.finished: label="ゴール"
				elif head.sprinting or head.s>=Race.FINAL_STRAIGHT: label="仕掛け中"
				elif race.team_order==Race.Order.HOLD: label="突っ張り中"
	var bg:=Color("332e22") if disabled else (Color("ff9e24") if down else Color("d99116"))
	var edge:=Color("6d6552") if disabled else (Color("fff2a8") if ready or down else Color("ffcb5a"))
	var ink:=Color("a8a090") if disabled else Color("231003")
	if not disabled and (down or ready or straight):
		glow(rect.get_center().x,y,rect.size.x+32,rect.size.y+28,Color("fff69895") if down or ready else Color("ff7c0032"))
	panel(x,rect.position.y,rect.size.x,rect.size.y,bg,edge,8)
	txt(label,x+14,y-1,20 if label.length()>4 else 22,ink,true,-1,0.08)
	var right_end:=rect.end.x-(32.0 if show_keys and prefs.guide else 12.0)
	if prefs.guide or ready or straight or disabled or race.pending_order!=Race.Order.NONE:
		var w:=maxf(52,hint.length()*12.0+14)
		box(right_end-w,y-11,w,22,Color("231003"),5)
		txt(hint,right_end-w*0.5,y-1,11,Color("fff9c7") if ready else Color("ffd486"),true,0)
	if show_keys and prefs.guide:
		box(rect.end.x-26,y-9,18,18,Color("231003"),3)
		txt("Z",rect.end.x-17,y-1,11,WHITE,true,0)
	if not straight and race.command_until>race.frame and b.slot==0:
		box(x+14,rect.end.y-7,rect.size.x-28,4,Color("23100345"),1)
		box(x+14,rect.end.y-7,(rect.size.x-28)*(1.0-(race.command_until-race.frame)/float(Race.BLOCK_CD)),4,ink,1)

func side_pad(rect:Rect2,action:int,down:bool):
	var x:=rect.get_center().x
	var y:=rect.get_center().y
	# step() increments frame before evaluating the next tap.
	var armed:bool=not down and race.can_second_tap(action,race.frame+1)
	var side:=race.open_side() if prefs.guide else 0
	var open:bool=side!=0 and (action==Race.OUT)==(side>0)
	if open: glow(x,y,rect.size.x+28,rect.size.y+24,Color("ffcb5a90"))
	var tone:=AMBER if armed or open else Color("6bdeff")
	panel(rect.position.x,rect.position.y,rect.size.x,rect.size.y,Color("145675") if down else Color("0a2c40"),tone if down or armed or open else Color("3385a4"),9)
	var axis:=Vector2.UP if action==Race.IN else Vector2.DOWN
	var mid:=Vector2(x-28,y-8 if prefs.guide or armed else y)
	var across:=axis.orthogonal()
	draw_line(mid-axis*7,mid+axis*2,tone,3.8,true)
	draw_colored_polygon(PackedVector2Array([mid+axis*10,mid+across*6.5,mid-across*6.5]),tone)
	txt(PAD_NAMES[action],x+10,mid.y,20,WHITE,true,0)
	if prefs.guide or armed: txt("もう1回" if armed else ("空いてる！" if open else "2連打でブロック"),x,y+16,11 if armed or open else 10,tone,true,0)
	if show_keys and prefs.guide:
		txt("↑" if action==Race.IN else "↓",rect.end.x-13,rect.position.y+12,11,MUTED,true,0)

func pedal_pad(rect:Rect2,action:int,down:bool):
	var x:=rect.get_center().x
	var y:=rect.get_center().y
	var push:=action==Race.PACE_UP
	var bg:=Color("1b6844") if (push and down) else (Color("12472f") if push else (Color("2b4338") if down else Color("0b231b")))
	var edge:=LIME if (push and down) else (Color("4cc47c") if push else (Color("7bc59a") if down else Color("35644d")))
	if push and down:
		glow(x,y,rect.size.x+20,rect.size.y+16,Color("5bff9748"))
	panel(rect.position.x,rect.position.y,rect.size.x,rect.size.y,bg,edge,11)
	var axis:=Vector2.RIGHT if push else Vector2.LEFT
	var mid:=Vector2(x,y-14)
	var across:=axis.orthogonal()
	var icon_color:=LIME if push else MUTED
	draw_line(mid-axis*10,mid+axis*2,WHITE if down else icon_color,5.0,true)
	draw_colored_polygon(PackedVector2Array([mid+axis*12,mid+across*9,mid-across*9]),WHITE if down else icon_color)
	txt(PAD_NAMES[action],x,y+14,24 if push else 20,WHITE,true,0)
	if show_keys and prefs.guide:
		txt("→" if push else "←",rect.end.x-15,rect.position.y+14,12,WHITE if down else MUTED,true,0)

func pad():
	var mask:=controls()
	for a in PAD:
		var rect:Rect2=PAD[a]
		rect.position.y+=bottom_shift+PAD_SHIFT
		var down:=bool(mask&a)
		if down: rect.position.y+=2
		if a==Race.ACTION:
			action_pad(rect,down)
		elif a&SIDE_MASK:
			side_pad(rect,a,down)
		else:
			pedal_pad(rect,a,down)

func dashboard(phase:String,accent:Color):
	var y:=HEADER_H/2-1
	logo(7,y,103)
	poly([114,y+2,122,y-13,191,y-13,187,y,180,y+13,110,y+13],accent)
	txt(phase,149,y-1,16,INK,true,0,0.11)
	var progress:=view_s(race.order[0])/Race.LAP
	for j in 3:
		var x:=j*134
		box(x,HEADER_H-3,132,3,Color("22432f"))
		box(x,HEADER_H-3,132*clampf(progress-j,0,1),3,accent)
	var metres:=maxi(0,ceili((Race.FINISH-view_s(focus_rider()))*Race.METRES))
	txt("残り",207,y,12,WHITE,true,0,0.07)
	glow(255,y,101,42,Color("5bff9722"))
	txt(str(metres),280,y-2,24 if metres>=1000 else 29,WHITE,true,1,0.12)
	txt("m",294,y+4,14,WHITE,true,0,0.09)
	ln(307,y-12,307,y+12,Color("45905b"))
	speaker(333,y,sound and (prefs.effects or prefs.music))
	for x in [371,380]: box(x,y-8,5,16,WHITE,1)

func stamina_meter(y:float, energy:float):
	txt("スタミナ",20,y,11,WHITE,true)
	var color:=LIME
	var end_color:=Color("b7ffb9")
	var start_color:=Color("1ace89")
	if energy<=0.2:
		color=RED
		end_color=Color("ffb580")
		start_color=Color("f15031")
	elif energy<=0.35:
		color=Color("ffcd48")
		end_color=Color("fff895")
		start_color=Color("ffaa17")
	var right:=77.0+246.0*energy
	box(77,y-3,246,6,Color("304b40"),2)
	if energy>0.0:
		draw_polygon(PackedVector2Array([Vector2(77,y-3),Vector2(right,y-3),Vector2(right,y+3),Vector2(77,y+3)]),
			PackedColorArray([start_color,end_color,end_color,start_color]))
	for i in range(1,10):
		var x:=77.0+24.6*i
		box(x-0.5,y-3,1,6,Color("0322168c"))
	if energy>0.0 and energy<1.0: box(right-1,y-5,2.5,10,WHITE,1)
	txt(str(ceili(energy*100)),364,y-1,16,color,true,1,0.12)
	txt("%",369,y,10,color,true)

func pace_meter(y:float):
	txt("PACE",21,y,11,WHITE,true)
	var level:=race.pace_readout
	var orange:=Color("ffad3c")
	for i in range(1,Race.MAX_PACE+1):
		var x:=76.5+(i-1)*24.6
		# 1〜6は温存(緑)、7〜9はペース駆け(黄)、10は全力(橙赤)。
		var on_color:Color=Color("4ee68c") if i<=6 else (Color("ffcf48") if i<=9 else Color("ff6e40"))
		var off_color:Color=Color("1f3f33") if i<=6 else (Color("3a3922") if i<=9 else Color("43261f"))
		poly([x,y-5.5,x+17,y-5.5,x+22.5,y,x+17,y+5.5,x,y+5.5,x+5.5,y],
			on_color if i<=level else off_color)
		if i==race.pace_level: box(x+4,y+7.5,15,2,WHITE,1)
	var readout_color:Color=Color("4ee68c") if level<=6 else (Color("ffcf48") if level<=9 else orange)
	txt(str(level),356,y-1,16,readout_color,true,1,0.1)
	txt("/10",360,y,10,MUTED,true)

func team_status(y:float):
	var b:=race.me
	var head:=race.field[b.group*3]
	var tone:Color=GROUPS[b.group]
	if b==head:
		txt("%sライン  /  先頭"%Race.LINES[b.group],130,y,12,tone,true)
		return
	txt("%s先頭"%Race.LINES[b.group],127,y,11,tone,true)
	number(head.no,171,y+1,16)
	if head.dq or head.finished:
		txt("失格" if head.dq else "ゴール",190,y,11,RED if head.dq else MUTED,true)
		return
	var color:=RED if head.energy<0.25 else (AMBER if head.energy<0.5 else tone)
	box(185,y-2,36,5,Color("254236"),2)
	box(185,y-2,36*head.energy,5,color,2)
	txt("%d%%"%roundi(head.energy*100),258,y,11,color,true,1)

func race_screen():
	blend=clampf(accumulator/DT,0.0,1.0)
	if finish.presenting: blend=clampf(race.me.fin_key-race.frame+1.0,0,1)
	var b:=race.me
	var phase := "失格" if b.dq else ("ゴール" if b.time>=0 else ("最終周" if race.last_lap else ("打鐘" if race.bell else ("赤板" if race.red else "誘導中"))))
	var phase_color := RED if b.dq else (LIME if race.last_lap else (AMBER if race.bell else (RED if race.red else LIME)))
	var status = Race.HINTS[b.style] if prefs.guide else Race.LINES[b.group]+"ライン　"+Race.POSITIONS[b.slot]
	var side:=race.open_side() if prefs.guide else 0
	if ready_frame<=READY_FRAMES: status="まもなくスタート"
	elif race.finish_frame>=0 and retire_progress()>=0.8: status="観戦　%d番車を追跡"%focus_rider().no
	elif b.dq: status="誘導員追い抜きで失格"
	elif b.time>=0: status=banner
	elif race.throw_frame>=0: status="ハンドル投げ！"
	elif side!=0: status="前が塞がっている！　%sへ出せ！"%("外" if side>0 else "内")
	elif prefs.guide and b.s>=Race.FINAL_STRAIGHT: status="踏んで、ゴール直前にハンドル投げ！"
	elif prefs.guide and elapsed<expires: status=banner
	elif race.frame<race.message_until: status=race.message
	elif prefs.guide and race.pacer and not race.akaban: status="踏む・引くでペース調整"
	elif prefs.guide and race.akaban and not race.bell: status="後方のラインに注意"
	dashboard(phase,phase_color)
	stadium(status)
	var wheel:=race.release_target() if prefs.guide and ready_frame>READY_FRAMES else null
	draw_set_transform(Vector2(0,camera_y))
	tracking_camera(wheel)
	draw_set_transform(Vector2.ZERO)
	var y:=camera_y+close_h
	if finish.presenting and finish.close_call:
		txt("接戦！",200,y+70,27,AMBER,true,0,0.1)
		txt("ゴール線での前輪の位置を比較",200,y+110,14,MUTED,true,0)
		return
	if race.finish_frame>=0:
		spectator_panel(y)
		return
	box(10,y,380,HUD_H,Color("081f17"),5)
	box(20,y+4,22,17,Color("ffdb36"),3)
	txt(str(b.no),31,y+11,13,INK,true,0,0.12)
	var rider_name:String=Race.NAMES[b.no-1]
	var size:=13 if B.get_string_size(rider_name,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x<=63 else 12
	txt(rider_name,50,y+12,size,WHITE,true)
	box(120,y+6,1,13,Color("335042"))
	team_status(y+11)
	box(20,y+24,360,1,Color("355541"))
	stamina_meter(y+35,b.energy)
	pace_meter(y+53.5)
	var info:="設定 %d"%race.pace_level
	var color:=MUTED
	if b.following and wheel and wheel==race.follow_target:
		info="自動追走"
		color=LIME
	elif wheel:
		info="追走可"
		color=CYAN
	elif controls()&(Race.PACE_UP|Race.EASE): color=WHITE
	var draft:=b.shelter>0
	var right:=322 if draft else 380
	var width:=56
	box(right-width,y+4,width,16,Color("12382b"),4)
	txt(info,right-width*0.5,y+12,11,color,true,0)
	if draft:
		box(327,y+4,53,16,Color("31291a"),4)
		txt("風よけ弱" if b.side_draft else "風よけ",353,y+12,11,Color("ffc266"),true,0)
	pad()

func spectator_panel(y:float):
	var me:=race.me
	var focus:=focus_rider()
	var count:=0
	for r in race.riders:
		if not r.dq and not r.finished: count+=1
	panel(14,y+12,372,94,CARD,RED if me.dq else LIME,10)
	number(me.no,40,y+40,27)
	txt(Race.NAMES[me.no-1],65,y+39,17,WHITE,true)
	txt("失格" if me.dq else "%d着"%(race.order.find(me)+1),363,y+38,23,RED if me.dq else LIME,true,1)
	ln(27,y+61,373,y+61,Color("335042"))
	txt("誘導員追い抜き" if me.dq else "走行中　%d人"%count,31,y+82,14,MUTED,true)
	txt("追跡　%d番車"%focus.no,364,y+82,14,CYAN,true,1)
	var r:=skip_rect()
	var enabled:=race.frame-race.finish_frame>=SKIP_DELAY and not fast_forward
	button(int(r.position.x),int(r.position.y),int(r.size.x),int(r.size.y),"集計中…" if fast_forward else "結果を見る",enabled)

# Approximate margins for the game. Use wheel fractions for close finishes,
# then quarter lengths and half lengths, measured from the previous finisher.
static func margin_text(m:float)->String:
	if m<0: return ""
	if m<0.015: return "微差"
	if m<0.05: return "タイヤ差"
	const WHEEL:=0.67
	const BIKE:=1.70
	if m<WHEEL*0.875:
		return ["1/8車輪","1/4車輪","1/2車輪","3/4車輪"][0 if m<WHEEL*0.1875 else (1 if m<WHEEL*0.375 else (2 if m<WHEEL*0.625 else 3))]
	if m<(WHEEL+BIKE*0.5)/2: return "1車輪"
	if m<BIKE*0.625: return "1/2車身"
	if m<BIKE*0.875: return "3/4車身"
	if m>=BIKE*10: return "大差"
	var halves:=roundi(2*m/BIKE)
	if halves%2: return "%d車身1/2"%floori(halves/2.0)
	return "%d車身"%floori(halves/2.0)

func finish_overlay():
	var win:=finish.rank==1
	var y:=roundf(page_h*0.5)
	if finish.photo_time<0:
		var accent:=AMBER if win else LIME
		var t:=1.0-finish.hold/(0.55 if win and not finish.close_call else 0.32)
		var mid:=bank_y
		box(0,0,400,page_h,Color(WHITE,0.14*maxf(0,1-5*t)))
		if finish.close_call:
			panel(61,mid-47,278,94,INK,AMBER,10)
			txt("写真判定",200,mid-3,26,AMBER,true,0,0.08)
			return
		glow(200,mid,465,178,Color(accent,0.4))
		panel(48,mid-47,304,94,Color("041b12"),accent,12)
		if win:
			for j in 20:
				var x:=fmod(19.0+float(j*151),376.0)+12
				var py:=mid-88+fmod(37*j+122*t,164)
				if absf(py-mid)>47 or absf(x-200)>153:
					ln(x,py,x-4,py+6,AMBER if j%2 else LIME,2.5)
		txt("VICTORY" if win else "FINISH",87,mid-15,18,accent,true,-1,0.12)
		txt("投げ成功！" if race.throw_success() else "%d番車  %s"%[race.me.no,Race.NAMES[race.me.no-1]],87,mid+14,13,WHITE,true)
		txt("%d 着"%finish.rank,267,mid-3,40,accent,true,0,0.12)
		return
	# 同一縮尺の二段表示。先着車の通過時点で前輪の先端と判定線が重なる。
	var frozen:=finish.photo_time>=Finish.SLOW_TIME
	var top:=y-202.0
	var ahead:=finish.pair[0]
	var other:=finish.pair[1]
	var a:=finish.sample(ahead)
	var pixels:=64.0*Race.METRES
	var line:=maxf(309.0,208.0+(Race.FINISH-a.x)*pixels)
	box(0,0,400,page_h,Color("000c08fa"))
	panel(12,top,376,404,Color("061d14"),Color("50856b"),10)
	txt("写真判定",29,top+24,19,WHITE,true)
	txt("PHOTO FINISH" if frozen else "SLOW REPLAY",366,top+24,13,AMBER if frozen else CYAN,true,1,0.09)
	for i in 2:
		var bike:=finish.pair[i]
		var road:=top+172+i*134
		var pose:=finish.sample(bike)
		var tip:=line+(pose.x-Race.FINISH)*pixels
		var mine:=bike==race.me
		var color:=AMBER if mine else CYAN
		box(20,road-123,360,130,Color("11392b") if mine else Color("0c2a20"))
		for j in 18:
			var tick:=24.0+20*j+fposmod(line,20.0)
			ln(tick,road+4,tick,road-4 if j%2 else road-10,Color("5a937c"))
		ln(21,road,379,road,Color("6c9c83"))
		number(bike.no,45,road-100,26)
		txt(Race.NAMES[bike.no-1],65,road-102,13,WHITE,true)
		txt("あなた" if mine else "相手",33,road-72,12,color,true)
		var scale_bike:=1.62
		racer(Vector2(tip-FRONT_TIP*scale_bike,road),Vector2.RIGHT,scale_bike,bike.no,pose.y,true,true,pose.x*pixels/(WHEEL_RADIUS*scale_bike))
		if frozen:
			var mark:=road-WHEEL_RADIUS*scale_bike
			draw_circle(Vector2(tip,mark),3,color)
			draw_arc(Vector2(tip,mark),8,0,TAU,24,color,1.6,true)
			txt("%d着"%(race.order.find(bike)+1),371,road-99,16,color,true,1)
	if line<378:
		ln(line,top+48,line,top+313,WHITE,1.5)
		for i in 2:
			var h:=top+48+i*265
			var d:=1 if i==0 else -1
			poly([line-6,h,line+6,h,line,h+d*8],WHITE)
	var flash:=finish.photo_time-Finish.SLOW_TIME
	if frozen and flash<0.1: box(20,top+48,360,265,Color(WHITE,0.4*(1-flash*10)))
	if frozen and win:
		glow(200,top-44,310,89,Color("ffad0955"))
		txt("VICTORY   1 着",200,top-46,26,AMBER,true,0,0.1)
		if race.throw_success(): txt("ハンドル投げ成功！",200,top-18,13,WHITE,true,0)
	txt("%d番車が先着"%ahead.no if frozen else "ゴール線まで",32,top+341,18,WHITE,true)
	txt(margin_text(other.gap_m) if frozen else "判定中",364,top+341,19,AMBER,true,1)
	ln(28,top+362,372,top+362,Color("38624b"))
	txt("タップで続ける",200,top+381,13,MUTED,true,0)


# 実測した区間や着差に基づく助言。別の操作なら勝てた、と断定しない。
func throw_tip(rank:int)->String:
	var b:=race.me
	if race.throw_clipped and not race.throw_success():
		return "前輪を出せず。投げる前に横の空きを探そう"
	if race.throw_success():
		if rank<race.results.size():
			var behind:=race.results[rank]
			if behind.finished and behind.gap_m>=0 and behind.gap_m<race.throw_at_line*Race.METRES:
				return "ハンドル投げが決め手！　%sで先着"%margin_text(behind.gap_m)
		return "投げ成功！　ゴールに合わせて前輪を出せた"
	if race.throw_ticks>Race.THROW_HOLD_END:
		return "投げが早め。緑の帯に入るまで待とう"
	if race.throw_ticks>0 and race.throw_ticks<=Race.THROW_CUE_END:
		return "投げが遅め。次は緑の帯の前半で押そう"
	if rank>1 and b.gap_m>=0 and b.gap_m<Race.THROW_REACH*Race.METRES and race.throw_frame<0:
		return "前と%s。緑の帯でハンドル投げを試そう"%margin_text(b.gap_m)
	return ""

func race_tip(rank:int)->String:
	var b:=race.me
	if b.dq: return "誘導員を追い抜いて失格。退避までは後ろで脚をためよう"
	var move:=race.winning_move(b)
	var tip:=throw_tip(rank)
	if rank==1:
		if not active_mission.is_empty():
			var id:String=active_mission.id
			if id in ["win_sashi","win_sweep","win_escape","weak_escape"] and move!=({"win_sashi":"差","win_sweep":"捲"}).get(id,"逃"):
				return "今回は「%s」で１着。目標は%s"%[move,active_mission.desc]
		if race.throw_success(): return tip
		if move=="逃": return "先頭で風を受けながら、最後まで逃げ切った！"
		if move=="差":
			var passed:=race._rank_at_c4(b)
			return "４角から%d人を抜いて差し切った！"%passed if passed>0 else "直線で差し切った！"
		return "捲りが決まった！　４角からゴールまで伸びた"
	if race.straight_blocked>=4:
		return "直線で前が詰まった。４角で空いた側へ出よう"
	if race.throw_clipped and not race.throw_success(): return tip
	if not tip.is_empty() and b.gap_m<Race.THROW_REACH*Race.METRES: return tip
	if b.spent_at>0:
		return "残り%dmで脚を使い切った。次は仕掛けを遅らせよう"%ceili(b.spent_at)
	if not tip.is_empty(): return tip
	if move=="マ": return "前の選手を追って２着。１着狙いなら４角で横へ"
	if race.straight_drive==0:
		return "直線で全力に入らず。出口から「踏む」を長押し"
	if b.energy>0.28:
		return "スタミナ%d%%残し。次は少し早く踏み出そう"%roundi(b.energy*100)
	var delta:=race._rank_at_straight(b)+1-rank
	if delta>0: return "直線で%d人抜き。次はもう少し前で直線に入ろう"%delta
	if delta<0: return "直線で%d人に抜かれた。風よけを使って脚を残そう"%-delta
	return "直線で順位は変わらず。４角の位置取りを変えよう"

func result_summary(rank:int)->String:
	if not newly_cleared.is_empty():
		var first:Dictionary=newly_cleared[0]
		for entry in newly_cleared:
			if entry.id==active_mission.get("id",""): first=entry
		var prefix:="指定選手で達成！" if first.id==active_mission.get("id","") else "ミッション達成！"
		return "%s %s%s"%[prefix,first.name,(" ほか%d"%(newly_cleared.size()-1) if newly_cleared.size()>1 else "")]
	if race.me.dq: return "誘導中の追い抜き"
	var run:="直線入口 %d位 → %d着"%[race._rank_at_straight(race.me)+1,rank]
	if race.attack_at>=0: run+="　全力 残り%dm"%roundi(race.attack_at)
	return run


func result_screen():
	var b:=race.me
	var rank:=race.results.find(b)+1
	logo(16,31,142)
	var m_done:=missions.cleared_count()
	var m_total:=Missions.LIST.size()
	box(188,16,96,30,CARD,15,LIME if not newly_cleared.is_empty() else Color("439261"),1)
	medal(207,30,AMBER if m_done else SUB,0.64)
	txt("%d/%d"%[m_done,m_total],245,30,13,LIME if not newly_cleared.is_empty() else WHITE,true,0)
	txt("レース結果",382,31,17,WHITE,true,1)
	panel(14,62,372,114,Color("0a3321"),LIME if not newly_cleared.is_empty() else Color("549f74"),10)
	if b.dq:
		txt("失格",67,103,30,RED,true,0)
	else:
		txt(str(rank),54,100,53,LIME,true,0,0.12)
		txt("着",91,111,20,WHITE,true,0)
	ln(117,78,111.7,135,Color("578e65"))
	number(b.no,142,88,24)
	txt(Race.NAMES[b.no-1],163,86,16,WHITE,true)
	if b.closing_time>=0:
		txt("上がり",284,87,12,MUTED,true,0)
		txt("%.1f"%b.closing_time,354,85,23,LIME,true,1,0.08)
		txt("秒",365,89,12,WHITE,true,0)
	txt(result_summary(rank),130,117,12,AMBER if not newly_cleared.is_empty() else CYAN,true)
	ln(25,135,375,135,Color("38634e"))
	var tip:=race_tip(rank)
	var size:=13 if B.get_string_size(tip,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x<=348 else 11
	txt(tip,200,155,size,WHITE,true,0)
	box(12,183,376,27,Color("123a28"),4)
	for col in [["着",27],["車",56],["選手名",107],["脚質",161],["着差",216],["上がり",279],["決",326],["B",366]]:
		txt(col[0],col[1],195,12,MUTED,true,0)
	for i in race.results.size():
		var r:=race.results[i]
		var y:=230+40*i
		table_row(y,40,i,r==b)
		var place:="失格" if r.dq else (str(i+1) if r.finished else "未着")
		txt(place,28,y-1,17 if r.finished else 11,RED if r.dq else (LIME if r==b else WHITE),true,0)
		number(r.no,56,y,26)
		txt(Race.NAMES[r.no-1],76,y-8,14,WHITE,true)
		txt("%s・%s"%[Race.LINES[r.group],Race.POSITIONS[r.slot]],76,y+9,10,GROUPS[r.group],true)
		txt(Race.STYLES[r.style].left(1),161,y-1,14,WHITE,true,0)
		if i>0 and r.finished:
			txt(margin_text(r.gap_m),216,y-1,11,WHITE,true,0)
		var value:="%.1f"%r.closing_time if r.closing_time>=0 else "ー"
		txt(value,279,y-1,16,LIME if r==b else WHITE,true,0)
		txt(race.winning_move(r),326,y-1,15,WHITE,true,0)
		if r==race.back_leader:
			txt("B",366,y-1,14,AMBER,true,0)
	txt("上がり  最終B線からゴール線通過まで",15,580,11,MUTED,true)
	txt("B  最終B線先頭",385,580,11,MUTED,true,1)
	button(14,601,180,51,"選手を変える")
	button(206,601,180,51,"新しい出走表")
	button(14,669,372,59,"もう一度走る",true)
