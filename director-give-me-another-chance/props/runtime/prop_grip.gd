extends RefCounted
## 一件道具的一组握点。局部控制点编号供木偶解算使用，跨演员时必须同时保留角色。
const Body = preload("res://theatre/body.gd")
var local_parts: Array[int] = []
var guest_part := -1
var joint_slots: Array = []
var shared := false

func reset() -> void:
	local_parts.clear()
	guest_part = -1
	joint_slots.clear()
	shared = false

func snapshot(local_role: String, guest_role: String) -> Array:
	if not joint_slots.is_empty(): return joint_slots.duplicate(true)
	if guest_part >= 0 and guest_role != "":
		return [{"role":guest_role,"hand":guest_part}]
	var points := []
	for part in local_parts:
		if part < 2: points.append({"role":local_role,"hand":part})
	return points

func frame(body: Body) -> Transform2D:
	var first := body.attachment(local_parts[0])
	if local_parts.size() == 1: return first
	var second := body.attachment(local_parts[1])
	var axis := second.origin - first.origin
	return Transform2D(axis.angle(), (first.origin + second.origin) * 0.5)

func bind_local(body: Body, part: int, in_front: bool) -> void:
	local_parts.append(part)
	if part < 2:
		body.carrying[part] = true
		body.pinned[part] = false
		body.contacts.erase(part)
		body.arms[part].middle.z_index = 1 if in_front else 2
	if local_parts.size() > 1: body.shared_grip = true

func release_local(body: Body) -> void:
	for part in local_parts:
		if part < 2:
			body.carrying[part] = false
			body.arms[part].middle.z_index = 0
	if local_parts.size() > 1: body.shared_grip = false
	local_parts.clear()

func bind_guest(actor: Body, hand: int) -> void:
	guest_part = hand
	actor.carrying[hand] = true
	actor.arms[hand].middle.z_index = 1

func release_guest(actor: Body) -> void:
	if guest_part < 0: return
	actor.carrying[guest_part] = false
	actor.arms[guest_part].middle.z_index = 0
	actor.load_weight = 0
	actor.load_moment = Vector2.ZERO
	guest_part = -1
