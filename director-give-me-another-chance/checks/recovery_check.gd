extends SceneTree
## 用舞台坐标生成鼠标与触摸事件，覆盖倒地后躯干、鞋子重叠的位置。

const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		errors += 1


func wait(ticks: int) -> void:
	for n in ticks: await physics_frame


func shot(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + key)


func button(at: Vector2, down: bool, touch: bool) -> void:
	var pos := body.get_global_transform_with_canvas() * at
	if touch:
		var finger := InputEventScreenTouch.new()
		finger.index = 4
		finger.position = pos
		finger.pressed = down
		stage.pointer._input(finger)
	else:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = pos
		mouse.pressed = down
		stage.pointer._input(mouse)


func move(at: Vector2, touch: bool) -> void:
	var pos := body.get_global_transform_with_canvas() * at
	if touch:
		var finger := InputEventScreenDrag.new()
		finger.index = 4
		finger.position = pos
		stage.pointer._input(finger)
	else:
		var mouse := InputEventMouseMotion.new()
		mouse.position = pos
		stage.pointer._input(mouse)


func check_shoe(i: int, touch: bool) -> void:
	var part := Body.FOOT+i
	var foot := body.controls[part]
	var other := body.controls[Body.FOOT+1-i]
	var end := foot + Vector2(0,-116)
	button(foot, true, touch)
	check(stage.pointer.selected == part and stage.pointer.choices.is_empty(), "shoe lost to overlapping torso")
	for n in 20:
		move(foot.lerp(end, (n+1)/20.0), touch)
		await physics_frame
	await wait(22)
	print("Touch %s, shoe %d, lift %.1f" % [touch,i,foot.y-body.controls[part].y])
	check(body.on_floor() and foot.y-body.controls[part].y > 98, "cannot hold up shoe")
	check(other.distance_to(body.controls[Body.FOOT+1-i]) < 2, "other foot moved")
	if not touch: await shot("lift%d" % i)
	var raised := body.controls[part]
	button(end, false, touch)
	await wait(60)
	check(raised.distance_to(body.controls[part]) < 1, "released foot dropped")
	check(body.on_floor(), "shoe triggered stand")
	var resting := body.controls[part]
	button(resting, true, touch)
	move(resting + Vector2(0,72), touch)
	await wait(15)
	check(body.controls[part].y - resting.y > 45, "cannot lower a posed foot")
	stage.pointer.cancel()
	await wait(22)
	check(resting.distance_to(body.controls[part]) < 2, "cancel left foot displaced")


func check_held_pose(touch: bool) -> void:
	var shoes := [body.controls[2], body.controls[3]]
	var palm := Body.HAND if touch else Body.HAND + 1
	var start := body.controls[palm]
	button(start, true, touch)
	check(stage.pointer.selected == palm, "hand not selected")
	var end := start + Vector2(0, -96)
	move(end, touch)
	await wait(20)
	button(end, false, touch)
	var raised := body.controls[palm]
	check(raised.y < start.y - 65, "hand not raised")
	var original := body.rig.skin
	body.rig.skin = preload("res://actors/skins/velvet.tres")
	await wait(120)
	check(raised.distance_to(body.controls[palm]) < 1, "released hand moved")
	for i in 2:
		check(body.controls[Body.FOOT+i].distance_to(shoes[i]) < 1, "posing hand or changing skin moved shoe")
	await shot("held-right" if touch else "held-left")
	body.rig.skin = original


func check_handle_ownership() -> void:
	check(body.handles.size() == 11, "missing handles")
	for part in body.handles.size():
		var pose := body.handles[part].pose
		var start := body.controls[part]
		body.begin(part, start)
		check(not pose.accepts_motion(), "drag did not take control %d" % part)
		body.drag(start + Vector2(12, -12))
		body.finish(true)
		check(pose.accepts_motion(), "cancel did not release %d" % part)
		body.begin(part, start)
		body.drag(start + Vector2(12, -12))
		body.finish()
		check(not pose.accepts_motion(), "release lost pose %d" % part)
		for handle in body.handles:
			if handle.pose != pose:
				check(handle.pose.accepts_motion(), "unrelated part claimed")
		body.reset_pose()


func check_impact_edit() -> void:
	# 撞地到完全静止之间也允许改姿势。未编辑的一侧应完成落地。
	body.reset_pose()
	body._collapse(1.0)
	await body.hit_floor
	await physics_frame
	check(body.fall < 1, "missed settling interval")
	for part in [Body.FOOT, Body.HAND+1]:
		var start := body.controls[part]
		body.begin(part, start)
		body.drag(start + Vector2(0, -100))
		body.finish()
	var foot := body.feet[0]
	var hand := body.hands[1]
	await wait(50)
	check(body.feet[0].is_equal_approx(foot) and body.hands[1].is_equal_approx(hand), "settling overwrote player targets")
	check(body.controls[Body.FOOT+1].y > 640, "other foot did not land")
	body.reset_pose()
	for handle in body.handles:
		check(handle.pose.accepts_motion(), "reset kept player control")
	body._collapse(1.0)
	await body.hit_floor
	await physics_frame
	var start := body.controls[Body.FOOT]
	body.begin(Body.FOOT, start)
	body.drag(start + Vector2(0, -100))
	await wait(28)
	body.finish(true)
	await wait(24)
	check(body.controls[Body.FOOT].y > 640, "cancel did not restore finished motion")


func check_early_drag() -> void:
	body.reset_pose()
	body._collapse(1.0)
	await body.hit_floor
	await physics_frame
	await pull(Body.HIP, Vector2(0,-16), false)
	check(not body._motion.active(), "early hip drag froze landing")
	check(not stage.buttons().has("stand"), "stand appeared after early drag")


func check_steps() -> void:
	for x in [345.0, 458.0, 562.0]:
		body.reset_pose()
		for i in 2:
			var foot_x: float = x + (2*i-1)*55
			body.feet[i] = Vector2(foot_x, body.level(foot_x)-Body.SOLE)
		await wait(50)
		body._collapse(1)
		await wait(65)
		check(body.on_floor() and not stage.buttons().has("stand"), "stairs showed stand button")
		for leg in body.legs:
			check(absf(leg.tip.global_rotation) < 0.01, "shoe tilted on stairs")


func pull(part: int, delta: Vector2, touch: bool) -> void:
	var start := body.controls[part]
	button(start, true, touch)
	check(stage.pointer.selected == part, "missed part %d" % part)
	for n in 24:
		move(start + delta * (n+1)/24.0, touch)
		await physics_frame
	button(start + delta, false, touch)
	await wait(15)


func check_manual(touch: bool) -> void:
	var side := 1 if touch else -1
	body.reset_pose()
	body._collapse(side)
	await wait(64)
	for i in 2:
		if body.pinned[i]: await pull(i, Vector2(-side * 90,-175), touch)
	await wait(75)
	# 向左倒时手可能随胸腔下沉重新碰到高一阶的台面。
	for i in 2:
		if body.pinned[i]: await pull(i, Vector2(-side * 80,-145), touch)
	await wait(45)
	check(not body.pinned.has(true), "could not lift supporting palms")
	var chest := body.controls[Body.CHEST]
	button(chest, true, touch)
	button(chest, false, touch)
	await wait(32)
	check(body.on_floor() and chest.distance_to(body.controls[Body.CHEST]) < 2, "chest tap moved actor")
	var anchors := body.feet.duplicate()
	await pull(Body.CHEST, Vector2(-100*side,-220), touch)
	await wait(40)
	print("Manual ",side," hips ", body.rig.position, " chest ",body.chest.rotation," contacts ",body.contacts," feet ",body.feet)
	check(not body.fallen and body.fall == 0 and body.planted(0) and body.planted(1), "did not resume balance")
	for i in 2:
		var leg := body.legs[i]
		check(body.to_local(leg.tip.global_position).distance_to(anchors[i]) < 1, "manual lift moved ankle")
		check(absf(leg.tip.global_rotation) < 0.01 and leg.middle.rotation * (2*i-1) >= -0.01, "leg stuck after lift")
	await shot("manual-right" if touch else "manual-left")
	var old := body.feet[0]
	await pull(Body.FOOT, Vector2(52,0), touch)
	check(body.planted(0) and body.feet[0].x > old.x + 45 and not body.fallen, "cannot step after fall")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	stage.tasks.done[1] = true
	check_handle_ownership()
	for touch in [false,true]:
		body.reset_pose()
		body._collapse(1.0 if touch else -1.0)
		await wait(60)
		check(body.on_floor() and not stage.buttons().has("stand"), "stand control still visible")
		await shot("floor-right" if touch else "floor-left")
		await check_shoe(0, touch)
		await check_shoe(1, touch)
		await check_held_pose(touch)
		for part in [Body.CHEST, Body.KNEE]:
			body.reset_pose()
			body._collapse(1.0 if touch else -1.0)
			await wait(60)
			var locks := body.pinned.duplicate()
			var anchors := body.braces.duplicate()
			await pull(part, Vector2(0,-75), touch)
			for i in 2:
				if locks[i]: check(body.pinned[i] and body.controls[i].distance_to(anchors[i]) < 1, "floor palm slipped")
			check(stage.pointer.selected < 0 and body.held < 0, "stale controls")
		await check_manual(touch)
		check(stage.tasks.done[1], "manual lift cleared progress")
	await check_impact_edit()
	await check_early_drag()
	await check_steps()
	stage.queue_free()
	await wait(6)
	print("Recovery check: %d failures" % errors)
	quit(errors)
