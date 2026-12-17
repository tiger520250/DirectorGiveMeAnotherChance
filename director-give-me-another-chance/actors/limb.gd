@tool
extends "res://actors/body_part.gd"
## 肩和髋共用的两段骨骼。目标向量在根关节父级坐标系内，从根关节量起。
const Part = preload("res://actors/body_part.gd")
var middle: Part
var tip: Part
var _upper: float
var _lower: float
var _extra: float
var end_angle := 0.0
var axis_offset := 0.0
var reach: float:
	get: return _lower


func bind_chain(joint: Part, end: Part, upper: float, lower: float, extra := 0.0) -> void:
	middle = joint
	tip = end
	middle.pose = pose
	tip.pose = pose
	middle.position = Vector2.DOWN * upper
	tip.position = Vector2.DOWN * lower
	_upper = upper
	_extra = extra
	set_end_angle(0.0)


# 腕到掌心可绕腕单独旋转。两段 IK 使用肘到掌心的合向量，贴图仍按真实前臂绘制。
func set_end_angle(angle: float) -> void:
	end_angle = angle
	var v := tip.position + Vector2.DOWN.rotated(angle) * _extra
	_lower = v.length()
	axis_offset = Vector2.DOWN.angle_to(v)


func constrain(offset: Vector2, minimum := 0.0, margin := 0.0) -> Vector2:
	var radius := clampf(offset.length(), maxf(minimum, absf(_upper - _lower)), _upper + _lower - margin)
	return (Vector2.DOWN if offset.is_zero_approx() else offset.normalized()) * radius


func solve(target: Vector2, pole: float, dt: float, angular_speed: float, anchored := false, allow_roll := false) -> void:
	var a := _upper
	var b := _lower
	var d := clampf(target.length(), absf(a - b) + 0.01, a + b)
	var alpha := acos(clampf((d*d + a*a - b*b) / (2*d*a), -1, 1))
	var beta := acos(clampf((d*d - a*a - b*b) / (2*a*b), -1, 1))
	var axis := Vector2.DOWN.angle_to(target) if target.length_squared() > 1 else rotation - pole * alpha
	# 已经承重的末端必须跟上骨盆，否则关节限速会让支撑脚短暂离地。
	var speed := angular_speed * dt if dt > 0 and not anchored else TAU
	rotation = rotate_toward(rotation, axis + pole * alpha, speed)
	# 伸直时仍保留弯向。屈伸角在 [-PI, PI] 中变化，不能绕过折叠极限换边。
	if allow_roll:
		middle.rotation = rotate_toward(middle.rotation, -pole * beta, speed * 1.5)
	else:
		middle.rotation = move_toward(middle.rotation, -pole * beta, speed * 1.5)
