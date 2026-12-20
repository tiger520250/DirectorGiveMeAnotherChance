@tool
extends RefCounted
## 舞台、托盘、特写共用同一版画。正中棘爪只在特写里操作。
const MOON = preload("res://theatre/art/proscenium/moon.png")
const BOX = preload("res://theatre/art/proscenium/fly_winch.png")
const Stamp = preload("res://actors/ink.gd")
const INK := Color("191524")
const SEA := Color("19434a")
const NIGHT := Color("102436")
const BRASS := Color("dc803a")
const GOLD := Color("ffbf43")
const PAPER := Color("fff0bd")
const RED := Color("df3824")
const AXLE := Vector2(187,0)
const RADIUS := 114.0
const START := -PI/2
const CATCH := Vector2(-8,0)

static func paint_prop(c: CanvasItem) -> void:
	panel(c,0.58,0,0.16)

static func panel(c: CanvasItem, height: float, angle: float, s: float) -> void:
	c.draw_texture_rect(BOX, Rect2(Vector2(-405,-238)*s,Vector2(810,476)*s),false)
	var moon := Vector2(-187,lerpf(72,-72,height))
	c.draw_line(Vector2(moon.x,-154)*s,moon*s,GOLD,4*s,true)
	c.draw_texture_rect(MOON,Rect2((moon-Vector2.ONE*94)*s,Vector2.ONE*188*s),false)
	var grip := AXLE+Vector2.from_angle(angle)*RADIUS
	c.draw_line(AXLE*s,grip*s,INK,42*s,true)
	c.draw_line(AXLE*s,grip*s,BRASS,31*s,true)
	c.draw_line(AXLE*s,grip*s,GOLD,19*s,true)
	Stamp.disc(c,AXLE*s,34*s,INK)
	Stamp.disc(c,AXLE*s,28*s,GOLD)
	Stamp.disc(c,AXLE*s,16*s,INK)
	c.draw_line((AXLE-Vector2(8,-8))*s,(AXLE+Vector2(8,-8))*s,PAPER,4*s,true)
	Stamp.disc(c,grip*s,41*s,INK)
	Stamp.disc(c,grip*s,34*s,RED)
	Stamp.disc(c,(grip-Vector2(7,9))*s,10*s,PAPER)
