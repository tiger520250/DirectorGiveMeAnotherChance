@tool
extends RefCounted
## GLES on Android: repeated circles share two small alpha masks. Polygon faces
## use batched triangles instead of allocating one GL buffer per moving feature.
const DOT = preload("res://actors/spot.png")
const SHADOW = preload("res://actors/shadow.png")

# 门缝、翻盖、进度条都可能缩到不足一像素。此时原生抗锯齿内缩会产生负尺寸。
# 空区域不画；细条用覆盖率淡出，保持中心位置，避免闪出一条实线。
static func animated_rect(c: CanvasItem, rect: Rect2, color: Color) -> void:
	if not rect.has_area(): return
	var size := rect.size.max(Vector2.ONE)
	if size != rect.size:
		color.a *= rect.get_area() / (size.x * size.y)
		rect = Rect2(rect.get_center() - size * 0.5, size)
	c.draw_rect(rect, color, true, -1, true)

static func disc(c: CanvasItem, at: Vector2, r: float, color: Color) -> void:
	if not OS.has_feature("android"):
		c.draw_circle(at, r, color, true, -1, true)
		return
	var extent := Vector2.ONE * r
	c.draw_texture_rect(DOT if r <= 16 else SHADOW, Rect2(at - extent, extent * 2), false, color)

static func fill(c: CanvasItem, points: PackedVector2Array, color: Color, uv := PackedVector2Array(), tex: Texture2D = null) -> void:
	if not OS.has_feature("android"):
		c.draw_colored_polygon(points, color, uv, tex)
		return
	var indices := Geometry2D.triangulate_polygon(points)
	var colors := PackedColorArray([color, color, color])
	var tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var coords := PackedVector2Array()
	if uv.size() == points.size(): coords.resize(3)
	for k in range(0, indices.size(), 3):
		for j in 3:
			var idx := indices[k + j]
			tri[j] = points[idx]
			if not coords.is_empty(): coords[j] = uv[idx]
		c.draw_primitive(tri, colors, coords, tex)


# On Android avoid uploading a new polyline mesh for every small joint cue.
# Keep native polylines for desktop, where the driver handles them efficiently.
static func stroke(c: CanvasItem, points: PackedVector2Array, color: Color, width: float, aa := true) -> void:
	if not OS.has_feature("android") or width <= 0:
		c.draw_polyline(points, color, width, aa)
		return
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var pad := a.direction_to(b) * minf(width * 0.15, 0.6)
		c.draw_line(a - pad, b + pad, color, width, aa)

static func arc(c: CanvasItem, at: Vector2, radius: float, start: float, end: float, count: int, color: Color, width: float, aa := true) -> void:
	if not OS.has_feature("android"):
		c.draw_arc(at, radius, start, end, count, color, width, aa)
		return
	var span := clampf(end - start, -TAU, TAU)
	if is_zero_approx(span): return
	var steps := clampi(ceili(absf(span) * sqrt(radius * 0.75)), 2, maxi(2, count - 1))
	var v := Vector2.from_angle(start) * radius
	var turn := Transform2D(span / steps, Vector2.ZERO)
	for i in steps:
		var next := turn * v
		var pad := v.direction_to(next) * 0.45
		c.draw_line(at + v - pad, at + next + pad, color, width, aa)
		v = next

static func ring(c: CanvasItem, at: Vector2, radius: float, color: Color, width: float) -> void:
	if OS.has_feature("android"):
		arc(c, at, radius, 0, TAU, 64, color, width)
	else:
		c.draw_circle(at, radius, color, false, width, true)


# Match CanvasItem.draw_circle, including the native desktop path and optional parameters.
static func circle(c: CanvasItem, at: Vector2, r: float, color: Color, filled := true, width := -1.0, aa := false) -> void:
	if not OS.has_feature("android") or (not filled and width <= 0.0):
		c.draw_circle(at, r, color, filled, width, aa)
	elif filled:
		disc(c, at, r, color)
	else:
		ring(c, at, r, color, width)
