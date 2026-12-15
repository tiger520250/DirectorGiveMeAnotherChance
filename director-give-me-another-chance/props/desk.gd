extends "res://props/prop.gd"
## 固定书桌与绿罩铜灯。一套色版，桌面与承重面重合。
const INK := Color("161a21")
const WOOD := Color("ad4831")
const GOLD := Color("ffbf39")
const LIGHT := Color("fff0bf")


func plank(r: Rect2, pigment: Color, width := 5) -> void:
	draw_rect(r,pigment)
	draw_rect(r,INK,false,width)


func _draw() -> void:
	for side in [-1,1]:
		var x: int = side * 106
		plank(Rect2(x-11,-61,22,151), WOOD)
		draw_line(Vector2(x-4,-42),Vector2(x-4,76),GOLD,4)
		plank(Rect2(x-15,70,30,19),GOLD,4)
	plank(Rect2(-123,-85,246,57),Color("77312a"))
	for x in [-58,58]:
		plank(Rect2(x-54,-74,108,37),WOOD,4)
		draw_rect(Rect2(x-49,-69,98,26),GOLD,false,2)
		draw_circle(Vector2(x,-55),10,INK)
		draw_circle(Vector2(x,-56),6,LIGHT)
	plank(Rect2(-134,-90,268,18),GOLD)
	draw_line(Vector2(-130,-86),Vector2(130,-86),LIGHT,3)
	# Lamp, with a cone of cross-hatched light behind the letter.
	draw_colored_polygon([Vector2(29,-219),Vector2(99,-219),Vector2(99,-94),Vector2(-132,-94)],Color("ffbf3936"))
	for j in 9:
		draw_line(Vector2(39+j*6,-219),Vector2(-124+j*23,-95),Color("ffdf762c"),3)
	for stroke in [14,7]:
		draw_polyline([Vector2(84,-106),Vector2(84,-197),Vector2(60,-227)],INK if stroke==14 else GOLD,stroke,true)
	plank(Rect2(48,-109,72,15),GOLD,4)
	draw_circle(Vector2(62,-219),20,INK)
	draw_circle(Vector2(62,-219),16,LIGHT)
	var shade := PackedVector2Array([Vector2(5,-220),Vector2(28,-264),Vector2(98,-264),Vector2(119,-220),Vector2(5,-220)])
	draw_colored_polygon(shade,Color("247367"))
	for i in 6: draw_line(Vector2(37+i*11,-260),Vector2(19+i*17,-221),Color("193b43"),5)
	draw_polyline(shade,INK,6,true)
	draw_line(Vector2(9,-225),Vector2(115,-225),GOLD,5)
	draw_line(Vector2(107,-218),Vector2(107,-164),INK,4)
	draw_circle(Vector2(107,-164),6,GOLD)
