@tool
class_name BodyPart
extends Node2D
## 每个部件独立换装。同一条肢体的关节共享一次拖动和同一个姿势来源。

class Pose:
	enum Source { MOTION, DRAG, PLAYER }
	var source := Source.MOTION
	var origin := Vector2.ZERO
	var start := Vector2.ZERO
	var _before := Source.MOTION
	var _slip := Vector2.ZERO

	func begin(handle: Vector2, pointer: Vector2) -> void:
		_before = source
		source = Source.DRAG
		origin = handle
		start = pointer
		_slip = Vector2.ZERO

	# 超出可达范围的位移不累计，回拉的第一帧就能让关节收回。
	func displacement(pointer: Vector2) -> Vector2:
		return pointer - start - _slip

	func absorb_limit(excess: Vector2) -> void:
		_slip += excess

	func finish(cancelled: bool) -> void:
		source = _before if cancelled else Source.PLAYER

	func release() -> void:
		source = Source.MOTION

	func accepts_motion() -> bool:
		return source == Source.MOTION


var pose := Pose.new()


func dress(skin: ActorSkin, slot: StringName, rect: Rect2, mirror := false) -> void:
	var art: Sprite2D = $Art
	art.texture = skin.get(slot) if skin else null
	if art.texture == null:
		return
	# 镜像仅作用于图像，避免给骨架或其子级引入负缩放。
	art.flip_h = mirror
	art.position = rect.get_center()
	if mirror:
		art.position.x *= -1.0
	art.scale = rect.size / art.texture.get_size()
