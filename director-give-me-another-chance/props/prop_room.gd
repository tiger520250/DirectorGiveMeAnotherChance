extends Node2D
const StageBrush = preload("res://actors/ink.gd")
## 所有道具常驻同一舞台。每件道具独立记录抓点，同一部位一次只能绑定一件。
const Prop = preload("res://props/prop.gd")
const Body = preload("res://theatre/body.gd")
const SPAN := Body.Motion.EXTENSION
const SEAM := 752.0 + SPAN / 2
const DESK_MARK := 2305.0
const FLOOR_Y := 688.0
const HOLD_TIME := 0.35
const LABELS := ["拿起水杯", "放回箱顶", "双手搬箱", "踩上绒椅"]
const HINTS := ["拖手去碰杯把，再松开握住。", "把杯底移到箱顶上方，点「放下」。", "两手分别握住箱顶，金圈满了再松手。", "提脚越过椅面，再把鞋底放实。"]
const PRAISE := ["接着把杯子放回箱顶。", "好！杯子回到箱子上了。", "两只手一起使劲，抬起来了！", "站稳了！椅子可没买保险。"]
# 私有道具仍走本地抓取和重力，但不申请排练场共享所有权。
signal picked_up(item: Prop, part: int)
var workshop_grab: Callable
var workshop_lift: RefCounted
var private_stage := false
var flat_course := false
var guest_actors := {}
var offered_items := {}
var room := false
var automatic := false
var done := [false, false, false, false]
var items: Array[Prop] = []
var bindings: Dictionary[int, Prop] = {}
var candidate: Prop
var focus: Prop
var focus_part := -1
var hand := -1
var timer := 0.0
var _still := Vector2.ZERO
var _pointer_at := Vector2.ZERO
var _pending := -1
var _intent: Prop
var _last_points: Array[Vector2] = []
var _cup_released := false
@onready var stage = get_parent()
@onready var body: Body = $"../Performer"


func _ready() -> void:
	for node in get_children():
		if node is Prop: items.append(node)
	body.stumbled.connect(drop_all)
	body.terrain = floor_at
	body.foot_barrier = foot_limit
	process_physics_priority = 1


func set_cast_props(names: PackedStringArray) -> void:
	items.clear()
	for node in get_children():
		if node is Prop:
			node.visible = names.is_empty() or node.name in names
			if node.visible: items.append(node)
	queue_redraw()


func reset(new_session := false) -> void:
	drop_all()
	var extra := get_node_or_null("Ring")
	if extra:
		remove_child(extra)
		extra.queue_free()
	set_cast_props(PackedStringArray())
	_last_points.clear()
	_cup_released = false
	if new_session:
		room = false
		done.fill(false)
	for item in items: item.reset()
	queue_redraw()


func unpack_letter(part: int) -> void:
	var letter: Prop = $Letter
	if letter in items or part in bindings: return
	items.append(letter)
	letter.show()
	letter.position = body.controls[part]
	_attach(letter,part)


func has_items() -> bool:
	for item in items:
		if absf(item.position.x - body.rig.position.x) < 530: return true
	return false


func base_height(x:float) -> float:
	return FLOOR_Y if flat_course else Body.level(x)


func floor_at(x: float, previous_bottom := -INF) -> float:
	if stage.room and stage.room.dancing(): return 688.0
	var y := base_height(x)
	for item in items:
		if item.clearing_actor or not item.supports(x): continue
		var top := item.top()
		if previous_bottom <= top + 1.5: y = minf(y, top)
	return y


func foot_limit(from: Vector2, goal: Vector2, depth: float) -> float:
	if stage.show_run and stage.show_run.state in ["door","invited"]:
		var door=stage.get_node("Door")
		return minf(goal.x,door.KNOCKER.x+door.CENTER_OFFSET-12)
	var dir := signf(goal.x - from.x)
	if dir == 0: return goal.x
	for item in items:
		if item.clearing_actor or not item.supports(item.position.x): continue
		var edge := item.position.x - dir * item.size.x * 0.45
		if (from.x - edge)*dir > 0 or (goal.x - edge)*dir <= 0: continue
		# 斜拖以穿过侧边的时刻为准，不能因最后一帧已抬高就穿过立面。
		var crossing := (edge - from.x) / (goal.x - from.x)
		if lerpf(from.y, goal.y, crossing) + depth > item.top() + 1: goal.x = edge - dir
	return goal.x


func _bearing(item: Prop, except: int, reserving := false) -> bool:
	if item.occupied: return true
	if item.clearing_actor: return false
	for part in body.contacts:
		if reserving and part < Body.FOOT: continue
		var p: Vector2 = body.contacts[part]
		if part != except and part not in item.grips and item.supports(p.x) and absf(item.top() - p.y) < 2: return true
	return false


func _on_top(item: Prop, part: int) -> bool:
	# 身体解算已把支撑点约束在台面上。掌心到箱沿的半径仅在此处生效。
	return palm_on_top(item,body,part)

func palm_on_top(item:Prop,actor:Body,part:int) -> bool:
	var p:=actor.controls[part]
	if not item.supports(p.x): return false
	var depth:=Body.HAND_RADIUS if part < 2 else 0.0
	if part in actor.contacts: return absf(actor.contacts[part].y-item.top())<=1
	# A straight arm idles several pixels above the rim. Only a workshop
	# box grip uses this tolerance; it does not create a support contact.
	var margin:=6.0 if part<2 and workshop_lift and workshop_lift.groups.has(item) else 2.0
	return absf(p.y+depth-item.top())<=margin


func nearby(part: int) -> Prop:
	if part < 0 or part in bindings: return null
	var closest: Prop
	var best := INF
	var p := body.controls[part]
	for item in items:
		if (stage.room and stage.room.coop and item==stage.room.coop.held) or item.fixed or (item.net_taken and part not in [0,1]) or item.occupied or (item.guest_hand>=0 and (not offered_items.has(item) or part>=2 or body.pinned[part] or body.fallen)) or item.lifted() or (item.required_hands > 1 and part >= Body.FOOT): continue
		if _on_top(item, part): return item
		if item.touches(p, 9.0):
			var d := item.distance(p)
			if d < best:
				closest = item
				best = d
	return closest


func clear_offer() -> void:
	_pending = -1
	_intent = null
	hand = -1
	candidate = null
	focus = null
	focus_part = -1
	timer = 0


func offer(part: int) -> void:
	if part in bindings: return
	_pending = part
	_intent = focus if timer >= HOLD_TIME else null
	candidate = null


func _observe_drag(dt: float) -> void:
	var part := body.held
	if stage.pointer.adjusting or not stage.pointer.choices.is_empty(): part = -1
	focus_part = part
	var near := nearby(part)
	if near != focus or (near and (body.controls[part].distance_to(_still) > 8 or stage.pointer.point.distance_to(_pointer_at) > 7)):
		focus = near
		timer = 0
		if near:
			_still = body.controls[part]
			_pointer_at = stage.pointer.point
	if not near or near.net_taken or not automatic or part >= Body.FOOT: return
	timer = minf(timer + dt, HOLD_TIME)


func _resolve_offer() -> void:
	hand = _pending
	_pending = -1
	candidate = nearby(hand)
	if not candidate: return
	# 坐在道具上时不提示用脚或胯拿起自己的支撑物。
	if body.contacts.has(Body.HIP) and _on_top(candidate, Body.HIP):
		clear_offer()
		return
	if not candidate.net_taken and automatic and hand < 2 and (candidate.platform == 0 or _intent == candidate):
		take()


func grip_frame(item: Prop) -> Transform2D:
	var first := body.attachment(item.grips[0])
	if item.grips.size() == 1: return first
	var second := body.attachment(item.grips[1])
	# 双手以两掌连线为轴。拖任一掌时共享位移，不受掌心在箱沿上的偏置影响。
	var axis := second.origin - first.origin
	return Transform2D(axis.angle(), (first.origin + second.origin) * 0.5)


func take() -> void:
	if not candidate or candidate.fixed or candidate != nearby(hand):
		clear_offer()
		return
	var item := candidate
	if _bearing(item, hand, item.required_hands == 2 and item.grips.is_empty()):
		stage.say("先把压在上面的其他支点移开。", 2.3)
		return
	if item.grips.size() == 1 and body.controls[hand].distance_to(body.controls[item.grips[0]]) < 16:
		stage.say("两手分开一点，再抓住箱沿。", 2.5)
		return
	if workshop_lift and workshop_lift.groups.has(item):
		workshop_lift.grab(item,hand)
		return
	if workshop_grab.is_valid() and workshop_grab.call(item,hand): return
	if item.net_taken:
		if stage.room.world: stage.room.world.take_from_player(item,hand)
		return
	if guest_actors.has(item):
		if not offered_items.has(item) or not item.touches(body.controls[hand],9): return
		var cast=stage.workshop_run.ensemble
		if cast.jobs.get(cast.owner(item),{}).get("target",cast.player)!=cast.player: return
		cast.release(item)
	_attach(item,hand)


func restore_grips(item: Prop, parts: Array) -> void:
	# 开场和换幕先对齐道具，再计算握持偏移，不播放拿取反馈。
	var center := Vector2.ZERO
	for part in parts: center += body.attachment(int(part)).origin
	if parts.is_empty(): return
	item.position = center / parts.size()
	for part in parts: _attach(item,int(part),true)


func _attach(item: Prop, part: int, restoring := false) -> void:
	if item.net_taken: return
	if not private_stage and stage.room and stage.room.world: stage.room.world.grab(item,part)
	item.clearing_actor = false
	item.grips.append(part)
	bindings[part] = item
	if part < 2:
		body.carrying[part] = true
		body.pinned[part] = false
		body.contacts.erase(part)
		body.arms[part].middle.z_index = 2
	body.shared_grip = item.grips.size() > 1 or body.shared_grip
	item.anchor = grip_frame(item).affine_inverse() * item.transform
	item.manual_angle = 0
	item.lift_start = item.position.y
	item.drag_offset = item.position.x - grip_frame(item).origin.x
	item.z_index = 2 if item.name==&"Ring" else 1
	if item.name==&"Ring" and part<2: body.arms[part].middle.z_index = 1
	clear_offer()
	if not restoring: stage.sound.cue("tick")
	if not item.lifted():
		return
	item.resting = false
	if restoring: return
	picked_up.emit(item,part)
	if item == $Cup:
		_cup_released = false
		_mark(0)


func drop(item: Prop) -> void:
	if workshop_lift and not workshop_lift.releasing and workshop_lift.groups.has(item):
		workshop_lift.drop(item)
		return
	if stage.room and stage.room.coop and stage.room.coop.held==item:
		stage.room.coop.end()
		return
	if item.grips.is_empty(): return
	if item == $Cup: _cup_released = true
	for part in item.grips:
		bindings.erase(part)
		if part < 2:
			body.carrying[part] = false
			body.arms[part].middle.z_index = 0
	if item.grips.size() > 1: body.shared_grip = false
	# 摔倒时脱手的家具须先离开演员，不能在落地瞬间从下面托起正在摔倒的腿。
	item.clearing_actor = body.fallen and item.platform > 0 and item.lifted()
	item.grips.clear()
	item.released.emit()
	item.velocity = item.velocity.limit_length(440)
	item.z_index = 1 if item.clearing_actor else 0
	item.resting = false
	prepare_landing(item)
	_weigh()
	if not private_stage and stage.room and stage.room.world: stage.room.world.release(item)


func prepare_landing(item: Prop) -> void:
	# 保留倒放或侧躺姿态；小角度自然回正。房主也用这套规则处理远端松手。
	item.sideways = item.can_turn and absf(wrapf(item.rotation, -PI, PI)) > PI * 0.32
	item.floor_angle = signf(wrapf(item.rotation, -PI, PI))*PI/2 if item.sideways else 0.0

func drop_all() -> void:
	clear_offer()
	for item in items: drop(item)


func turn(item: Prop) -> void:
	if item.shared or not item.lifted() or not item.can_turn: return
	item.sideways = not item.sideways
	var base := (grip_frame(item) * item.anchor).get_rotation()
	item.manual_angle = (PI/2 if item.sideways else 0.0) - base


func _bed(item: Prop, bottom: float) -> float:
	var y := FLOOR_Y if private_stage else Body.level(item.position.x)
	for base in items:
		if base == item or not base.supports(item.position.x): continue
		if bottom <= base.top() + 4: y = minf(y, base.top())
	return y


func _carry(item: Prop, dt: float) -> void:
	var before := item.position
	var old_bottom := before.y + item.extent().y
	var frame := grip_frame(item)
	var aim := frame * Transform2D(item.manual_angle, Vector2.ZERO) * item.anchor
	if item.lifted():
		item.rotation = aim.get_rotation()
	else:
		# 握住箱顶时固定水平方向的抓点；另一只手握住后才解除重力约束。
		if _bearing(item, item.grips[0]):
			item.velocity = Vector2.ZERO
			return
		if item.distance(frame.origin) > Body.HAND_RADIUS + 20:
			drop(item)
			stage.say("一只手提不动。先贴着箱沿横拉。", 2.5)
			return
		aim.origin = Vector2(frame.origin.x + item.drag_offset, before.y)
	var half := item.extent()
	item.position.x = clampf(aim.origin.x, 162 + body.extension_left + half.x, 1438 + body.extension_right - half.x)
	var floor_y := _bed(item, old_bottom) - half.y
	item.position.y = clampf(aim.origin.y, 100 + half.y, floor_y) if item.lifted() else floor_y
	item.velocity = (item.position - before) / dt
	if item == $Crate and item.lifted() and item.position.y < item.lift_start - 28: _mark(2)


func _weigh() -> void:
	body.load_weight = 0
	body.load_moment = Vector2.ZERO
	for item in items:
		if workshop_lift and workshop_lift.groups.has(item):
			if item.shared:
				body.load_weight+=item.weight*0.5*item.grips.size()
				body.load_moment+=item.weight*0.5*item.grips.size()*item.position
		elif stage.room and stage.room.coop and item==stage.room.coop.held:
			body.load_weight+=item.weight*0.5
			body.load_moment+=item.weight*0.5*item.position
		elif item.lifted():
			body.load_weight += item.weight
			body.load_moment += item.weight * item.position


func _fall(item: Prop, dt: float) -> void:
	var old_bottom := item.position.y + item.extent().y
	item.rotation = rotate_toward(item.rotation, item.floor_angle, dt * 5.5)
	if absf(angle_difference(item.rotation, item.floor_angle)) < 0.001: item.rotation = item.floor_angle
	var half := item.extent()
	item.velocity.y += 1550 * dt
	item.position += item.velocity * dt
	item.position.x = clampf(item.position.x, 162 + body.extension_left + half.x, 1438 + body.extension_right - half.x)
	var base := _bed(item, old_bottom)
	item.resting = item.position.y + half.y >= base - 0.01
	if not item.resting: return
	if absf(item.velocity.x) < 55: item.velocity.x = 0
	if item.velocity.y > 180: stage.sound.cue("thud" if item.weight > 5 else "tap")
	item.position.y = base - half.y
	item.velocity.y = 0
	item.velocity.x = move_toward(item.velocity.x, 0, dt * 1350)
	if item == $Cup and _cup_released and not item.sideways and absf(item.velocity.x) < 1 and $Crate.supports(item.position.x) and is_equal_approx(base, $Crate.top()):
		_mark(1)


func _platform_layer(item: Prop) -> void:
	if item.platform == 0: return
	if item.clearing_actor:
		if not item.resting or _overlaps_actor(item):
			item.foreground = true
			item.z_index = 1
			return
		item.clearing_actor = false
	# 这里只决定遮挡，接触独立按各个部件的高度判定。
	var crossing := item.foreground or not item.grips.is_empty() or not item.velocity.is_zero_approx()
	item.foreground = false
	if crossing:
		for part in range(Body.KNEE, Body.HEAD):
			var joint := body.controls[part]
			var radius := Body.KNEE_RADIUS if part < Body.ELBOW else Body.ELBOW_RADIUS
			if item.supports(joint.x) and joint.y + radius > item.top() + 3:
				item.foreground = true
				break
	for i in 2:
		var foot := body.feet[i]
		if item.supports(foot.x) and foot.y + body.shoe_depth(i) > item.top() + 3: item.foreground = true
	item.z_index = 1 if item.foreground or not item.grips.is_empty() else 0


func _push(part: int) -> void:
	if part < 0 or part > 3 or part in bindings or _last_points.is_empty(): return
	var p := body.controls[part]
	var delta := p - _last_points[part]
	if absf(delta.x) < 0.3 or absf(delta.y) > absf(delta.x)*0.55: return
	if part >= Body.FOOT and p.y < FLOOR_Y - 44: return
	for item in items:
		if item.fixed or item.net_taken or item.guest_hand>=0 or not item.grips.is_empty() or not item.resting or _bearing(item, part): continue
		var face := signf(item.position.x - p.x)
		var edge := item.position.x - face * item.extent().x
		if face * delta.x <= 0 or absf(p.x-edge) > 32 or p.y < item.position.y - item.extent().y + 4: continue
		if item.distance(p) > 32: continue
		# 手掌缓慢靠近是搭放或抓取。只有快速横扫、实际碰到图案时才推开它。
		if part < Body.FOOT and (absf(delta.x) < 7 or not item.touches(p, 9)): continue
		if not private_stage and stage.room and stage.room.world and stage.room.guest:
			stage.room.world.push(item,delta.x*45)
			continue
		item.velocity.x = clampf(delta.x * 45, -250, 250)
		if item.can_turn and absf(delta.x) > 9 and p.y < item.position.y:
			item.sideways = true
			item.floor_angle = PI/2


func _mark(index: int) -> void:
	if private_stage or stage.show_run.live() or done[index]: return
	done[index] = true
	stage.sound.cue("bow" if not done.has(false) else "tick")
	stage.say(PRAISE[index], 2.8)


# 道具位于身体前方且实际图案挡住演员时才淡化。只握住道具的手不算遮挡。
func _overlaps_actor(item: Prop) -> bool:
	for part in body.controls.size():
		if part in item.grips: continue
		var p := body.controls[part]
		if item.touches(p, 16 if part < Body.HEAD else 34): return true
		if part < Body.HEAD:
			var root := body.chain_for(part)
			var parent := root if part >= Body.KNEE else root.middle
			if item.touches(p.lerp(body.to_local(parent.global_position), 0.5), 13): return true
	return false


func available(item: Prop) -> bool:
	if item.fixed or item.net_taken or item.occupied or item.guest_hand>=0 or not item.grips.is_empty(): return false
	if item==focus or item==candidate or not item.resting or not item.velocity.is_zero_approx(): return false
	return not item.sideways and not _bearing(item,-1)


func guest_take(item: Prop, actor: Body, side: int, handoff := false) -> bool:
	if actor.fallen or actor.carrying[side] or not item.touches(actor.controls[side],12): return false
	if handoff:
		if item.shared or (stage.room.coop and stage.room.coop.watching): return false
		if item!=$Letter or not item.lifted() or item.grips[0]>=2 or stage.detail.visible: return false
		drop(item)
	elif item!=$Cup or not available(item): return false
	if item==$Cup: _cup_released = false
	item.guest_hand = side
	actor.carrying[side] = true
	actor.arms[side].middle.z_index = 1
	item.highlighted = false
	item.queue_redraw()
	item.anchor = Transform2D(item.rotation,item.position-actor.controls[side])
	item.velocity = Vector2.ZERO
	item.resting = false
	item.z_index = 2
	return true


# 接回的是指定物件；接触时不再搜索附近的其他道具。
func return_letter(actor: Body, part: int) -> bool:
	var item: Prop = $Letter
	if item.guest_hand<0 or actor.fallen or body.fallen or part<0 or part>=2: return false
	if part in bindings or body.pinned[part] or not item.touches(body.controls[part],9): return false
	guest_release(item,actor)
	_attach(item,part)
	return true


func guest_release(item: Prop, actor: Body) -> void:
	var side := item.guest_hand
	if side<0: return
	actor.carrying[side] = false
	actor.arms[side].middle.z_index = 0
	actor.load_weight = 0
	actor.load_moment = Vector2.ZERO
	item.guest_hand = -1
	item.z_index = 0
	item.velocity = Vector2.ZERO
	item.floor_angle = 0
	item.sideways = false
	item.resting = false


func _physics_process(dt: float) -> void:
	if stage.room and stage.room.dancing() and (not private_stage or not stage.room.dance.race.playing()): return
	if stage.curtain_call:
		for prop in items:
			if prop.guest_hand>=0: prop.position = guest_actors.get(prop,stage.partner.body).controls[prop.guest_hand]+prop.anchor.origin
			elif prop.lifted(): _carry(prop,dt)
		queue_redraw()
		return
	if not stage.can_perform(): return
	dt *= stage.stage_rate
	if _pending >= 0: _resolve_offer()
	if candidate and candidate != nearby(hand): clear_offer()
	_observe_drag(dt)
	_push(body.held)
	_last_points.assign(body.controls.slice(0,4))
	for item in items:
		if item.fixed: continue
		if workshop_lift and workshop_lift.groups.has(item) and (not workshop_lift.groups[item].is_empty() or workshop_lift.play.replica):
			workshop_lift.solve(item,dt)
			item.self_modulate.a=0.48 if _overlaps_actor(item) else 1.0
			continue
		if stage.room and stage.room.coop and item==stage.room.coop.held:
			stage.room.coop.solve(item,dt)
			item.self_modulate.a=0.48 if _overlaps_actor(item) else 1.0
			continue
		if item.net_taken or (not private_stage and stage.room and stage.room.admitted and stage.room.guest and item.grips.is_empty()):
			item.self_modulate.a=0.48 if item.z_index>0 and _overlaps_actor(item) else 1.0
			var lit := item==focus or item==candidate
			if item.highlighted!=lit:
				item.highlighted=lit
				item.queue_redraw()
			continue
		if item.guest_hand>=0:
			var actor: Body = guest_actors.get(item,stage.partner.body)
			item.rotation = item.anchor.get_rotation()
			item.position = actor.controls[item.guest_hand]+item.anchor.origin
			item.position.y = minf(item.position.y, base_height(item.position.x)-item.extent().y)
			actor.load_weight = item.weight
			actor.load_moment = item.position*item.weight
			item.self_modulate.a = 0.48 if _overlaps_actor(item) else 1.0
			continue
		if item.grips.is_empty(): _fall(item, dt)
		else: _carry(item, dt)
		if not item.lifted(): _platform_layer(item)
		item.self_modulate.a = move_toward(item.self_modulate.a, 0.38 if item.z_index > 0 and item.name!=&"Ring" and _overlaps_actor(item) else 1.0, dt * 6)
		var highlight := item == focus or item == candidate
		if item.highlighted != highlight:
			item.highlighted = highlight
			item.queue_redraw()
	_weigh()
	for i in 2:
		if not $Chair.clearing_actor and body.planted(i) and $Chair.supports(body.feet[i].x) and absf(body.feet[i].y + body.shoe_depth(i) - $Chair.top()) < 2: _mark(3)
	queue_redraw()


func _draw() -> void:
	for item in items:
		draw_set_transform(Vector2(item.position.x, FLOOR_Y if private_stage else Body.level(item.position.x)), 0, Vector2(item.extent().x, 8))
		StageBrush.disc(self, Vector2.ZERO, 1.0, Color("34182862"))
	draw_set_transform(Vector2.ZERO)



