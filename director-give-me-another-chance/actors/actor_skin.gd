@tool
class_name ActorSkin
extends Resource

## 每张图只负责外观。所有关节和尺寸由 ActorRig 决定。
const FacePaint = preload("res://actors/face_paint.gd")
@export var face: FacePaint:
	set(value):
		face = value
		emit_changed()
@export var head: Texture2D:
	set(value):
		head = value
		emit_changed()
## 胯后挂件随骨架一起移动，不额外参与碰撞和抓取。
@export var back_piece: Texture2D:
	set(value):
		back_piece = value
		emit_changed()

func paint_back(canvas: CanvasItem, pose, hips: Transform2D) -> void:
	if not back_piece: return
	var angle: float = pose.gaze[0].x*0.24 - pose.jaw*0.32
	canvas.draw_set_transform_matrix(hips * Transform2D(angle,Vector2.ZERO))
	canvas.draw_texture_rect(back_piece,Rect2(-15,-108,180,172),false)
	canvas.draw_set_transform(Vector2.ZERO)

@export var torso: Texture2D:
	set(value):
		torso = value
		emit_changed()
@export var upper_arm: Texture2D:
	set(value):
		upper_arm = value
		emit_changed()
@export var forearm: Texture2D:
	set(value):
		forearm = value
		emit_changed()
@export var hand: Texture2D:
	set(value):
		hand = value
		emit_changed()
@export var thigh: Texture2D:
	set(value):
		thigh = value
		emit_changed()
@export var shin: Texture2D:
	set(value):
		shin = value
		emit_changed()
@export var shoe: Texture2D:
	set(value):
		shoe = value
		emit_changed()
