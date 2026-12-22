extends "res://canvas.gd"
const SKY=preload("res://radar/skyline.png")
const TAR=preload("res://radar/surface.png")
const BG=Color("031712")
const EDGE=Color("32604b")
const GR=Color("57ff9f")
const SUB=Color("9cbeb1")
const Missions=preload("res://missions.gd")
const Race=preload("res://race.gd")
const HOME_RECTS:=[Rect2(22,461,356,82), Rect2(22,556,356,86), Rect2(22,657,172,60), Rect2(206,657,172,60)]
const BACK_RECT:=Rect2(4,6,54,56)
const MENU_ACTION:=Rect2(22,637,356,65)
const SETTINGS:=[
	["music","BGM","メニューとレースの音楽"],
	["effects","効果音","打鐘、歓声、操作音など"],
	["guide","操作ガイド","ボタンの補足や追走の目印を表示"],
	["visual","レース演出","ブロックの光、ゴール演出と写真判定"],
	["vibrate","振動","ブロック成功とゴールで振動"],
]
var missions:=Missions.new()
var mission_cursor:=0
var home_cursor:=-1
var setting_cursor:=-1
var prefs:={"music":true,"effects":true,"guide":true,"visual":true,"vibrate":false}
var can_vibrate:=false
var menu_clock:=0.0
var settings_saved:=true

func tier_rect(i:int)->Rect2:
	return Rect2(20+120*i,87,120,51)

func mission_tile_rect(i:int)->Rect2:
	return Rect2(21,154+(i%4)*78,358,70)

func setting_rect(i:int)->Rect2:
	return Rect2(21,108+i*99,358,88)

func card(rect:Rect2,bg:Color,edge:Color,cut:=10):
	panel(rect.position.x,rect.position.y,rect.size.x,rect.size.y,bg,edge,cut)

func chevron(x,y,c,s=5):
	ln(x-s,y-s,x,y,c,2)
	ln(x,y,x-s,y+s,c,2)

func ring(x,y,r,c,w=2):
	draw_arc(Vector2(x,y),r,0,TAU,48,c,w,true)

func medal(x,y,c,sz:=1.0):
	if sz!=1.0:
		draw_set_transform(Vector2(x,y),0,Vector2.ONE*sz)
		x=0
		y=0
	ring(x,y-3,9,c,2.2)
	dot(x,y-3,4,c)
	poly([x-7,y+5,x-10,y+15,x-5,y+13,x-2,y+16,x,y+8],c)
	poly([x+7,y+5,x+10,y+15,x+5,y+13,x+2,y+16,x,y+8],c)
	if sz!=1.0: draw_set_transform(Vector2.ZERO)

func flag(x,y):
	ln(x-11,y-12,x-16,y+15,INK,2.3)
	for i in 5:
		for j in 3:
			if (i+j)%2: continue
			var a=x-10+i*5-j
			var b=y-12+j*5
			poly([a,b,a+5,b,a+4,b+5,a-1,b+5],INK)

func gear(x,y):
	ring(x,y,8.4,WHITE,2.4)
	for i in 8:
		var d=Vector2.from_angle(i*PI/4)
		draw_line(Vector2(x,y)+d*8,Vector2(x,y)+d*11,WHITE,3.4,true)
	dot(x,y,3.3,WHITE)

func progress_bar(x,y,n,w):
	for i in Missions.LIST.size():
		box(x+i*w,y,w-3,4,GR if i<n else Color("315044"))

func dash(x,y,w,c):
	for i in 3:
		var a=x+i*9
		poly([a,y+w,a+w*0.52,y,a+w*0.52+5,y,a+5,y+w],c)

func title_screen():
	draw_texture_rect(SKY,Rect2(-92,72,763,253),false)
	fade(72,166,true)
	glow(205,198,560,300,Color("0a512d55"))
	for i in 9:
		ln(-24,40+i*20,424,-120+i*20,Color("449c7626"))
	logo(26,103,348)
	txt("400m  ×  2周半　/　9車立て",200,161,13,Color("d2eadb"),true,0)
	poly([0,305,400,245,400,492,0,492],Color("112e25"))
	var scroll:=fmod(menu_clock*245,164)
	for j in 4:
		draw_texture_rect(TAR,Rect2(j*164-scroll,311,164,160),false,Color("8ca8965a"))
	for pair in [[305,WHITE,2],[313,Color("d67e56"),7],[322,WHITE,1],[361,Color("ddd588"),1],[452,SUB,2]]:
		ln(-5,pair[0],405,pair[0]-60,pair[1],pair[2])
	for i in 18:
		var yy=240+(i*59)%205
		var length:=32+i*39%90
		var x:=400.0-fposmod(menu_clock*370+i*147,540)
		ln(x,yy-x*0.145,x+length,yy-(x+length)*0.145,Color("91ffaa38"),1)
	var spin:=menu_clock*7.2
	racer(Vector2(44+sin(menu_clock*1.8)*7,365),Vector2(1,-0.145),2.65,4,0.36+spin,true,true,2.3+spin*2.7)
	racer(Vector2(132+sin(menu_clock*1.2)*10,350),Vector2(1,-0.145),2.95,3,2.6+spin*1.03,true,true,1.5+spin*2.7)
	racer(Vector2(253,408),Vector2(1,-0.145),3.98,1,0.36+spin,true,true,1.5+spin*2.7)
	fade(396,78,false)
	box(0,474,400,24,BG)
	card(HOME_RECTS[0],GR,GR,12)
	flag(60,502)
	txt("フリーレース",93,501,25,INK,true)
	dash(323,490,23,INK)
	card(HOME_RECTS[1],Color("0a2d22"),EDGE,10)
	medal(57,597,GR)
	txt("ミッション",92,585,21,WHITE,true)
	var cleared:=missions.cleared_count()
	progress_bar(93,611,cleared,18)
	txt("%d / %d"%[cleared,Missions.LIST.size()],308,586,15,GR,true,1)
	chevron(350,598,GR,7)
	for i in 2:
		var x=22+i*184
		card(HOME_RECTS[2+i],Color("09231b"),Color("204936"),8)
		if i:
			gear(x+53,687)
			txt("設定",x+79,687,16,WHITE,true)
		else:
			ring(x+42,687,10,WHITE,1.7)
			txt("?",x+42,687,14,WHITE,true,0)
			txt("遊び方",x+66,687,16,WHITE,true)
	if home_cursor>=0:
		var r:Rect2=HOME_RECTS[home_cursor].grow(4)
		brackets(r.position.x,r.position.y,r.size.x,r.size.y)
	txt("v"+str(ProjectSettings.get_setting("application/config/version")),200,769,11,Color("779c8c"),false,0)

func fade(y:float,h:float,reverse:bool):
	var a:=BG if reverse else Color(BG,0)
	var b:=Color(BG,0) if reverse else BG
	draw_polygon(PackedVector2Array([Vector2(0,y),Vector2(400,y),Vector2(400,y+h),Vector2(0,y+h)]),PackedColorArray([a,a,b,b]))

func menu_header(heading:String):
	glow(150,0,500,245,Color("16553777"))
	ln(35,25,24,35,WHITE,2.5)
	ln(24,35,35,45,WHITE,2.5)
	txt(heading,58,34,24,WHITE,true)

func missions_screen():
	menu_header("ミッション")
	var cleared:=missions.cleared_count()
	txt("%d / %d 達成"%[cleared,Missions.LIST.size()],375,37,14,GR,true,1)
	progress_bar(23,72,cleared,29.8)
	var cur:Dictionary=Missions.LIST[mission_cursor]
	var tier:int=cur.tier
	for i in 3:
		var tab:=tier_rect(i)
		txt(Missions.TIER_NAMES[i]+"級",tab.get_center().x,112,17,GR if i==tier else SUB,true,0)
		box(tab.position.x,tab.end.y-3,119,3 if i==tier else 1,GR if i==tier else EDGE)
	for i in range(tier*4,tier*4+4):
		var entry:Dictionary=Missions.LIST[i]
		var r:=mission_tile_rect(i)
		var selected_row:=i==mission_cursor
		var done:=missions.is_cleared(entry.id)
		var tone:=AMBER if done else (GR if selected_row else Color("9fb6ac"))
		card(r,Color("11422e") if selected_row else Color("09271e"),GR if selected_row else Color("204535"),8)
		var x:=58
		var m:=r.get_center().y
		poly([x-22,m-13,x,m-25,x+22,m-13,x+22,m+13,x,m+25,x-22,m+13],Color(tone,0.14))
		txt(entry.badge,x,m,23 if entry.badge.length()==1 else 17,tone,true,0)
		txt(entry.name,99,m-13,17,GR if selected_row else WHITE,true)
		txt(entry.desc,99,m+13,13,Color("bbd3c8"))
		if done:
			dot(346,m,11,AMBER)
			ln(341,m,345,m+4,INK,2)
			ln(345,m+4,352,m-4,INK,2)
		elif selected_row:
			dot(347,m,6,GR)
			ring(347,m,10,GR,1.5)
		else: ring(347,m,9,EDGE,1.5)
	ln(22,478,378,478,EDGE)
	var pick:int=cur.preset.pick
	var rider:Array=cur.preset.riders[pick]
	var fixed_done:=missions.is_fixed_cleared(cur.id)
	txt(cur.name,24,508,20,WHITE,true)
	txt("指定選手で達成済み" if fixed_done else "指定選手",374,508,12,AMBER if fixed_done else SUB,true,1)
	number(rider[0],41,554,31)
	txt("%sライン%s"%[Race.LINES[floori(pick/3.0)],Race.POSITIONS[pick%3]],70,553,16,WHITE,true)
	txt(Race.STYLES[rider[1]],198,553,15,GR,true)
	txt(cur.tip,23,598,14,Color("c4ded0"))
	card(MENU_ACTION,GR,GR)
	txt("%d番車で%s"%[rider[0],"再挑戦" if fixed_done else "挑戦"],200,669,21,INK,true,0)
	chevron(347,669,INK,6)
	txt("フリーレースでも達成できます",200,728,12,SUB,false,0)

func settings_screen(audible:bool):
	menu_header("設定")
	txt("変更は自動保存されます" if settings_saved else "設定を保存できませんでした",328,35,12,SUB,false,1)
	box(344,12,40,40,CARD,20)
	speaker(364,32,audible)
	ln(22,76,378,76,EDGE)
	for i in SETTINGS.size():
		var item:Array=SETTINGS[i]
		var available:bool=item[0]!="vibrate" or can_vibrate
		var on:bool=available and prefs[item[0]]
		var r:=setting_rect(i)
		var y:=r.get_center().y
		card(r,Color("09271e"),GR if i==setting_cursor else Color("254637"))
		txt(item[1],41,y-14,18,WHITE if available else SUB,true)
		txt(item[2] if available else "この端末では利用できません",41,y+15,12,SUB)
		if available:
			box(302,y-14,56,28,GR if on else Color("3b534b"),14)
			dot(344 if on else 316,y,10,INK if on else WHITE)
		else: txt("非対応",355,y,13,SUB,true,1)
	card(MENU_ACTION,GR,GR)
	txt("戻る",200,669,20,INK,true,0)

