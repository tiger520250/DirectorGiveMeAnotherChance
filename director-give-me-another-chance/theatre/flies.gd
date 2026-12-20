extends Node2D
const InkStamp = preload("res://actors/ink.gd")
## 舞台吊杆固定，窗景与门灯跟随演员走场。
const SUN := Color("ffbe32")
const CREAM := Color("fff0c7")
const INK := Color("151b24")
@onready var stage = get_parent()
@onready var title = $"../Title"
@onready var house = $"../House".motion
var lamp_on := true
var custom_sky := false
var last_pull := -10.0
var lamp := Vector2.ZERO

func _star(c, at, size, color, angle):
	stage.marquee._star(c, at, size, color, angle)

func advance() -> void:
	house.advance(self,get_local_mouse_position())
	if not house.hovered.begins_with("house:piece:") or stage.curtain_call or stage.detail.visible or stage.intermission: house.hovered = ""
	lamp = Vector2(1261-stage.scroll+9*sin(1.87*stage.time),298)
	queue_redraw()

func hit(p: Vector2) -> String:
	if stage.show_run.live() and (p.distance_to(lamp)<52 or p.distance_to(lamp+Vector2.DOWN*77)<26): return "lamp"
	if stage.show_run.live() and Rect2(879-stage.scroll,178,325,514).has_point(p): return ""
	if custom_sky: return ""
	var key: String = house.hit(p)
	if key.begins_with("house:piece:"): return key
	return ""

func pull() -> void:
	lamp_on = not lamp_on
	last_pull = stage.time
	stage.sound.cue("latch",1.2 if lamp_on else 0.83)

func _draw() -> void:
	var t: float = stage.time
	if not custom_sky: house.decorations(self,t)
	for i in 32:
		var u := fposmod(i*0.31+t*(0.066+0.009*(i%5)),1.0)
		var p := Vector2(195+(173*i)%1202+12*sin(t+i),614-525*u)
		InkStamp.disc(self, p,1.3+i%3,Color(CREAM,0.6*sin(PI*u)))
	if stage.show_run.live() or (stage.curtain_call and not stage.workshop_run):
		_window(Vector2(1768-stage.scroll,314),t)
		_lantern(t)

func _lantern(t: float) -> void:
	var a := t-last_pull
	var lit: bool = lamp_on or stage.offstage
	var top := Vector2(1261-stage.scroll,0)
	draw_line(top,lamp,INK,8,true)
	draw_line(top,lamp,SUN,3,true)
	draw_set_transform(lamp,Vector2.DOWN.angle_to(lamp-top)+0.22*exp(-4*a)*sin(15*a))
	if lit:
		for j in 5: InkStamp.disc(self, Vector2.ZERO,65+j*17+4*sin(t*4),Color(SUN,0.055))
		for i in 10:
			var v := Vector2.RIGHT.rotated(TAU*i/10)
			draw_line(v*57,v*(70+5*sin(4*t+i)),SUN,3,true)
	draw_rect(Rect2(-10,-77,20,32),INK,true,-1,true)
	InkStamp.fill(self, [Vector2(-39,-30),Vector2(39,-30),Vector2(25,48),Vector2(-25,48)],INK)
	InkStamp.fill(self, [Vector2(-30,-25),Vector2(30,-25),Vector2(18,39),Vector2(-18,39)],CREAM if lit else Color("345660"))
	InkStamp.fill(self, [Vector2(-48,-28),Vector2(0,-66),Vector2(48,-28)],INK)
	InkStamp.fill(self, [Vector2(-32,-33),Vector2(0,-57),Vector2(32,-33)],Color("eb3925"))
	_star(self,Vector2(0,6),19,SUN if lit else INK,0)
	draw_line(Vector2(0,44),Vector2(0,77),INK,4,true)
	InkStamp.ring(self, Vector2(0,77),8,SUN, 3)
	draw_set_transform(Vector2.ZERO)

func _window(p: Vector2, t: float) -> void:
	if p.x>1600: return
	draw_set_transform(p)
	var r := Rect2(-154,-146,308,292)
	draw_rect(r.grow(12),INK,true,-1,true)
	draw_rect(r.grow(6),SUN,false,4,true)
	draw_rect(r,Color("653443") if stage.show_run.proposal() else Color("244c5a"),true,-1,true)
	for i in 44:
		var pos := Vector2(-140+(i*157)%278,-141+fposmod(31*i+t*(27 if stage.show_run.proposal() else 165),261))
		if stage.show_run.proposal(): _star(self,pos,4+2*sin(t*3+i),CREAM,t*0.4)
		else: draw_line(pos,pos+Vector2(-7,18),Color("74adad"),2,true)
	draw_line(Vector2(0,-150),Vector2(0,150),INK,13,true)
	draw_line(Vector2(-154,-12),Vector2(154,-12),INK,11,true)
	for side in [-1,1]:
		var dx := 8*sin(t*1.6+side)
		var edge := Vector2(side*154,-146)
		InkStamp.fill(self, [edge,Vector2(side*48,-146),Vector2(side*130+dx,36),Vector2(side*95+dx,145),Vector2(side*154,145)],Color("bd3029"))
		draw_line(Vector2(side*154,36),Vector2(side*122+dx,36),SUN,9,true)
	draw_rect(Rect2(-178,144,356,15),INK,true,-1,true)
	draw_rect(Rect2(-178,144,356,4),SUN,true,-1,true)
	draw_set_transform(Vector2.ZERO)
