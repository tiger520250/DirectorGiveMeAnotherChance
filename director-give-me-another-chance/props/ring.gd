extends "res://props/prop.gd"
const DetailInk = preload("res://actors/ink.gd")

func _init() -> void:
	name = "Ring"
	definition = load("res://props/functional/ring.tres")

static func jewel(c: CanvasItem, center: Vector2, scale_factor: float) -> void:
	var ink := Color("161a21")
	var p := center+Vector2.DOWN*8*scale_factor
	for band in [[27,ink],[23,Color("ffbd31")],[18,ink]]:
		DetailInk.arc(c, p,band[0]*scale_factor,0,TAU,48,band[1],5*scale_factor,true)
	var stone := PackedVector2Array()
	for v in [Vector2(-18,-33),Vector2(-10,-44),Vector2(10,-44),Vector2(18,-33),Vector2(0,-15)]: stone.append(p+v*scale_factor)
	DetailInk.fill(c, stone,Color("ed4229"))
	stone.append(stone[0])
	DetailInk.stroke(c, stone,ink,4*scale_factor,true)
	c.draw_line(p+Vector2(-9,-33)*scale_factor,p+Vector2(6,-33)*scale_factor,Color("fff0bf"),4*scale_factor,true)

func draw_badge(c: Node2D, rect: Rect2) -> void:
	jewel(c,rect.get_center(),rect.size.y/80.0)

func _draw() -> void:
	jewel(self,Vector2.ZERO,1)
	super._draw()

static func paint_prop(c: CanvasItem) -> void:
	jewel(c,Vector2.ZERO,1.0)
