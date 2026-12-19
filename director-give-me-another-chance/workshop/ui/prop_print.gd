@tool
extends RefCounted
## 道具架、拖放预览和舞台共用演出原画；不生成带交互的道具节点。
const Opening=preload("res://workshop/core/opening.gd")
const IMAGES={"Cup":preload("res://theatre/art/cup.png"),"Crate":preload("res://theatre/art/crate.png"),"Chair":preload("res://theatre/art/chair.png")}

static func paint(c:CanvasItem,kind:String,at:Vector2,unit:float) -> void:
	var dim:Vector2=Opening.SIZES[kind]
	var rect:=Rect2(-dim*0.5,dim)
	c.draw_set_transform(at,0,Vector2.ONE*unit)
	match kind:
		"Desk": preload("res://props/desk.gd").paint(c)
		"Letter": preload("res://props/letter.gd").envelope(c,rect)
		"Ring": preload("res://props/ring.gd").jewel(c,Vector2.ZERO,1.0)
		_: c.draw_texture_rect(IMAGES[kind],rect,false)
	c.draw_set_transform(Vector2.ZERO)

static func icon(c:CanvasItem,kind:String,at:Vector2,extent:float) -> void:
	var dim:Vector2=Opening.SIZES[kind]
	var unit:=extent/maxf(dim.x,dim.y)
	if kind=="Desk":
		unit=extent/365.0
		at.y+=86*unit
	paint(c,kind,at,unit)
