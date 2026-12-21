extends "res://canvas.gd"
const Race = preload("res://race.gd")
const DT := 1.0/Race.FPS
enum {GRID, RUN, PAUSE, RESULT}
var state := GRID
var race := Race.new()
var selected := 1
const Audio=preload("res://race_audio.gd")
const Cue=Audio.Cue
var audio:=Audio.new()
var sound:=true:
	set(value):
		sound=value
		audio.enabled=value
		if not value: audio.silence()
var fast_forward:=false
var hit_frame:=-100
var kick_frame:=-100
const SKIP_DELAY:=18
var contacts := {}
var ready_frame := 0
var pending := 0
const KEY_ACTION := {KEY_LEFT:Race.IN, KEY_RIGHT:Race.OUT, KEY_UP:Race.PACE_UP, KEY_DOWN:Race.EASE, KEY_Z:Race.ACTION}
const PAD_NAMES := {Race.IN:"内へ",Race.OUT:"外へ",Race.PACE_UP:"上げる",Race.EASE:"引く"}
const PAD := {Race.PACE_UP:Rect2(67,548,98,51), Race.IN:Rect2(14,603,99,58), Race.OUT:Rect2(118,603,99,58), Race.EASE:Rect2(67,665,98,51), Race.ACTION:Rect2(232,562,154,143)}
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
const PAD_IDLE := preload("res://radar/pad.png")
const PAD_ON := preload("res://radar/lit.png")
const ACTION_PAD := preload("res://radar/push.png")

func _ready():
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	race.draw_field(randi())
	selected=race.field.find(race.riders[0])
	get_viewport().size_changed.connect(resize)
	resize()
	add_child(audio)

func resize():
	var size:=get_viewport_rect().size
	var playing:=state==RUN or state==PAUSE
	page_h=clampf(roundf(400*size.y/size.x),656.0,900.0) if playing else 748.0
	bottom_shift=page_h-748
	# Keep the control area fixed and give the tracking view slightly more room.
	var stats_y:=float(PAD[Race.PACE_UP].position.y)+bottom_shift+PAD_SHIFT-7-HUD_H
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
	if next==RESULT:
		audio.crowd(false)
	elif next!=RUN:
		audio.silence()
	contacts.clear()
	keys.clear()
	race.tap_hist = {Race.IN:-9999, Race.OUT:-9999}
	pending=0
	resize()

func start():
	audio.silence()
	fast_forward=false
	hit_frame=-100
	kick_frame=-100
	race.reset(selected)
	accumulator = 0
	ready_frame = 0
	elapsed = 0
	banner = "自動追走　誘導員の追い抜きは失格"
	expires = 1.33
	switch(RUN)

func shuffle_field():
	race.draw_field(randi())
	selected = race.field.find(race.riders[0])
	audio.play(Cue.CHANGE)
	switch(GRID)

func press(p: Vector2,id: int):
	if state == RESULT and Time.get_ticks_msec()<lock_until: return
	var audio_center:=Vector2(364,32) if state==GRID else Vector2(333,HEADER_H-22)
	if state in [GRID,RUN] and p.distance_to(audio_center) < 22:
		sound = not sound
		audio.play(Cue.CHANGE)
		queue_redraw()
		return
	match state:
		GRID:
			if p.y < 58 and p.x>212 and p.x<341:
				shuffle_field()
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
			elif race.finish_frame>=0:
				if skip_rect().has_point(p): request_results()
			elif p.y >= PAD[Race.PACE_UP].position.y+bottom_shift+PAD_SHIFT-3:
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
			if p.y >= 664:
				start()
			elif p.y>=596:
				if p.x<200: switch(GRID)
				else: shuffle_field()

func action_down(action: int):
	if ready_frame>90: pending |= action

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
	if contacts.get(id,0)!=action and action: action_down(action)
	contacts[id]=action

func controls()->int:
	var mask:=0
	for a in contacts.values(): mask|=a
	for a in keys.values(): mask|=a
	return mask

func _input(event):
	if event is InputEventKey:
		var k = event.keycode
		if not event.pressed:
			keys.erase(k)
			return
		if event.echo: return
		if k in [KEY_ESCAPE,KEY_P]:
			if state==RUN: switch(PAUSE)
			elif state==PAUSE: switch(RUN)
			elif state==RESULT: switch(GRID)
		elif state==RUN:
			if race.finish_frame>=0:
				if k in [KEY_ENTER,KEY_SPACE]: request_results()
			elif KEY_ACTION.has(k):
				keys[k]=KEY_ACTION[k]
				action_down(keys[k])
		elif state==GRID:
			if k in [KEY_ENTER,KEY_SPACE]: start()
			elif k==KEY_R: shuffle_field()
			elif k in [KEY_UP,KEY_DOWN]:
				var row:=race.field[selected].no-1
				select_rider(race.riders[posmod(row+(1 if k==KEY_DOWN else -1),9)])
		elif state==RESULT and Time.get_ticks_msec()>lock_until:
			if k in [KEY_ENTER,KEY_SPACE]: start()
			elif k==KEY_R: shuffle_field()
		elif state==PAUSE and k in [KEY_ENTER,KEY_SPACE]: switch(RUN)
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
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
		fast_forward=true
		audio.silence()

func _race_tick(buttons:int):
	var cuts:=race.cut_count
	var block:=race.block_until
	var last:=race.last_lap
	var red:=race.akaban
	var kick:=race.next_kick
	race.step(buttons|pending,pending)
	pending=0
	elapsed=race.frame*DT
	if race.frame==race.finish_frame:
		contacts.clear()
		keys.clear()
		if race.me.dq:
			audio.play(Cue.FOUL)
		else:
			banner="%d 着でフィニッシュ！"%(race.order.find(race.me)+1)
			audio.play(Cue.FINISH)
		return
	if race.bell_strike: audio.play(Cue.BELL)
	if race.last_lap and not last: audio.play(Cue.LAST)
	if race.cut_count!=cuts or (race.akaban and not red): audio.play(Cue.CHANGE)
	if race.finish_frame>=0: return
	if race.block_until!=block:
		hit_frame=race.frame
		audio.play(Cue.HIT)
	elif race.missed_block==race.frame:
		audio.play(Cue.MISS)
	if race.next_kick!=kick:
		kick_frame=race.frame
		audio.play(Cue.KICK)

func _process(delta):
	if state!=RUN: return
	if fast_forward:
		# 着順・着差は通常の固定ステップで計算し、描画ごとに処理を分割する。
		for i in 60:
			if not race.results.is_empty(): break
			race.step(0)
	else:
		accumulator += minf(delta,0.25)
	var buttons:=controls()
	while accumulator>=DT and race.results.is_empty():
		accumulator-=DT
		if ready_frame<=90:
			if ready_frame%30==0: audio.play(Cue.START if ready_frame==90 else Cue.SELECT)
			ready_frame+=1
			continue
		_race_tick(buttons if race.finish_frame<0 else 0)
	audio.crowd(not fast_forward and race.last_lap and race.results.is_empty())
	if not race.results.is_empty():
		lock_until=Time.get_ticks_msec()+400
		switch(RESULT)
	queue_redraw()

func _draw():
	box(0,0,400,page_h,INK)
	if state==GRID: grid_screen()
	elif state==RESULT: result_screen()
	else:
		race_screen()
		if state==PAUSE:
			box(0,0,400,page_h,Color("001008ce"))
			draw_set_transform(Vector2(0,bottom_shift*0.5))
			panel(32,228,336,302,CARD,LIME,16)
			txt("一時停止",200,256,21,WHITE,true,0)
			if race.finish_frame>=0:
				txt("レースに戻ると観戦を再開します",200,286,13,WHITE,true,0)
			else:
				txt("↑↓でペース調整　右ボタンはZ",200,282,12,WHITE,true,0)
				txt("左右は押す間だけ移動　・　２連打でブロック",200,302,12,MUTED,false,0)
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
	speaker(364,32,sound)

# selected is an index into race.field (line order), not the car number.
const ROW_H:=40.0
const LINEUP_Y:=631.0

func row_y(i:int)->float:
	return 238+i*ROW_H

func lineup_x(i:int)->float:
	return 73+i*34+floori(i/3.0)*10

func select_rider(rider:Race.Bike):
	selected=race.field.find(rider)
	audio.play(Cue.SELECT)
	queue_redraw()

func grid_screen():
	header()
	box(222,13,112,38,CARD,19)
	draw_arc(Vector2(243,32),7,-0.7,4.55,24,CYAN,1.7,true)
	poly([249,23,250,31,242,29],CYAN)
	txt("組み替え",258,31,14,WHITE,true)
	var sel:=race.field[selected]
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
	txt("400m × 3周    9車立て",383,176,13,MUTED,false,1)
	box(12,191,376,27,Color("123a28"),4)
	for column in [["車",32],["選手名",88],["ライン",181],["脚質",242],["持久",298],["瞬発",357]]:
		txt(column[0],column[1],203,12,MUTED,true,0)
	for i in race.riders.size():
		var b:=race.riders[i]
		var y:=row_y(i)
		table_row(y,ROW_H,i,b==sel)
		number(b.no,32,y,26)
		txt(Race.NAMES[b.no-1],57,y-1,15,WHITE,true)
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
	txt("行か車番をタップして選択",383,595,12,MUTED,false,1)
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
	button(14,671,372,58,"%d番車でスタート"%sel.no,true)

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
	for i in 9:
		var x:=104+i*24
		var y:=bank_y+gap
		var item:=race.order[i]
		if item.dq:
			box(x-9,y-8,18,16,Color("2b1510"),3,RED)
			txt("失",x,y-1,11,RED,true,0)
		elif item==b:
			glow(x,y,42,35,Color("ffab0080"))
			box(x-11,y-11,22,22,INK,5,AMBER,2)
			box(x-8,y-8,16,16,AMBER,3)
			txt(str(item.no),x,y-1,14,INK,true,0)
		else:
			box(x-9,y-8,18,16,Color("102e1b"),3,Color("487959"))
			box(x-6,y+6,12,2,COLORS[item.no-1])
			txt(str(item.no),x,y-2,12,WHITE,true,0)
	draw_pack()


# Simulation runs at 30 Hz. Sample the same instant for the two cameras,
# the track markings and the pedals, including on high refresh displays.
func retire_progress() -> float:
	return clampf((race.frame-race.finish_frame+blend)/42.0,0.0,1.0)

func focus_rider() -> Race.Bike:
	if race.finish_frame>=0:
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
	var goal:=nearby_mark(0.0)
	if absf(goal-camera_s)<19:
		var count:=roundi(close_h*0.46/5)
		for i in count:
			var a:=lerpf(INNER_EDGE,OUTER_EDGE,float(i)/count)
			var b:=lerpf(INNER_EDGE,OUTER_EDGE,float(i+1)/count)
			for j in [-1,0]:
				var s:float=goal+j*0.39
				draw_colored_polygon(PackedVector2Array([road_point(s,a),road_point(s+0.39,a),
					road_point(s+0.39,b),road_point(s,b)]),WHITE if (i+j)%2 else INK)

func tracking_camera():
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
		if not b.dq or retire_progress()<1: close_rider(b)
	if race.finish_frame<0:
		var p:=road_point(camera_s,view_side(race.me))
		var y:=p.y-65*CLOSE_SCALE*depth_scale(view_side(race.me))
		poly([p.x-7,y,p.x+7,y,p.x,y+11],INK)
		poly([p.x-5,y+1,p.x+5,y+1,p.x,y+9],AMBER)
	feedback()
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
	var push:=1.0-clampf((race.frame-kick_frame+blend)/6.0,0,1)
	if push<=0: return
	for i in 8:
		var x:=float((i*71+kick_frame*7)%90)+(0.0 if i<4 else 320.0)
		var y:=close_h*(0.15+0.098*((i*3)%8))
		ln(x-50*(1-push),y,x+16+26*push,y-1,Color(AMBER if i%2 else WHITE,0.65*push),1.6)

func close_rider(b:Race.Bike):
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
	# Crank phase accumulates travelled distance, even on a wider bend.
	var wheel_turn:=view_crank(b)*TRACK_SCALE/(0.22*WHEEL_RADIUS*CLOSE_SCALE)
	racer(p,dir,sz,b.no,view_crank(b),b.sprint,true,wheel_turn)


func action_pad(rect:Rect2,down:bool):
	var x:=rect.get_center().x
	var y:=rect.get_center().y
	var b:=race.me
	var straight:=b.s>=Race.FINAL_STRAIGHT
	var head:=race.field[b.group*3]
	var label:=""
	var hint:="先頭に指示"
	var disabled:=b.finished or b.dq
	var ready:=false
	if straight:
		label="もがく"
		hint="連打"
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
	var tint:=Color("948b78") if disabled else (Color("ffb477") if down else Color.WHITE)
	draw_texture_rect(ACTION_PAD,rect.grow(8),false,tint)
	if not disabled and (down or ready or straight):
		glow(x,y,180,145,Color("fff698b0") if down or ready else Color("ff7c003b"))
		brackets(rect.position.x,rect.position.y,rect.size.x,rect.size.y)
	var ink:=Color("231003")
	var w:=maxf(60,hint.length()*14.0+18)
	box(x-w/2,y-40,w,21,ink,5)
	txt(hint,x,y-30,13,Color("fff9c7") if ready else Color("ffd486"),true,0)
	txt(label,x-2,y+5,24 if label.length()>4 else (30 if label.length()==4 else 36),ink,true,0,0.1)
	if straight:
		for j in 5:
			box(x-44+j*18,y+32,15,5,ink if race.kick*5>j else Color("23100345"),1)
	elif race.command_until>race.frame and b.slot==0:
		box(x-44,y+32,88,4,Color("23100345"),1)
		box(x-44,y+32,88*(1.0-(race.command_until-race.frame)/float(Race.BLOCK_CD)),4,ink,1)

func pad():
	var mask:=controls()
	for a in PAD:
		var rect:Rect2=PAD[a]
		rect.position.y+=bottom_shift+PAD_SHIFT
		var down:=bool(mask&a)
		if down: rect.position.y+=2
		var x:=rect.get_center().x
		var y:=rect.get_center().y
		if a==Race.ACTION:
			action_pad(rect,down)
		else:
			draw_texture_rect(PAD_ON if down else PAD_IDLE,rect.grow(8),false)
			var axis:=Vector2.LEFT if a==Race.IN else (Vector2.RIGHT if a==Race.OUT else (Vector2.UP if a==Race.PACE_UP else Vector2.DOWN))
			var mid:=Vector2(x,y-11)
			var normal:=axis.orthogonal()
			draw_line(mid-axis*6,mid,WHITE,5,true)
			draw_colored_polygon(PackedVector2Array([mid+axis*8,mid+normal*7-axis,mid-normal*7-axis]),WHITE)
			txt(PAD_NAMES[a],x,y+9,17,WHITE,true,0)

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
	speaker(333,y,sound)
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
		poly([x,y-5.5,x+17,y-5.5,x+22.5,y,x+17,y+5.5,x,y+5.5,x+5.5,y],
			orange if i<=level else Color("29473b"))
		if i==race.pace_level: box(x+4,y+7.5,15,2,WHITE,1)
	txt(str(level),356,y-1,16,orange,true,1,0.1)
	txt("/10",360,y,10,MUTED,true)

func race_screen():
	blend=clampf(accumulator/DT,0.0,1.0)
	var b:=race.me
	var phase := "失格" if b.dq else ("ゴール" if b.time>=0 else ("最終周" if race.last_lap else ("打鐘" if race.bell else ("赤板" if race.red else "誘導中"))))
	var phase_color := RED if b.dq else (LIME if race.last_lap else (AMBER if race.bell else (RED if race.red else LIME)))
	var status = Race.HINTS[b.style]
	if ready_frame<=90: status="スタートまで  %d"%maxi(1,3-floori(ready_frame/30.0))
	elif race.finish_frame>=0 and retire_progress()>=0.8: status="観戦　%d番車を追跡"%focus_rider().no
	elif b.dq: status="誘導員追い抜きで失格"
	elif b.time>=0: status=banner
	elif b.s>=Race.FINAL_STRAIGHT: status="もがくを連打！"
	elif elapsed<expires: status=banner
	elif race.frame<race.message_until: status=race.message
	elif race.pacer and not race.akaban: status="↑ ↓ でペース調整"
	elif race.akaban and not race.bell: status="後方のラインに注意"
	dashboard(phase,phase_color)
	stadium(status)
	draw_set_transform(Vector2(0,camera_y))
	tracking_camera()
	draw_set_transform(Vector2.ZERO)
	var y:=camera_y+close_h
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
	txt(str(race.order.find(b)+1),145,y+11,16,WHITE,true,1,0.12)
	txt("位",149,y+12,11,WHITE,true)
	box(20,y+24,360,1,Color("355541"))
	stamina_meter(y+35,b.energy)
	pace_meter(y+53.5)
	var info:="設定 %d"%race.pace_level
	var color:=MUTED
	if b.stagger>0: info="ブロックを受けた！"; color=RED
	elif race.block_until>race.frame: info="ブロック成功"; color=CYAN
	elif race.frame-race.missed_block<16: info="ブロック空振り"; color=AMBER
	elif b.tired: info="スタミナ切れ"; color=RED
	elif b.blocked and b.sprint: info="前が詰まっています"; color=RED
	elif b.bank_v2>0.065: info="山下ろし"; color=CYAN
	elif b.climbing and not b.following: info="上り"; color=AMBER
	elif race.kick>0: info="もがき中"; color=AMBER
	elif b.sprint: info="スパート！"; color=AMBER
	elif b.following:
		info="自動追走"
		color=LIME
	elif controls()&(Race.PACE_UP|Race.EASE): color=WHITE
	var draft:=b.shelter>0
	var right:=322 if draft else 380
	var width:=maxi(63,info.length()*11+12)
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

func result_screen():
	var b:=race.me
	var rank:=race.results.find(b)+1
	logo(16,31)
	txt("レース結果",382,31,17,WHITE,true,1)
	panel(14,62,372,87,Color("0a3321"),Color("549f74"),10)
	if b.dq:
		txt("失格",67,103,30,RED,true,0)
	else:
		txt(str(rank),54,100,53,LIME,true,0,0.12)
		txt("着",91,111,20,WHITE,true,0)
	ln(117,78,112,132,Color("578e65"))
	number(b.no,142,88,24)
	txt(Race.NAMES[b.no-1],163,86,16,WHITE,true)
	if b.closing_time>=0:
		txt("上がり",284,87,12,MUTED,true,0)
		txt("%.1f"%b.closing_time,354,85,23,LIME,true,1,0.08)
		txt("秒",365,89,12,WHITE,true,0)
	var tip:="仕掛けを変えて再挑戦"
	if b.dq: tip="誘導員の追い抜きで失格"
	elif rank==1: tip="ラインを読んで先頭でゴール！"
	elif b.spent_at>0: tip="残り %dm でスタミナ切れ。次は遅めに"%int(b.spent_at)
	elif b.energy>0.28: tip="脚に余裕あり。次は早めに踏もう"
	elif b.blocked: tip="早めに外へ出て進路を確保しよう"
	txt(tip,130,121,12,CYAN,true)
	box(12,160,376,27,Color("123a28"),4)
	for col in [["着",28],["車",60],["選手名",113],["着差",205],["上がり",276],["決",326],["B",366]]:
		txt(col[0],col[1],172,12,MUTED,true,0)
	for i in race.results.size():
		var r:=race.results[i]
		var y:=208+42*i
		table_row(y,42,i,r==b)
		var place:="失格" if r.dq else (str(i+1) if r.finished else "未着")
		txt(place,28,y-1,17 if r.finished else 11,RED if r.dq else (LIME if r==b else WHITE),true,0)
		number(r.no,60,y,26)
		txt(Race.NAMES[r.no-1],83,y-8,14,WHITE,true)
		txt("%s・%s"%[Race.LINES[r.group],Race.POSITIONS[r.slot]],83,y+9,10,GROUPS[r.group],true)
		if i>0 and r.finished:
			txt(margin_text(r.gap_m),205,y-1,12,WHITE,true,0)
		var value:="%.1f"%r.closing_time if r.closing_time>=0 else "ー"
		txt(value,276,y-1,16,LIME if r==b else WHITE,true,0)
		txt(race.winning_move(r),326,y-1,15,WHITE,true,0)
		if r==race.back_leader:
			txt("B",366,y-1,14,AMBER,true,0)
	txt("上がり  最終B線からゴール線通過まで",15,580,11,MUTED,true)
	txt("B  最終B線先頭",385,580,11,MUTED,true,1)
	button(14,601,180,51,"選手を変える")
	button(206,601,180,51,"新しい出走表")
	button(14,669,372,59,"もう一度走る",true)
