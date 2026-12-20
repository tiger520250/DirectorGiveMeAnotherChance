extends "res://props/prop.gd"
const DetailInk = preload("res://actors/ink.gd")
## 固定书桌与绿罩铜灯。一套色版，桌面与承重面重合。
const INK := Color("161a21")
const WOOD := Color("ad4831")
const GOLD := Color("ffbf39")
const LIGHT := Color("fff0bf")


static func plank(c: CanvasItem, r: Rect2, pigment: Color, width := 5) -> void:
	c.draw_rect(r,pigment,true,-1,true)
	c.draw_rect(r,INK,false,width,true)


func _draw() -> void:
	paint(self)

static func paint(c: CanvasItem) -> void:
	for side in [-1,1]:
		var x: int = side * 106
		plank(c,Rect2(x-11,-61,22,151), WOOD)
		c.draw_line(Vector2(x-4,-42),Vector2(x-4,76),GOLD,4,true)
		plank(c,Rect2(x-15,70,30,19),GOLD,4)
	plank(c,Rect2(-123,-85,246,57),Color("77312a"))
	for x in [-58,58]:
		plank(c,Rect2(x-54,-74,108,37),WOOD,4)
		c.draw_rect(Rect2(x-49,-69,98,26),GOLD,false,2,true)
		DetailInk.circle(c, Vector2(x,-55),10,INK,true,-1,true)
		DetailInk.circle(c, Vector2(x,-56),6,LIGHT,true,-1,true)
	plank(c,Rect2(-134,-90,268,18),GOLD)
	c.draw_line(Vector2(-130,-86),Vector2(130,-86),LIGHT,3,true)
	# Lamp, with a cone of cross-hatched light behind the letter.
	DetailInk.fill(c, [Vector2(29,-219),Vector2(99,-219),Vector2(99,-94),Vector2(-132,-94)],Color("ffbf3936"))
	for j in 9:
		c.draw_line(Vector2(39+j*6,-219),Vector2(-124+j*23,-95),Color("ffdf762c"),3,true)
	for stroke in [14,7]:
		DetailInk.stroke(c, [Vector2(84,-106),Vector2(84,-197),Vector2(60,-227)],INK if stroke==14 else GOLD,stroke,true)
	plank(c,Rect2(48,-109,72,15),GOLD,4)
	DetailInk.circle(c, Vector2(62,-219),20,INK,true,-1,true)
	DetailInk.circle(c, Vector2(62,-219),16,LIGHT,true,-1,true)
	var shade := PackedVector2Array([Vector2(5,-220),Vector2(28,-264),Vector2(98,-264),Vector2(119,-220),Vector2(5,-220)])
	DetailInk.fill(c, shade,Color("247367"))
	for i in 6: c.draw_line(Vector2(37+i*11,-260),Vector2(19+i*17,-221),Color("193b43"),5,true)
	DetailInk.stroke(c, shade,INK,6,true)
	c.draw_line(Vector2(9,-225),Vector2(115,-225),GOLD,5,true)
	c.draw_line(Vector2(107,-218),Vector2(107,-164),INK,4,true)
	DetailInk.circle(c, Vector2(107,-164),6,GOLD,true,-1,true)

static func paint_prop(c: CanvasItem) -> void:
	paint(c)
