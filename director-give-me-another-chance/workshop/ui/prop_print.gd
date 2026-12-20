@tool
extends RefCounted
const Registry = preload("res://props/core/prop_registry.gd")

static func paint(c: CanvasItem, kind: String, at: Vector2, unit: float) -> void:
	var data := Registry.lookup(kind)
	if not data: return
	c.draw_set_transform(at,0,Vector2.ONE*unit)
	data.paint(c)
	c.draw_set_transform(Vector2.ZERO)

static func icon(c: CanvasItem, kind: String, at: Vector2, extent: float) -> void:
	var data := Registry.lookup(kind)
	if not data: return
	var bounds := Rect2(-data.size/2,data.size)
	if data.extra_bounds.has_area(): bounds = bounds.merge(data.extra_bounds)
	var unit := extent / maxf(bounds.size.x,bounds.size.y)
	paint(c,kind,at - bounds.get_center()*unit,unit)
