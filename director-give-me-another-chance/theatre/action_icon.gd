extends RefCounted

static func bar(canvas:CanvasItem,a: Vector2,b: Vector2,r: float,c: Color) -> void:
	canvas.draw_line(a,b,c,2*r,true)
	canvas.draw_circle(a,r,c,true,-1,true)
	canvas.draw_circle(b,r,c,true,-1,true)

static func draw(canvas:CanvasItem,p: PackedVector2Array,edge: float,c: Color) -> void:
	bar(canvas,p[10],p[9],34+edge,c)
	bar(canvas,p[11],p[12],22+edge,c)
	bar(canvas,p[8],p[9],18+edge,c)
	canvas.draw_circle(p[8],54+edge,c,true,-1,true)
	for j in 2:
		bar(canvas,p[11+j],p[6+j],16+edge,c)
		bar(canvas,p[6+j],p[j],14+edge,c)
		canvas.draw_circle(p[j],27+edge,c,true,-1,true)
		bar(canvas,p[13+j],p[4+j],21+edge,c)
		bar(canvas,p[4+j],p[2+j],16+edge,c)
		bar(canvas,p[2+j],p[2+j]+Vector2((j*2-1)*25,2),17+edge,c)
