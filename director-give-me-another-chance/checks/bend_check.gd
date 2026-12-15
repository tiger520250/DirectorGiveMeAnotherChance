extends SceneTree
## 在实际骨骼上量弯向，避免只检查保存的方向、漏掉触地修正造成的反折。
const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		errors += 1
		push_error(reason)


func wait(n: int) -> void:
	for j in n: await physics_frame


func shot(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, key)


func bend(limb: Body.Limb) -> float:
	var axis: Vector2 = limb.tip.global_position - limb.global_position
	return axis.normalized().cross(limb.middle.global_position - limb.global_position)


func crouch(side: int) -> void:
	body.reset_pose(784)
	body.feet[0].x += 10
	body.feet[1].x -= 10
	body.drop = 30
	await wait(12)
	var start := body.controls[Body.HIP]
	var anchors := body.feet.duplicate()
	var previous := body.controls.duplicate()
	var jump := 0.0
	var slip := 0.0
	var least := INF
	var depth := 0.0
	stage.pointer.press(-1, start)
	check(stage.pointer.selected == Body.HIP, "missed hip")
	for j in 90:
		var t := minf(1.0, minf(j / 36.0, (89-j) / 36.0))
		stage.pointer.move(-1, start + Vector2(side * 74, 112) * t)
		await physics_frame
		for i in 2:
			var knee := body.controls[Body.KNEE+i]
			jump = maxf(jump, knee.distance_to(previous[Body.KNEE+i]))
			previous[Body.KNEE+i] = knee
			least = minf(least, bend(body.legs[i]) * (1-2*i))
			slip = maxf(slip, body.to_local(body.legs[i].tip.global_position).distance_to(anchors[i]))
			depth = maxf(depth, knee.y + Body.KNEE_RADIUS - body.surface_y(knee.x))
		if j == 0 and side == 1: await shot("bend-start")
		if j == 44:
			print("hip ",body.rig.position," knees ",body.controls.slice(4,6))
			check(body.rig.position.y > start.y + 80, "crouch blocked")
			if side == 1: await shot("bend-low")
	stage.pointer.release(-1, start)
	await wait(10)
	print("side ",side," knee jump ",jump," min bend ",least," slip ",slip," penetration ",depth)
	check(least >= -0.05 and jump < 16, "knee reversed or popped")
	check(slip < 0.2 and depth < 0.1, "foot moved or knee below floor")
	check(body.rig.position.distance_to(start) < 1, "could not return to standing")


func regrab_hip(side: int) -> void:
	body.reset_pose()
	var start := body.controls[Body.HIP]
	stage.pointer.press(-1, start)
	stage.pointer.release(-1, start + Vector2(side * 74, 142))
	await wait(16)
	var low := body.controls[Body.HIP]
	stage.pointer.press(-1, low)
	stage.pointer.release(-1, low - Vector2(side * 12, 0))
	await wait(10)
	check((low.x - body.rig.position.x) * side > 9, "hip stuck after regrabbing")


func extend_arm(i: int) -> void:
	body.reset_pose()
	var sign_before: float = body.elbow_sign[i]
	var reach := Body.Rig.UPPER_ARM + Body.Rig.FOREARM + Body.PALM
	body.hands[i] = Vector2.DOWN.rotated(-sign_before * 0.5) * reach
	await wait(10)
	body.hands[i] = Vector2.DOWN * (reach - 18)
	await wait(10)
	check(bend(body.arms[i]) * sign_before > 1, "elbow reversed on retraction")


func braced_arm(i: int) -> void:
	body.reset_pose()
	var side := i*2 - 1
	# 俯身撑地，掌心在肩内侧。再向下压，直到肘尖触地。
	body._free_pose = true
	body._pose_hips = Vector2(752, 570)
	body._pose_angle = side * 1.3
	var shoulder := body._pose_hips + body.arms[i].position.rotated(body._pose_angle)
	var palm := Vector2(shoulder.x - 80 * side, 688 - Body.HAND_RADIUS)
	body.braces[i] = palm
	body.pinned[i] = true
	body._apply_core()
	var start := body.controls[Body.ELBOW+i]
	body.begin(Body.ELBOW+i, start)
	var slip := 0.0
	var least := INF
	for j in 30:
		body.drag(start + Vector2(0, j*2))
		await physics_frame
		slip = maxf(slip, palm.distance_to(body.controls[i]))
		least = minf(least, -side * bend(body.arms[i]))
	body.finish()
	check(least > 0 and slip < 0.2 and body.pinned[i], "braced elbow reversed or palm moved")
	check(body.contacts.has(Body.ELBOW+i), "elbow did not reach floor")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	await wait(4)
	for i in 2:
		await crouch(i*2-1)
		await regrab_hip(i*2-1)
		await extend_arm(i)
		await braced_arm(i)
	stage.queue_free()
	await wait(2)
	print("Bend check: %d failures" % errors)
	quit(errors)
