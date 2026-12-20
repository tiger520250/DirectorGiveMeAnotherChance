@tool
extends RefCounted
const INK = Color("181b24")
const PAPER = Color("ffe8b0")
const GOLD = Color("ffbf39")
const PIVOT = Vector2(-56,-10)
const LENGTH = 112.0

static func paint_prop(c: CanvasItem) -> void:
	paint_board(c,-0.32)

static func bar(c: CanvasItem, start: Vector2, angle: float) -> void:
	var axis := Vector2.RIGHT.rotated(angle)
	var across := axis.orthogonal()
	c.draw_line(start-axis*8,start+axis*120,INK,18,true)
	for i in 5:
		var at := start+axis*(7+i*23)
		c.draw_line(at+across*7,at+axis*10-across*7,PAPER,9,true)

static func paint_board(c: CanvasItem, angle: float) -> void:
	c.draw_rect(Rect2(-64,-2,128,56), INK)
	c.draw_rect(Rect2(-60,15,120,35), Color("25444a"))
	bar(c,PIVOT+Vector2.DOWN*17,0)
	bar(c,PIVOT,angle)
	c.draw_circle(PIVOT,5,GOLD,true,-1,true)
	c.draw_line(Vector2(-52,27),Vector2(52,27),PAPER,2)
	c.draw_line(Vector2(-52,42),Vector2(52,42),PAPER,2)
	for x in [-18,18]:
		c.draw_line(Vector2(x,27),Vector2(x,42),PAPER,2)
	for x in [-36,0,36]:
		c.draw_line(Vector2(x+2,30),Vector2(x-2,39),GOLD,3,true)
