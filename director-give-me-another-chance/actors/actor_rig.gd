@tool
class_name ActorRig
extends Node2D

## 以骨盆为原点，左右共用同一套尺寸。所有长度均为关节中心距（像素）。
const Part = preload("res://actors/body_part.gd")
const Limb = preload("res://actors/limb.gd")
const FacePose = preload("res://actors/face_pose.gd")
const Paint = preload("res://actors/face_paint.gd")
var expression := FacePose.new()
const PALM := 32.0
const UPPER_ARM := 78.0
const FOREARM := 72.0
const THIGH := 102.0
const SHIN := 96.0
const SIDES := [&"Right", &"Left"]

## 只替换贴图，不重建关节，也不重置姿态。
@export var skin: ActorSkin:
	set(value):
		if skin and skin.changed.is_connected(_refresh_art):
			skin.changed.disconnect(_refresh_art)
		skin = value
		if skin:
			skin.changed.connect(_refresh_art)
		_refresh_art()


@onready var pelvis: Part = $Pelvis
@onready var chest: Part = $Chest
@onready var neck: Part = $Chest/Neck
var arms: Array[Limb] = []
var legs: Array[Limb] = []


func _ready() -> void:
	var head: Sprite2D = $Chest/Neck/Art
	head.draw.connect(_draw_expression.bind(head))
	expression.changed.connect(head.queue_redraw)
	expression.changed.connect(_refresh_back)
	for side in SIDES:
		var arm: Limb = get_node("Chest/%sShoulder" % side)
		var leg: Limb = get_node("%sHip" % side)
		arm.bind_chain(arm.get_node("Elbow"), arm.get_node("Elbow/Wrist"), UPPER_ARM, FOREARM, PALM)
		leg.bind_chain(leg.get_node("Knee"), leg.get_node("Knee/Ankle"), THIGH, SHIN)
		arms.append(arm)
		legs.append(leg)
	_refresh_art()


func _draw() -> void:
	if skin: skin.paint_back(self,expression,Transform2D.IDENTITY)

func _refresh_back() -> void:
	if skin and skin.back_piece: queue_redraw()

func _draw_expression(head: Sprite2D) -> void:
	if not skin or not skin.face or not head.texture: return
	var rect := head.get_rect()
	head.draw_set_transform(rect.position,0,rect.size/Paint.SIZE)
	skin.face.draw_face(head,expression)
	head.draw_set_transform(Vector2.ZERO)


func release_poses() -> void:
	pelvis.pose.release()
	chest.pose.release()
	neck.pose.release()
	for limb in arms + legs:
		limb.pose.release()


func _refresh_art() -> void:
	if not is_node_ready():
		return
	queue_redraw()
	chest.dress(skin, &"torso", Rect2(-62, -150, 124, 178))
	neck.dress(skin, &"head", Rect2(-72, -130, 144, 146))
	$Chest/Neck/Art.queue_redraw()
	for i in SIDES.size():
		var arm := arms[i]
		var leg := legs[i]
		var mirror: bool = SIDES[i] == &"Right"
		arm.dress(skin, &"upper_arm", Rect2(-24, -23, 48, UPPER_ARM + 46), mirror)
		arm.middle.dress(skin, &"forearm", Rect2(-22, -21, 44, FOREARM + 36), mirror)
		arm.tip.dress(skin, &"hand", Rect2(-32, -8, 64, 74), mirror)
		leg.dress(skin, &"thigh", Rect2(-29, -28, 58, THIGH + 56), mirror)
		leg.middle.dress(skin, &"shin", Rect2(-25, -24, 50, SHIN + 36), mirror)
		leg.tip.dress(skin, &"shoe", Rect2(-29, -17, 88, 52), mirror)
