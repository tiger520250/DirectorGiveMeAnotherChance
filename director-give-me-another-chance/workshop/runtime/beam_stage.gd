extends Node2D
## 同一幕的梁共用一层。切幕原地重置，碰撞始终使用世界坐标。
const Beams=preload("res://workshop/core/beams.gd")
var rows:Array=[]
var boxes:Array[Rect2]=[]
var last_x:={}
var clock:=0.0

func reset(stage,opening:Dictionary) -> void:
	if not is_inside_tree():
		name="WorkshopBeams"
		stage.add_child(self)
		stage.move_child(self,stage.props.get_index())
	rows=opening.get("beams",[])
	boxes.clear()
	last_x.clear()
	for row in rows: boxes.append(Beams.bounds(row))
	visible=not rows.is_empty()
	position.x=-stage.scroll
	clock=0
	queue_redraw()

func _process(dt:float) -> void:
	if not visible: return
	position.x=-get_parent().scroll
	clock+=dt
	queue_redraw()

func _draw() -> void:
	for b in rows: Beams.Art.paint(self,b.x,b.width,b.bottom,clock)

# 一个身体使用离胯最近的阻挡面。开场检查保证换面时四肢有足够空间。
func apply(role:String,body,door_x:float) -> bool:
	if boxes.is_empty(): return false
	var hip:float=body.controls[body.HIP].x
	var before:float=last_x.get(role,hip)
	last_x[role]=hip
	var distance:=absf(hip-door_x)
	var active:=Rect2()
	for box in boxes:
		var gap:=absf(hip-clampf(hip,box.position.x,box.end.x))
		if gap<distance:
			active=box
			distance=gap
	if not active.has_area(): return false
	body.wall.set_beam(active.position.x,active.end.x,active.end.y)
	var travel:=hip-before
	if absf(travel)<0.001: return true
	var rollback:=0.0
	for i in [body.HIP,body.CHEST,body.HEAD]:
		var p:Vector2=body.controls[i]
		var radius:float=body.wall.RADII[i]
		if p.y>=active.end.y+radius-0.05 or not body.wall.span(p.x,radius): continue
		var overlap:=p.x-active.position.x+radius if travel>0 else active.end.x+radius-p.x
		if overlap<=absf(travel)+0.5: rollback=maxf(rollback,minf(absf(travel),overlap))
	if rollback>0.01:
		body.translate_pose(-signf(travel)*rollback)
		last_x[role]=body.controls[body.HIP].x
	return true
