extends Node2D
const InkStamp = preload("res://actors/ink.gd")
const PaperEdges = preload("res://theatre/paper_edges.gd")
## 主菜单的舞台灯位与纸票。光尘在演员背后，票面由 StagePaper 调用。
const House = preload("res://theatre/house_motion.gd")
@onready var house = $"../House".motion
const TEAR_TIME := 0.43
var torn := ""
var tear := 0.0
const LABELS := {"start":"开始排练", "bill":"正式演出", "skin":"换套戏服", "lan":"局域网", "depart":"离开舞台", "exit":"退出"}
const INK := Color("111620")
const CREAM := Color("fff0c7")
const SUN := Color("ffbe32")
const VERMILION := Color("e53a25")
@onready var stage = get_parent()
@onready var title: Sprite2D = $"../Title"
@onready var sun: Sprite2D = $"../Sun"
@onready var pool: Sprite2D = $"../Pool"
var age := 0.0
var heat := {}
var flash := 0.0
var click_at := Vector2.ZERO
var costume := 0.0
var tilt := Vector2.ZERO
var tracking := false
var entered := false

func begin() -> void:
	show()
	age = 0.78 if entered else 0.0
	entered = true
	torn = ""
	tear = 0.0
	heat.clear()
	flash = 0.0
	costume = 0.0
	tracking = false
	tilt = Vector2.ZERO
	advance(0.0)

func finish() -> void:
	hide()
	sun.scale = Vector2.ONE
	sun.modulate = Color.WHITE
	pool.scale = Vector2.ONE
	pool.modulate = Color.WHITE
	stage.body.modulate = Color.WHITE

func press(key: String) -> void:
	if not stage.MENU.has(key): return
	if key in ["start","bill"]:
		torn = "" if stage.room.guest else key
		tear = 0.0
	if key=="skin": costume = 0.58
	if stage.room.guest and key=="start": return
	click_at = stage.MENU[key].get_center()
	flash = 0.38

func advance(dt: float) -> void:
	age += dt
	if torn!="" or (stage.room.guest and stage._pending in ["start","bill"]): tear = minf(1,tear+dt/TEAR_TIME)
	flash = maxf(0,flash-dt)
	costume = maxf(0,costume-dt)
	var cursor := get_local_mouse_position()
	var input = stage.pointer
	var touch: bool = input.owner_id>=0
	if touch: cursor = input.point
	house.advance(self,cursor)
	var gaze := ((cursor-Vector2(800,450))/Vector2(800,450)).clamp(-Vector2.ONE,Vector2.ONE)
	tilt = tilt.lerp(gaze,1.0-exp(-5*dt))
	for key in stage.MENU:
		var hovered: bool = stage.MENU[key].has_point(cursor) and input.selected<0 and (touch or not DisplayServer.is_touchscreen_available())
		heat[key] = move_toward(heat.get(key,0.0),float(hovered),dt*7.5)
	var settle := minf(1.0,age/0.83)
	var weight := pow(1.0-settle,3.0)
	title.position = Vector2(609,349-290*weight+sin(age*12)*22*(1-settle)+3*sin(age*1.5))+tilt*6
	title.rotation = -0.16*weight+0.055*sin(10*age)*(1-settle)+0.008*sin(age*1.8)+0.006*tilt.x
	title.scale = Vector2.ONE*(0.75+0.008*sin(age*2.4))
	var x: float = stage.body.rig.position.x
	if stage.room and stage.room.dancing() and stage.room.dance.phase=="bill":
		var marks:Array=stage.room.dance.PREVIEW
		x=(marks[0]+marks[1])*0.5
	sun.position.x = lerpf(sun.position.x,x+tilt.x*10,1-exp(-6*dt))
	pool.position.x = x
	var light := smoothstep(0.09,0.69,age)
	var pulse := 0.012*sin(age*2.3)+0.05*sin(PI*costume/0.58)
	sun.scale = Vector2.ONE*(0.52+0.48*light+pulse)
	sun.modulate.a = 0.28+0.72*light
	pool.scale.x = 0.48+0.52*light+pulse
	stage.body.modulate = Color("282333").lerp(Color.WHITE,light)
	var held: bool = input.selected>=0
	if held and not tracking:
		click_at = stage.body.controls[input.selected]
		flash = 0.38
	tracking = held
	queue_redraw()

func _star(c: Node2D, at: Vector2, size: float, color: Color, angle := 0.0) -> void:
	var points := PackedVector2Array()
	for i in 8:
		points.append(at+Vector2.UP.rotated(angle+i*PI/4)*(size if i%2==0 else 0.26*size))
	InkStamp.fill(c, points,color)

func _draw() -> void:
	var center := sun.position+Vector2(0,72)
	house.scenery(self,stage.time,center)
	draw_texture_rect(pool.texture,Rect2(pool.position-pool.texture.get_size()*pool.scale*0.5,pool.texture.get_size()*pool.scale),false)
	for i in 42:
		var h := fposmod(73*i+age*(12+3*(i%7)),470.0)
		var p := center + Vector2((i*113)%597-298+sin(age+i)*16,226-h)
		var fade := sin(PI*h/470.0)*smoothstep(260,340,p.distance_to(center))
		if fade>0.02: InkStamp.disc(self, p,1.8+i%3,Color(CREAM,fade*0.85))
	if not title.visible: return
	for i in 2:
		var end := title.transform*Vector2(-270 if i==0 else 232,-98 if i==0 else 5)
		var top := Vector2(416 if i==0 else 779,0)
		draw_line(top,end,INK,6,true)
		draw_line(top,end,SUN,2,true)

func ticket(c, key: String, rect: Rect2) -> void:
	var main := key in ["start","bill"]
	var small := key in ["audio","exit"]
	var hot: float = smoothstep(0,1,heat.get(key,0.0))
	var down: bool = stage.pointer.command==key and rect.has_point(stage.pointer.point)
	var delay: float = 0.2+0.075*stage.MENU.keys().find(key)
	var f := clampf((age-delay)/0.39,0,1)
	var dy := (1-f)*(1-f)*(40-90*f)*(-1 if small else 1)
	var move := Vector2(0,dy-6*hot+(8 if down else 0))
	var angle := (0.012 if rect.get_center().x>540 else -0.012)*(1+hot)
	var factor := 0.86+0.14*smoothstep(0,0.78,f)+0.025*hot-(0.035 if down else 0.0)
	var pose := Transform2D(angle,Vector2.ONE*factor,0,rect.get_center()+move)
	var box := Rect2(-rect.size/2,rect.size).grow(-3)
	var fill := VERMILION if key=="bill" else (SUN if main else CREAM)
	fill = fill.lerp(CREAM if main else SUN,0.19*hot if main else hot)
	var ink := CREAM if key=="bill" else INK
	var ripping := key==torn
	if ripping: box.size.x -= 40
	var shadow := box.grow(4)
	shadow.position += Vector2(4,2 if down else 8+3*hot)
	PaperEdges.ticket(c,shadow,INK,6,pose)
	PaperEdges.ticket(c,box.grow(4),CREAM if hot>0.7 else INK,6,pose)
	PaperEdges.ticket(c,box,fill,6,pose)
	var label: String = ("有声" if stage.sound.enabled else "静音") if key=="audio" else LABELS[key]
	if key=="lan" and stage.room.peer: label=stage.room.attendance()
	if main:
		var x := box.end.x if ripping else box.end.x-40
		for y in range(int(box.position.y)+7,int(box.end.y)-7,10):
			c.draw_line(Vector2(x,y),Vector2(x,minf(y+5,box.end.y-7)),Color(ink,0.76),2.5,true)
		for side in [-1,1]: InkStamp.disc(c, Vector2(x,box.end.y*side),7,INK)
		if ripping:
			var jag := PackedVector2Array()
			for j in 17: jag.append(Vector2(x+(-3 if j%2 else 2),-43+j*5.375))
			InkStamp.stroke(c, jag,CREAM,3,true)
			c._text(label,Vector2(-19,-1),36,ink)
			c.draw_set_transform(Vector2.ZERO)
			return
		var tip := Vector2(x+20+hot*3+sin(age*4.2)*1.6,0)
		InkStamp.stroke(c, [tip+Vector2(-6,-10),tip+Vector2(4,0),tip+Vector2(-6,10)],ink,4,true)
		c._text(label,Vector2(-19,-1),36,ink)
		var sweep := fposmod(age-delay,5.1)
		if sweep<0.8:
			var pos := lerpf(-142,142,sweep/0.8)
			var shine := Geometry2D.intersect_polygons(PackedVector2Array([Vector2(pos-38,48),Vector2(pos-16,48),Vector2(pos+25,-48),Vector2(pos+3,-48)]),PackedVector2Array([box.position+Vector2(6,0),Vector2(box.end.x,box.position.y),box.end-Vector2(6,0),Vector2(box.position.x,box.end.y)]))
			for shape in shine: InkStamp.fill(c, shape,Color(CREAM,0.27))
	elif small:
		c._text(label,Vector2(10 if key=="audio" else 0,-1),26,INK)
		if key=="audio":
			for i in 3:
				var h := 3.0+(6+5*sin(age*7+2*i) if stage.sound.enabled else 0.0)
				c.draw_line(Vector2(-38+i*6,-h),Vector2(-38+i*6,h),INK,3,true)
	else:
		c._text(label,Vector2(16,0),28,INK)
		if key=="skin":
			InkStamp.arc(c, Vector2(-64,-11),5,PI,TAU*1.25,12,INK,3,true)
			InkStamp.stroke(c, [Vector2(-64,-7),Vector2(-64,-4),Vector2(-83,9),Vector2(-45,9),Vector2(-64,-4)],INK,3,true)
		elif key=="lan":
			for side in [-1,1]:
				var head := Vector2(-65+side*10,-8)
				InkStamp.disc(c, head,6,INK)
				InkStamp.arc(c, head+Vector2(0,21),10,PI,TAU,16,INK,4,true)
		else:
			InkStamp.stroke(c, [Vector2(-53,-10),Vector2(-66,0),Vector2(-53,10)],INK,4,true)
	c.draw_set_transform(Vector2.ZERO)

func foreground(c) -> void:
	if costume>0:
		var u := 1-costume/0.58
		for j in 14:
			var p: Vector2 = stage.body.rig.position+Vector2(0,-39)+Vector2.RIGHT.rotated(j*TAU/14+u*0.34)*Vector2(128,179)*(0.8+0.7*u)
			_star(c,p,1+13*sin(u*PI),SUN if j%2 else CREAM,u*2)
	if flash>0:
		var t := 1.0-flash/0.38
		for j in 8:
			var v := Vector2.RIGHT.rotated(j*TAU/8+0.3)
			var p := click_at+v*(31+39*t)
			c.draw_line(p,p+v*19*(1-t),Color(SUN,1-t),4,true)
	if torn!="": _stub(c)

func _stub(c) -> void:
	var r: Rect2 = stage.MENU[torn]
	var peel := smoothstep(0,0.53,tear)
	var fall := smoothstep(0.34,1.0,tear)
	var pin := r.get_center()+Vector2(71,41)
	var offset := Vector2(4*peel+54*fall,-6*peel+201*fall*fall)
	c.draw_set_transform(pin+offset,0.43*peel+1.8*fall)
	var paper := PackedVector2Array()
	for j in 17: paper.append(Vector2(-3 if j%2 else 2,-86+j*5.375))
	paper.append_array(PackedVector2Array([Vector2(34,0),Vector2(40,-86),paper[0]]))
	InkStamp.fill(c, paper,SUN if torn=="start" else VERMILION)
	InkStamp.stroke(c, paper,INK,4,true)
	InkStamp.stroke(c, [Vector2(14,-54),Vector2(24,-44),Vector2(14,-34)],INK if torn=="start" else CREAM,4,true)
	c.draw_set_transform(Vector2.ZERO)
	for j in 7:
		var t := clampf((tear-j*0.038)*1.42,0,1)
		var p := pin+Vector2((j%2*2-1)*(16+j*7)*t,-80+j*11-42*sin(t*PI)+51*t*t)
		if t<1: InkStamp.disc(c, p,3.5*(1-t),CREAM)
