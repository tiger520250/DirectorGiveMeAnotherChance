@tool
extends RefCounted
## 月夜剧场的套色画框。
static func paint_prop(c: CanvasItem) -> void:
	var frame := Rect2(-86,-106,172,212)
	for pigment in ["191922","bc5134","ffbc41","1a3141"]:
		c.draw_rect(frame, Color(pigment))
		frame = frame.grow(-5)
	var gold := Color("ffcb62")
	for side in [-1,1]:
		for y in [-1,1]:
			c.draw_circle(Vector2(76*side,96*y),4,gold)
	c.draw_circle(Vector2(-8,-20),44,gold,true,-1,true)
	c.draw_circle(Vector2(9,-31),38,Color("1a3141"),true,-1,true)
	for point in [Vector2(-46,-64),Vector2(38,-52),Vector2(46,12),Vector2(-35,35),Vector2(8,-12)]:
		c.draw_line(point-Vector2(5,0), point+Vector2(5,0),gold,2)
		c.draw_line(point-Vector2(0,8), point+Vector2(0,8),gold,2)
	for i in 5:
		var x := -66.0+i*26
		var y := 43.0+(i%3)*8
		c.draw_rect(Rect2(x,y,26,86-y), Color("9b392b") if i%2 else Color("d35030"))
		c.draw_colored_polygon(PackedVector2Array([Vector2(x,y),Vector2(x+13,y-17),Vector2(x+26,y)]),Color("121b26"))
		c.draw_rect(Rect2(x+10,y+8,6,10),gold)
