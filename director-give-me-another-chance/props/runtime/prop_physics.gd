extends RefCounted
## 物理只处理支撑、位置和速度。由道具室处理音效、排练进度及失手。
const Body = preload("res://theatre/body.gd")
const Prop = preload("res://props/prop.gd")

const FLOOR_Y := 688.0

static func prepare_landing(item: Prop) -> void:
	# 保留倒放或侧躺姿态；小角度自然回正。房主也用这套规则处理远端松手。
	item.sideways = item.can_turn and absf(wrapf(item.rotation, -PI, PI)) > PI * 0.32
	item.floor_angle = signf(wrapf(item.rotation, -PI, PI))*PI/2 if item.sideways else 0.0

static func bed(item: Prop, bottom: float, items: Array[Prop], private_stage: bool) -> float:
	var y := FLOOR_Y if private_stage else Body.level(item.position.x)
	for base in items:
		if base == item or not base.supports(item.position.x): continue
		if bottom <= base.top() + 4: y = minf(y, base.top())
	return y


static func carry(item: Prop, dt: float, frame: Transform2D, body: Body, items: Array[Prop], private_stage: bool) -> void:
	var before := item.position
	var old_bottom := before.y + item.extent().y
	var aim := frame * Transform2D(item.manual_angle, Vector2.ZERO) * item.anchor
	if item.lifted():
		item.rotation = aim.get_rotation()
	else:
		# 握住箱顶时固定水平方向的抓点；另一只手握住后才解除重力约束。
		aim.origin = Vector2(frame.origin.x + item.drag_offset, before.y)
	var half := item.extent()
	item.position.x = clampf(aim.origin.x, 162 + body.extension_left + half.x, 1438 + body.extension_right - half.x)
	var limit := bed(item, old_bottom, items, private_stage) - half.y
	item.position.y = clampf(aim.origin.y, 100 + half.y, limit) if item.lifted() else limit
	item.velocity = (item.position - before) / dt

static func fall(item: Prop, dt: float, body: Body, items: Array[Prop], private_stage: bool) -> bool:
	var old_bottom := item.position.y + item.extent().y
	item.rotation = rotate_toward(item.rotation, item.floor_angle, dt * 5.5)
	if absf(angle_difference(item.rotation, item.floor_angle)) < 0.001: item.rotation = item.floor_angle
	var half := item.extent()
	item.velocity.y += 1550 * dt
	item.position += item.velocity * dt
	item.position.x = clampf(item.position.x, 162 + body.extension_left + half.x, 1438 + body.extension_right - half.x)
	var base := bed(item, old_bottom, items, private_stage)
	item.resting = item.position.y + half.y >= base - 0.01
	if not item.resting: return false
	if absf(item.velocity.x) < 55: item.velocity.x = 0
	var impact := item.velocity.y > 180
	item.position.y = base - half.y
	item.velocity.y = 0
	item.velocity.x = move_toward(item.velocity.x, 0, dt * 1350)
	return impact
