extends Node2D
## 随布景平移，放在演员背后，门环在舞台坐标 (949,462)。
const INK := Color("161a21")
const GOLD := Color("ffbf39")
const RED := Color("db3927")

const KNOCKER := Vector2(949,462)
const CENTER_OFFSET := 973.5-KNOCKER.x
const RADIUS := 55.0
var swing := 0.0
var knock := 0.0
var invited := false

func _process(dt: float) -> void:
	var host = get_parent()
	if host.get("workshop_run"):
		host.workshop_run.entry.position_door(self,host,dt)
		return
	visible = host.show_run!=null and (host.show_run.live() or host.show_run.state=="review")
	if not visible or host.show_run.state == "door":
		swing = 0.0
		knock = 0.0
		invited = false
	if not visible: return
	position.x = -host.scroll
	if not host.intermission:
		if host.show_run.state == "invited" and not invited:
			invited = true
			knock = 1.0
		knock = move_toward(knock,0.0,dt/0.38)
		if host.show_run.entry_step >= 2 and not host.detail.visible:
			swing = move_toward(swing,1.0,dt/0.58)
	queue_redraw()

func _draw() -> void:
	var host = get_parent()
	if not visible: return
	paint(self,swing,knock,host.time)

static func paint(c:CanvasItem, amount:float, bounce:float, clock:float, canvas:=Transform2D.IDENTITY) -> void:
	c.draw_set_transform_matrix(canvas)
	var art = preload("res://props/door_art.gd")
	# 固定门框从侧面看只有一道厚边，门板绕右侧门轴向室内翻出。
	var frame := Rect2(929,162,89,519)
	art.panel(c,frame.grow(10),16,Color("693526"),INK,8)
	art.panel(c,frame.grow(4),16,Color.TRANSPARENT,GOLD,4)
	art.panel(c,frame,16,Color("193b43"),INK,6)
	c.draw_line(Vector2(940,173),Vector2(940,674),Color("a06636"),10,true)
	var turn := smoothstep(0,1,amount)
	var hinge := 1009.0
	var reach := lerpf(-77,270,turn)
	var width := maxf(0.026,absf(reach)/294.0)
	var side := -1.0 if reach>0 else 1.0
	c.draw_set_transform_matrix(canvas*Transform2D(0.0,Vector2(side*width,1),0.0,Vector2(hinge,0)))
	if absf(reach)>8:
		art.leaf(c,Rect2(-294,170,294,508),12+turn*29,13/width)
	c.draw_set_transform_matrix(canvas)
	c.draw_rect(Rect2(hinge-7,181,14,489),INK,true,-1,true)
	for y in [225,422,615]:
		c.draw_rect(Rect2(hinge-11,y-24,22,48),INK,true,-1,true)
		c.draw_rect(Rect2(hinge-7,y-20,14,40),GOLD,true,-1,true)
	if absf(reach)<12: return
	var ring_width := minf(1,absf(reach)/77.0)
	var mount := Vector2(hinge+reach*60.0/77.0,KNOCKER.y+18)
	c.draw_set_transform_matrix(canvas*Transform2D(0.0,Vector2(ring_width*0.82,1),0.0,mount))
	art.knocker(c,Vector2.ZERO,25,bounce*absf(sin(bounce*TAU)),0.5+0.5*sin(clock*3))
	c.draw_set_transform_matrix(canvas)
