extends RefCounted
## 让倾斜票面使用原生矩形抗锯齿。保留调用方的旋转和缩放，供字、图标继续使用。
static func ticket(canvas: CanvasItem, r: Rect2, fill: Color, slant: float, pose := Transform2D.IDENTITY) -> void:
	var tilt := Transform2D(Vector2.RIGHT, Vector2(-slant/r.size.y, 1), r.position+Vector2(slant, 0))
	canvas.draw_set_transform_matrix(pose*tilt)
	canvas.draw_rect(Rect2(0, 0, r.size.x-slant, r.size.y), fill, true, -1, true)
	canvas.draw_set_transform_matrix(pose)
