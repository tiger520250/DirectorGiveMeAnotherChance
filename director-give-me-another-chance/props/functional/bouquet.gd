@tool
extends RefCounted

static func paint_prop(c: CanvasItem) -> void:
	var ink := Color("1c1a26")
	var paper := Color("ffdf98")
	var gold := Color("ffbd43")
	var stems := PackedVector2Array([Vector2(-33,-27),Vector2(-16,-47),Vector2(8,-51),Vector2(34,-28),Vector2(2,-20)])
	for p in stems:
		c.draw_line(p, -p*0.25+Vector2(0,57),ink,7,true)
		c.draw_line(p, -p*0.25+Vector2(0,57),Color("4f946b"),4,true)
	for side in [-1,1]:
		var wrap := PackedVector2Array([Vector2(-46*side,-20),Vector2(4*side,70),Vector2(19*side,69),Vector2(40*side,-6)])
		c.draw_colored_polygon(wrap,paper if side==1 else gold)
		c.draw_polyline(wrap,ink,4,true)
		c.draw_line(Vector2(-31*side,35),Vector2(0,38),Color("be3033"),10,true)
	for p in stems:
		c.draw_circle(p,21,ink,true,-1,true)
		for i in 5:
			c.draw_circle(p+Vector2.UP.rotated(i*TAU/5)*9,10,Color("e6432c"),true,-1,true)
		c.draw_arc(p,10,0,PI*1.6,15,Color("9d252a"),4,true)
		c.draw_circle(p,5,gold,true,-1,true)
