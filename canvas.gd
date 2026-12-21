extends Node2D
const INK := Color("001109")
const CARD := Color("0a281b")
const MUTED := Color("a2c5af")
const WHITE := Color("fffdf1")
const LIME := Color("5bff97")
const CYAN := Color("7deed2")
const RED := Color("ff795f")
const AMBER := Color("ffad09")
const LOGO := preload("res://radar/logo.png")
const GLOW := preload("res://radar/glow.png")
const CITY := preload("res://radar/city.png")
const COLORS := [Color("f8fbff"),Color("0b0e16"),Color("ef4149"),Color("306df5"),Color("ffcf28"),Color("159b65"),Color("ff8035"),Color("f776b6"),Color("9859e8")]
const GROUPS := [Color("6effab"),Color("74dce6"),Color("f6c871")]
const F := preload("res://fonts/Medium.ttf")
const B := preload("res://fonts/Heavy.ttf")
var styles := {}

func box(x: float,y: float,w: float,h: float,c: Color,r:=0,border:=Color.TRANSPARENT,thick:=1):
	if w <= 0 or h <= 0: return
	if not r and border.a == 0:
		draw_rect(Rect2(x,y,w,h),c)
		return
	var key := [c,r,border,thick]
	if not styles.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = c
		s.set_corner_radius_all(r)
		s.border_color = border
		s.set_border_width_all(thick if border.a>0 else 0)
		styles[key] = s
	draw_style_box(styles[key],Rect2(x,y,w,h))

func ln(x: float,y: float,u: float,v: float,c: Color,w:=1.0):
	draw_line(Vector2(x,y),Vector2(u,v),c,w,true)

func poly(coords: Array, c: Color):
	var pts := PackedVector2Array()
	for i in range(0,coords.size(),2):
		pts.append(Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(pts,c)

func dot(x: float,y: float,r: float,c: Color):
	draw_circle(Vector2(x,y),r,c,true,-1,true)

# Text centers vertically around y, align -1/0/1 = left/center/right.
func txt(t: String,x: float,y: float,size: int,c:=WHITE,bold:=false,align:=-1,slant:=0.0):
	var f: Font = B if bold else F
	var width := f.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var p := Vector2(roundf(x-width*(align+1)*0.5),roundf(y+(f.get_ascent(size)-f.get_descent(size))*0.5))
	if slant != 0:
		draw_set_transform_matrix(Transform2D(Vector2.RIGHT,Vector2(-slant,1),p))
		p = Vector2.ZERO
	draw_string(f,p,t,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)
	if slant != 0: draw_set_transform_matrix(Transform2D.IDENTITY)

func contrast(no: int) -> Color:
	return INK if no in [1,5,7,8] else WHITE

func number(no: int,x: float,y: float,d:=26.0):
	box(x-d/2,y-d/2,d,d,COLORS[no-1],roundi(d*0.21),Color("99aa99") if no==2 else Color.TRANSPARENT)
	txt(str(no),x,y,d*0.67 as int,contrast(no),true,0)

func logo(x:float,y:float,w:=184.0):
	var h:=w*64.0/300
	draw_texture_rect(LOGO,Rect2(x,y-h/2,w,h),false)

func glow(x:float,y:float,w:float,h:float,c:Color):
	draw_texture_rect(GLOW,Rect2(x-w/2,y-h/2,w,h),false,c)

func panel(x:float,y:float,w:float,h:float,c:Color,edge:Color,cut:=8.0):
	var points:=PackedVector2Array([Vector2(x,y+cut),Vector2(x+cut,y),Vector2(x+w-cut*0.6,y),
		Vector2(x+w,y+cut*0.6),Vector2(x+w,y+h-cut),Vector2(x+w-cut,y+h),
		Vector2(x+cut*0.6,y+h),Vector2(x,y+h-cut*0.6)])
	draw_colored_polygon(points,c)
	points.append(points[0])
	draw_polyline(points,edge,1.15,true)

func brackets(x:float,y:float,w:float,h:float):
	for i in [-1,1]:
		for j in [-1,1]:
			var a:float=x+w*(i+1)/2
			var b:float=y+h*(j+1)/2
			ln(a,b,a-i*10,b,LIME,1.2)
			ln(a,b,a,b-j*8,LIME,1.2)


func speaker(x: float,y: float,enabled: bool):
	poly([x-10,y-3,x-6,y-3,x-1,y-8,x-1,y+8,x-6,y+3,x-10,y+3],WHITE)
	if enabled:
		for r in [6,10]:
			draw_arc(Vector2(x-1,y),r,-0.85,0.85,14,WHITE,1.7,true)
	else:
		ln(x+3,y-3,x+9,y+3,WHITE,1.8)
		ln(x+3,y+3,x+9,y-3,WHITE,1.8)

func arrow(x: float,y: float,dir: int,c: Color):
	ln(x-dir*9,y,x+dir*8,y,c,2.4)
	ln(x+dir,y-7,x+dir*8,y,c,2.4)
	ln(x+dir,y+7,x+dir*8,y,c,2.4)

func cyclist(no: int):
	# Low racing position. Local origin is the top-left of the illustration.
	var kit: Color = COLORS[no-1]
	var shade := kit.darkened(0.37)
	var lit := kit.lightened(0.38)
	var navy := Color("02180e")
	var trim := Color("34614a")
	var skin := Color("f3a56f")
	var tan := Color("af5841")
	for x in [49,175]:
		dot(x,121,43,navy)
		draw_arc(Vector2(x,121),43,0,TAU,60,Color("78aaaf"),1.5,true)
		dot(x,121,34,Color("0c3626"))
		for a in 12:
			draw_line(Vector2(x,121),Vector2(x,121)+Vector2.from_angle(PI*a/6.0)*33,trim,1,true)
		draw_arc(Vector2(x,121),37,3.6,5.0,18,kit,2,true)
	# Far leg and frame
	poly([76,67,95,62,107,95,84,126,74,121,89,95],tan)
	poly([52,120,87,78,108,120],Color("193b48"))
	for v in [[49,121,83,76],[49,121,108,121],[83,76,108,121],[83,76,151,69],[151,69,108,121],[149,64,175,121]]:
		ln(v[0],v[1],v[2],v[3],Color("050f1f"),7)
		ln(v[0],v[1],v[2],v[3],Color("c3dded"),3)
	ln(78,65,85,80,navy,6)
	box(61,65,39,6,navy,3)
	ln(148,67,177,61,navy,5)
	draw_arc(Vector2(178,71),10,-1.9,1.9,24,navy,5,true)
	dot(108,121,13,navy)
	ln(108,121,128,109,WHITE,3)
	# Near leg
	poly([98,51,130,61,137,68,136,80,125,105,134,111,134,115,108,114,107,107,116,99,119,81,91,76],skin)
	poly([97,70,133,69,124,78,120,94,114,102,119,79,98,76],tan)
	poly([115,95,127,99,124,107,112,105],WHITE)
	poly([111,103,125,106,137,113,136,116,108,115],navy)
	# Shorts, jersey, folds and sleeve
	poly([67,49,79,39,103,42,119,55,111,81,77,68,66,62],navy)
	poly([67,57,80,45,106,48,80,50],trim)
	poly([108,52,115,54,107,78,101,76],kit)
	poly([76,41,100,23,123,14,147,11,160,17,157,39,127,49,105,54,88,47],kit)
	poly([75,42,113,38,143,24,152,40,116,49,104,56,94,49],shade)
	poly([80,39,103,21,126,13,147,11,114,21],lit)
	poly([88,38,114,29,105,36],lit)
	poly([103,45,123,39,114,46],kit)
	poly([111,22,130,17,136,33,118,38],WHITE)
	# Arm and glove
	poly([148,25,161,29,150,52,179,60,175,68,138,63,134,55],skin)
	poly([135,53,146,59,174,64,174,69,137,63,133,58],tan)
	poly([138,21,150,16,158,21,163,32,155,47,134,41],kit)
	poly([135,36,157,41,154,47,133,42],shade)
	poly([172,58,184,58,189,64,187,72,181,68,172,68],navy)
	# Face, helmet vents and wraparound glasses
	poly([151,14,170,9,186,17,184,29,187,34,182,35,177,43,163,37,156,27,147,25],skin)
	poly([151,14,174,15,165,30,176,42,158,32],tan)
	poly([141,11,151,4,169,1,182,5,192,14,191,20,177,22,165,28,152,23],navy)
	poly([142,11,153,4,171,2,183,6,192,15,192,18,171,21,155,19],kit)
	poly([146,10,160,5,179,5,167,7],lit)
	poly([153,12,176,8,163,13],navy)
	poly([162,16,185,12,175,16],navy)
	poly([166,23,190,21,184,30,177,31],navy)
	poly([176,24,187,23,181,27],CYAN)
	dot(164,25,3,skin)

# Local coordinates on the bicycle. Axles, crank and handlebars stay on the
# bike while the knees, elbows and hips articulate relative to them.
var base_pt: Vector2
var along: Vector2
var rise: Vector2
var across: Vector2
var unit: float
var close_up: bool

func pt(x:float,h:float,z:=0.0)->Vector2:
	return base_pt+along*x+rise*h+across*z

func rod(a:Vector2,b:Vector2,c:Color,w:float):
	var width:=maxf(0.65,unit*w)
	draw_line(a,b,c,width,true)
	if width>3.8:
		draw_circle(a,width*0.48,c,true,-1,true)
		draw_circle(b,width*0.48,c,true,-1,true)

const WHEEL_RADIUS := 13.0

# In the bike's local plane +X is forward and +Y is up. The pedal at
# the front must descend as the positive distance phase increases.
static func forward_rotation(phase:float) -> Vector2:
	return Vector2(cos(phase),-sin(phase))

func rim(x:float,turn:float):
	var center:=pt(x,WHEEL_RADIUS)
	var pts:=PackedVector2Array()
	var n:=32 if close_up else 10
	for i in n+1:
		var v:=Vector2.from_angle(TAU*i/n)
		pts.append(center+WHEEL_RADIUS*(along*v.x+rise*v.y))
	draw_polyline(pts,Color("000906"),maxf(1.0,unit*2.6),true)
	if close_up:
		# Three asymmetric spokes reduce apparent reversal during fast playback.
		for i in 3:
			var spoke:=forward_rotation(turn+TAU*i/3)
			var edge:=(along*spoke.x+rise*spoke.y)*11.3
			draw_line(center,center+edge,WHITE if i==0 else Color("67e1ffe2"),1.15,true)
		draw_polyline(pts,Color("94bea0"),0.68,true)
		draw_polyline(pts.slice(7,15),WHITE,0.9,true)
		draw_circle(center,2,INK)
		draw_circle(center,0.9,WHITE)

func leg(hip:Vector2,angle:float,side:float,skin:Color):
	var pedal:=Vector2(0,12)+forward_rotation(angle)*6.3
	var ankle:=pedal+Vector2(-2.4,3)
	var diff:=ankle-hip
	# Solve the two rigid links in the sagittal plane before projecting.
	var knee:Vector2=(hip+ankle)*0.5+Vector2(-diff.y,diff.x).normalized()*sqrt(maxf(0,16.1*16.1-diff.length_squared()*0.25))
	var a:=pt(hip.x,hip.y,side*2.3)
	var b:=pt(knee.x,knee.y,side*4.5)
	var c:=pt(ankle.x,ankle.y,side*3.0)
	var d:=pt(pedal.x,pedal.y,side*3.0)
	rod(pt(0,12),d,INK,1.6)
	rod(a,b,skin,5.2)
	rod(a,a.lerp(b,0.57),Color("081912"),7.9)
	rod(b,c,skin,4.0)
	rod(c,c.lerp(b,0.28),WHITE,3.7)
	rod(c,d+along*2.6,INK,3)

func racer(pos:Vector2,dir:Vector2,sz:float,no:int,angle:float,sprint:bool,detail:bool,wheel_turn:=0.0):
	unit=sz
	close_up=detail
	base_pt=pos
	along=dir*unit
	rise=Vector2.UP*(0.96 if detail else 0.51)*unit
	across=Vector2(-dir.y,dir.x)*(0.27 if detail else 0.92)*unit
	var kit:Color=COLORS[no-1] if no>0 else CYAN
	var dark:=kit.darkened(0.38)
	var edge:=kit.lightened(0.34)
	var skin:=Color("ec9968")
	var bob:=absf(sin(angle))*(1.7 if sprint else 0.5)
	var hip:=Vector2(-6.5,34.4+bob) if not sprint else Vector2(-3.5,37.4+bob)
	var shoulder:=pt(10 if not sprint else 13,43+bob*0.5)
	var saddle:=pt(-7,34)
	var seat:=pt(hip.x,hip.y)
	var bar:=pt(20,26)
	var crank:=pt(0,12)
	var paint:=Color("c3ead0") if no else CYAN
	rod(pt(-28,0)+Vector2(1,1),pt(29,0)+Vector2(1,1),Color("a0000804"),4.6)
	leg(hip,angle+PI,-1,Color("a55039"))
	rim(-21,wheel_turn)
	rim(21,wheel_turn)
	var top:=pt(-6,28)
	var fork:=pt(14,28)
	for segment in [[pt(-21,13),crank],[pt(-21,13),top],[saddle,crank],[top,fork],[fork,crank],[pt(14,30),pt(21,13)]]:
		rod(segment[0],segment[1],INK,2.8)
		if detail: rod(segment[0],segment[1],paint,1.25)
	rod(pt(-12,34),pt(-3,34),INK,2.7)
	rod(pt(14,29),pt(21,30),INK,2)
	rod(pt(21,30,-5),pt(21,30,5),INK,2)
	for side in [-1,1]:
		rod(pt(21,30,side*5),pt(22,26,side*5),INK,2)
		rod(pt(22,26,side*5),pt(18,25,side*5),INK,2)
	if detail:
		draw_circle(crank,4*unit,INK)
		draw_circle(crank,2.4*unit,Color("8c98aa"))
	leg(hip,angle,1,skin)
	rod(seat-along*1.2,seat+along*2.0,INK,10.0)
	var waist:=seat+rise*2.7
	rod(waist,shoulder,INK,12.7)
	rod(waist,shoulder,kit,10.8)
	rod(waist+rise*4,shoulder+rise*4,edge,1.6)
	for side in [-1,1]:
		var arm:Vector2=shoulder+across*side*4
		var elbow:=pt(14,28+bob*0.5,side*6)
		var grip:Vector2=bar+across*side*5
		rod(arm,elbow,skin if side==1 else Color("b46943"),3.4)
		rod(elbow,grip,skin,2.9)
		rod(arm,arm.lerp(elbow,0.44),dark,5.3)
		rod(arm,arm.lerp(elbow,0.33),kit,5.0)
		rod(grip,grip+along*1.2,INK,3.2)
	var head:=shoulder+along*6.9+rise*4.4
	rod(shoulder+along*2,head-rise*0.7,Color("aa573c"),5.5)
	rod(head-rise*1.4,head+along*3.2-rise*5.0,skin,6.4)
	rod(head+along*1.3-rise*2.4,head+along*6.8-rise*3.2,INK,2.7)
	rod(head-along*2.5+rise,head+along*2.5+rise*2.1,INK,9.4)
	rod(head-along*2.5+rise*1.3,head+along*2.5+rise*2.3,kit,7.6)
	rod(head-along*2+rise*3.2,head+along*1.6+rise*4.1,edge,1.7)
	if detail:
		rod(head-along*2+rise*1.4,head+along*1.6+rise*2.3,dark,1.35)
		rod(head+along*2-rise*2.3,head+along*5.4-rise*2.75,CYAN,1.05)
		rod(head+along*0.5-rise*2.6,head+along*2.1-rise*6.0,Color("70433c"),1.0)
		var bib:=waist.lerp(shoulder,0.45)+rise*1.2
		box(bib.x-6,bib.y-6,12,12,WHITE,2,INK)
		txt(str(no) if no else "P",bib.x,bib.y,10,INK,true,0)


