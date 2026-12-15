extends SceneTree

const STAGE := preload("res://theatre/theatre.tscn")
const Body := preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func test(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		errors += 1


func wait(ticks: int) -> void:
	for n in ticks: await physics_frame


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(OS.get_cmdline_user_args()[0].path_join(name + ".png"))


func move(part: int, motion: Vector2, ticks := 30) -> void:
	var start := body.controls[part]
	body.begin(part, start)
	for j in ticks:
		body.drag(start + motion * (j+1) / ticks)
		await physics_frame
	body.finish()
	await wait(20)


func check_arm_reach(i: int) -> void:
	var side := 2*i-1
	for crouch in [false, true]:
		body.reset_pose()
		if crouch:
			await move(Body.BODY, Vector2(20, 65))
		var pose := body.controls.duplicate()
		var hip := body.rig.position
		var start := body.controls[i]
		stage.pointer.press(-1, start)
		test(stage.pointer.selected == i, "hand pickup")
		var deviation := 0.0
		for n in 60:
			stage.pointer.move(-1, start + Vector2(side * 410 * sin(n*0.08), 260))
			await physics_frame
			for part in range(Body.FOOT, Body.ELBOW):
				deviation = maxf(deviation, pose[part].distance_to(body.controls[part]))
		stage.pointer.release(-1, start + Vector2(side*410, 260))
		await wait(24)
		print("Arm %d crouch %s lower body drift %.3f" % [i, crouch, deviation])
		test(deviation < 0.5 and hip.distance_to(body.rig.position) < 0.5, "arm changed legs")
		test(absf(body.controls[Body.BODY].x - pose[Body.BODY].x) < 0.5, "arm changed lean")
		test(start.distance_to(body.controls[i]) > 20, "hand unresponsive")


func check_knee_walk(i: int) -> void:
	body.reset_pose()
	stage.tasks.reset()
	var direction := 2*i-1
	var hips := body.rig.position
	for leg in [i, 1-i]:
		var part: int = Body.KNEE + leg
		var start := body.controls[part]
		var foot := body.feet[leg]
		var support := body.controls[Body.FOOT+1-leg]
		var before := body.rig.position
		var height := 0.0
		var shift := 0.0
		var drift := 0.0
		stage.pointer.press(-1, start)
		test(stage.pointer.selected == part, "knee pickup")
		var delta := Vector2(84*direction, 0 if leg == i else -6)
		for n in 30:
			stage.pointer.move(-1, start + delta * (n+1)/30)
			await physics_frame
			height = maxf(height, foot.y - body.feet[leg].y)
			drift = maxf(drift, support.distance_to(body.controls[Body.FOOT+1-leg]))
			shift = (body.rig.position.x - before.x) * direction
			if n == 16: await shot("swing%d%d" % [i,leg])
		stage.pointer.release(-1, start + delta)
		await wait(25)
		print("Knee %d dir %d advance %.1f lift %.1f support drift %.1f" % [leg,direction,shift,height,drift])
		test(shift > 20 and height > 9 and drift < 2, "step did not carry body with opposite foot anchored")
		test(body.planted(leg) and absf(body.feet[leg].x - foot.x - delta.x) < 1, "knee step missed foothold")
	test(stage.tasks.done[1] and (body.rig.position.x - hips.x)*direction > 80, "alternating knees did not count as walking")
	await shot("stride%d" % i)
	body.reset_pose()
	var knee := body.controls[Body.KNEE+i]
	body.begin(Body.KNEE+i, knee)
	for n in 30:
		body.drag(knee + Vector2(84*direction,-70)*(n+1)/30)
		await physics_frame
	test((body.rig.position.x-hips.x)*direction > 20, "diagonal knee drag moved body backwards")
	body.drag(knee + Vector2(84*direction,0))
	body.finish()
	await wait(20)
	test(body.planted(i) and body.planted(1-i), "diagonal knee step failed to land")


func check_knee_stairs() -> void:
	body.reset_pose()
	await move(Body.KNEE, Vector2(-170, 0))
	test(body.feet[0].x >= 553 and body.planted(0), "knee crossed riser")
	await move(Body.KNEE+1, Vector2(-128, 0))
	var start := body.controls[Body.KNEE]
	var approach := body.rig.position
	body.begin(Body.KNEE, start)
	body.drag(start + Vector2(0, -73))
	await wait(16)
	body.drag(start + Vector2(-51, -73))
	await wait(16)
	test(approach.x - body.rig.position.x > 12, "body lagged behind knee on stair")
	body.drag(start + Vector2(-51, -32))
	body.finish()
	await wait(24)
	test(body.feet[0].distance_to(Vector2(503,623)) < 2 and body.planted(0), "knee failed stair ascent " + str(body.feet))
	var old := body.feet[0]
	body.begin(Body.KNEE, body.controls[Body.KNEE])
	body.drag(body.controls[Body.KNEE] + Vector2(60, 0))
	body.finish(true)
	test(body.feet[0] == old and body.planted(0), "knee step cancel")
	await move(Body.KNEE, Vector2(80,32))
	test(body.feet[0].distance_to(Vector2(583,655)) < 2 and body.planted(0), "knee failed stair descent")


func _run() -> void:
	stage = STAGE.instantiate()
	root.add_child(stage)
	body = stage.body
	stage._rehearse()
	stage.sound.enabled = false
	stage.assistance = 0
	await wait(6)
	for i in 2:
		var side := i*2-1
		await check_arm_reach(i)
		await check_knee_walk(i)
		body.reset_pose()
		# 先直接摆成屈肘，再让手掌从肩外侧划过原来的 30px 翻转阈值。
		await move(6+i, Vector2(-35*side, 34))
		var shoulder := body.to_local(body.arms[i].global_position)
		await move(i, shoulder + Vector2(110*side,-22) - body.controls[i])
		await shot("before%d"%i)
		var initial := body.controls[i]
		body.begin(i, initial)
		var peak := 0.0
		var sign_before: float = body.elbow_sign[i]
		for j in 110:
			var last := body.controls[6+i]
			body.drag(initial + Vector2(-side*j, -0.6*j))
			await physics_frame
			peak = maxf(peak, last.distance_to(body.controls[6+i]))
			if j == 28: await shot("after%d"%i)
		body.finish()
		test(peak < 8 and sign_before == body.elbow_sign[i], "elbow popped %f"%peak)
		print("Elbow peak ",i," ",peak)
		body.reset_pose()
		var foot := body.controls[2+i]
		var hip := body.rig.position
		var knee := body.controls[4+i]
		var support := body.controls[3-i]
		await move(4+i,Vector2(15*side,-106))
		print("Knee lift ",i," ",knee-body.controls[4+i]," foot ",foot-body.controls[2+i], " hip ",hip-body.rig.position)
		test(knee.y - body.controls[4+i].y > 74, "knee not raised")
		test(foot.y - body.controls[2+i].y > 64 and body.planted(1-i), "foot failed to follow knee")
		test(support.distance_to(body.controls[3-i]) < 2, "support slides")
		await shot("knee%d"%i)
		await move(4+i,Vector2(-15*side,106))
		test(body.planted(i) and body.planted(1-i),"lowering a raised knee left the foot floating")
		body.reset_pose()
		await move(4+i,Vector2(15*side,-106))
		var leg_start := body.controls[2+i]
		body.begin(2+i,leg_start)
		var peak_knee := 0.0
		for j in 46:
			var last_knee := body.controls[4+i]
			body.drag(leg_start + Vector2(-side*j,0))
			await physics_frame
			peak_knee = maxf(peak_knee,last_knee.distance_to(body.controls[4+i]))
		body.finish()
		print("Knee peak ",i," ",peak_knee)
		test(peak_knee < 8,"knee popped")
		await move(9,Vector2(side * 137,0))
		await wait(30)
		await shot("tip%d"%i)
		await wait(16)
		await shot("mid%d"%i)
		await wait(66)
		await shot("floor%d"%i)
		print("Fallen ",body.fallen, " feet ",body.feet," controls ",body.controls)
		test(body.fallen and body.fall == 1,"single support fall")
		test(not body.planted(0) and not body.planted(1), "still planted in fall")
		test(absf(body.controls[3-i].x - support.x) > 12, "old support remained fixed")
		for j in 2:
			var ankle: Node2D = body.legs[j].get_node("Knee/Ankle")
			var ankle_pos := body.to_local(ankle.global_position)
			var contact := ankle_pos.y + 33*cos(ankle.global_rotation) + 23*absf(sin(ankle.global_rotation))
			test(absf(contact - body.level(ankle_pos.x)) < 3,"shoe not grounded")
			test(body.controls[6+j].y <= body.level(body.controls[6+j].x)-12, "elbow underground")
		await move(9,Vector2(0,-150))
		await wait(40)
		for j in 2:
			test(absf(body.legs[j].tip.global_rotation) < 0.01, "shoe stayed tilted after impact")
			test(body.legs[j].middle.rotation * (2*j-1) >= -0.01, "knee reversed after impact")
		body.reset_pose()
		await move(2+i, Vector2(side*35,-120))
		await wait(80)
		test(not body.fallen and body.planted(1-i) and not body.planted(i), "single stance not stable")
		await move(9,Vector2(side*135,0))
		await wait(110)
		test(body.fallen and body.fall == 1 and body.contacts.has(Body.FOOT+i), "lifted shoe still in air after fall")
	await check_knee_stairs()
	stage.queue_free()
	await wait(6)
	print("Motion check: ",errors," failures")
	quit(errors)
