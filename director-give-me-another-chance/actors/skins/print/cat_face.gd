@tool
extends "res://actors/face_paint.gd"
## 与其他纸偶共用眼、眉、嘴和下颌的控制点。妆面本身没有动作状态。
func eyelid(pose: Pose, part: int, t: float) -> Vector2:
	var center := eye(part%2)
	return center+Vector2(15*t, (anchor(pose,part).y-center.y)*1.8*(1-t*t))

func draw_face(canvas: CanvasItem, pose: Pose, zoom := 1.0, active := -1) -> void:
	var c := Brush.new(canvas,zoom,active)
	var gold := Color("ffca56")
	for i in 2:
		c.dot(eye(i),16,gold)
		_draw_eye(c,pose,i)
		c.fill(brow_outline(pose,i),c.shade(P.BROW_L+i,cream))
	var nose := Vector2(72,92)
	c.fill([nose+Vector2(-8,-3),nose+Vector2(8,-3),nose+Vector2(0,6)],Color("ed684a"))
	c.stroke([nose+Vector2(0,6),anchor(pose,P.LIP_MID)],ink,2)
	c.dot(anchor(pose,P.JAW)-Vector2(0,9),11,cream)
	_draw_mouth(c,pose)
