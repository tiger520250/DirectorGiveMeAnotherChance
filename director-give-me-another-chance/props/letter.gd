extends "res://props/prop.gd"
const DetailInk = preload("res://actors/ink.gd")
const INK := Color("161a21")
const RED := Color("ed4229")
const GOLD := Color("ffbf39")
const PAPER := Color("fff0bf")
@export var lines: PackedStringArray = ["他还活着。", "他把返程的车票，留给了我。", "请别再去车站等他了。", "他不会回来了。"]
var tear := 0.0
var pull := 0.0
var unfold := 0.0


func reset() -> void:
	super.reset()
	tear = 0
	pull = 0
	unfold = 0


func step() -> int:
	if tear < 1: return 0
	if pull < 1: return 1
	return 2 if unfold < 1 else 3


static func seal(c: CanvasItem, center: Vector2, r: float) -> void:
	var rim := PackedVector2Array()
	for j in 48:
		rim.append(center + Vector2.RIGHT.rotated(j*TAU/48) * r * (1.04 + 0.04*sin(j*1.3)))
	DetailInk.fill(c, rim,Color("992329"))
	rim.append(rim[0])
	DetailInk.stroke(c, rim,INK,maxf(2,r*0.09),true)
	DetailInk.circle(c, center,r*0.89,RED,true,-1,true)
	DetailInk.circle(c, center,r*0.78,GOLD,false,maxf(1,r*0.04),true)
	DetailInk.fill(c, [center+Vector2(-0.7,0)*r,center+Vector2(0,-0.42)*r,center+Vector2(0.7,0)*r,center+Vector2(0,0.42)*r],PAPER)
	DetailInk.circle(c, center,r*0.32,INK,true,-1,true)
	DetailInk.circle(c, center+Vector2(0.11,-0.12)*r,r*0.09,PAPER,true,-1,true)


func draw_badge(c: Node2D, rect: Rect2) -> void:
	envelope(c,rect)

static func envelope(c: CanvasItem, rect: Rect2) -> void:
	var a := rect.position
	var b := rect.end
	var mid := rect.get_center()
	var w := rect.size.x * 0.038
	c.draw_rect(Rect2(a+Vector2(3,4),rect.size),INK,true,-1,true)
	c.draw_rect(rect,PAPER,true,-1,true)
	c.draw_rect(rect,INK,false,w,true)
	DetailInk.stroke(c, [Vector2(a.x,b.y),mid,b], INK,w*0.74,true)
	var flap := PackedVector2Array([a,mid+Vector2.DOWN*w*2,Vector2(b.x,a.y),a])
	DetailInk.fill(c, flap,Color("ffda84"))
	DetailInk.stroke(c, flap,INK,w,true)
	seal(c, mid + Vector2.DOWN*w, rect.size.y*0.255)


func _draw() -> void:
	var rect := Rect2(-size/2,size)
	if pull < 1:
		draw_badge(self,rect)
		if tear > 0:
			draw_dashed_line(rect.position,rect.position+Vector2(size.x*tear,0),RED,5,6)
		if tear == 1:
			var page := Rect2(-44,-40-pull*27,88,15+pull*27)
			draw_rect(page,PAPER,true,-1,true)
			draw_rect(page,INK,false,3,true)
	else:
		draw_rect(rect,PAPER,true,-1,true)
		draw_rect(rect,INK,false,4,true)
		if unfold < 1:
			var edge := lerpf(0,30,unfold)
			draw_rect(Rect2(-51,edge,102,30-edge),Color("ffda84"),true,-1,true)
			draw_line(Vector2(-51,edge),Vector2(51,edge),INK,3,true)
		for j in 4:
			var y := -18+j*11
			if y < 30*unfold: draw_line(Vector2(-40,y),Vector2(21-j*5,y),INK,3,true)
		seal(self,Vector2(34,10),13)
	super._draw()

static func paint_prop(c: CanvasItem) -> void:
	envelope(c, Rect2(-54,-33,108,66))
