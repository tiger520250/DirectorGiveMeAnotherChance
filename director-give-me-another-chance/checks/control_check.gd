extends SceneTree
## Replay gestures through the rehearsal pointer and measure the resulting joint positions.
const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func wait(count: int) -> void:
	for n in count: await physics_frame


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		print("FAIL ", message)


func shot(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, key)


func pull(from: Vector2, delta: Vector2, steps: int, id := -1) -> void:
	stage.pointer.press(id, from)
	for n in steps:
		stage.pointer.move(id, from + delta * (n+1) / steps)
		await physics_frame
	stage.pointer.release(id, from + delta)


func check_body() -> void:
	body.reset_pose()
	var chest := body.controls[Body.BODY]
	await pull(chest, Vector2(48,0), 24)
	var at_stop := body.controls[Body.BODY].x
	await wait(16)
	var after := body.controls[Body.BODY].x
	print("Chest 48px pull: moved %.1f, drift after stop %.1f" % [at_stop-chest.x, after-at_stop])
	check(absf(at_stop-chest.x-48) < 6 and absf(after-at_stop) < 6, "chest lag")
	body.reset_pose()
	var hips := body.rig.position
	await pull(hips, Vector2(40,0), 20)
	await wait(10)
	print("Hip 40px pull: moved %.1f, lean %.1f degrees" % [body.rig.position.x - hips.x, rad_to_deg(body.chest.rotation)])
	check(body.rig.position.x - hips.x > 34 and absf(body.chest.rotation) < 0.08, "pelvis cannot shift independently")
	check(body.planted(0) and body.planted(1), "hips dragged the feet")


func check_stiff_pose() -> void:
	body.reset_pose()
	var chest := body.controls[Body.BODY]
	var palm := body.chest.to_local(body.to_global(body.controls[Body.HAND]))
	var swing := 0.0
	stage.pointer.press(-1, chest)
	for frame in 24:
		if frame < 12:
			stage.pointer.move(-1, chest + Vector2(4 * (frame + 1), 0))
		await physics_frame
		var local_palm := body.chest.to_local(body.to_global(body.controls[Body.HAND]))
		swing = maxf(swing, palm.distance_to(local_palm))
		if frame == 11:
			stage.pointer.release(-1, chest + Vector2(48, 0))
			var lag := absf(body.controls[Body.BODY].x - chest.x - 48)
			print("Fast chest drag: %.2fpx lag at release" % lag)
			check(lag < 1.5, "chest trails a fast drag")
	print("Passive hand peak swing: %.2fpx" % swing)
	check(swing < 5, "passive arm swings too far")
	body.reset_pose()
	var head := body.controls[Body.HEAD]
	var drift := 0.0
	for frame in 100:
		await physics_frame
		drift = maxf(drift, head.distance_to(body.controls[Body.HEAD]))
	print("Idle head peak drift: %.2fpx" % drift)
	check(drift < 1, "idle head drift")


func check_limbs(i: int) -> void:
	body.reset_pose()
	var sign_x := i*2-1
	var reach := Vector2(sign_x,0)
	var hand := body.controls[i]
	var far := body.to_local(body.arms[i].global_position) + reach * 320
	stage.pointer.press(-1, hand)
	stage.pointer.move(-1, far)
	await wait(18)
	var extended := body.controls[i]
	if i == 1: await shot("reach-limit")
	stage.pointer.move(-1, far - reach * 20)
	await wait(5)
	var retraction := (extended - body.controls[i]).dot(reach)
	print("Hand %d reverse by 20px after full reach: %.1f" % [i, retraction])
	check(retraction > 14 and retraction < 25, "dead zone after reach")
	stage.pointer.cancel()
	await wait(16)
	check(body.controls[i].distance_to(hand) < 4, "cancel after reach")
	body.reset_pose()
	var foot := body.controls[Body.FOOT+i]
	await pull(foot,Vector2(0,-24),12,3)
	await wait(12)
	var lift := foot.y - body.controls[Body.FOOT+i].y
	print("Foot %d release after lifting 24px: %.1f" % [i,lift])
	check(absf(lift-24) < 2, "small intentional lift snapped to floor")


func check_pose_priority(i: int) -> void:
	body.reset_pose()
	var side := i * 2 - 1
	var hand := body.controls[i]
	stage.pointer.move(-1,hand)
	check(stage.pointer.hover == i and body.held < 0 and stage.pointer.choices.is_empty(), "hover claimed a drag")
	await pull(hand,Vector2(side*48,-100),16)
	await wait(10)
	var saved := body.chest.to_local(body.to_global(body.controls[i]))
	await pull(body.controls[Body.FOOT+i],Vector2(side*35,-120),20)
	await wait(140)
	var actual := body.chest.to_local(body.to_global(body.controls[i]))
	check(body.danger > 0.45 and saved.distance_to(actual) < 1, "balance changed a posed arm")


func check_balance(i: int) -> void:
	body.reset_pose()
	var side := i*2-1
	var anchor := body.controls[Body.FOOT+1-i]
	await pull(body.controls[Body.FOOT+i], Vector2(side*35,-120), 22)
	await wait(100)
	check(body.danger > 0.25, "unbalanced stance has no weight")
	var before := body.danger
	var hip := body.rig.position
	var correction := Vector2(-side*29,0)
	stage.pointer.press(-1,hip)
	check(stage.pointer.selected == Body.HIP, "hip lost to other handle")
	stage.pointer.move(-1, hip + correction)
	await wait(20)
	if i == 1: await shot("balancing")
	stage.pointer.release(-1, hip + correction)
	await wait(360)
	print("Side %d balance after 6s: %.2f -> %.2f, offset %.1f" % [i,before,body.danger,body.balance_offset])
	check(body.danger == 0 and not body.fallen and body.support_side == 1-i, "could not balance with hips")
	check(anchor.distance_to(body.controls[Body.FOOT+1-i]) < 2, "standing foot lost contact")
	await pull(body.rig.position, -correction, 16)
	await wait(60)
	check(body.danger > 0.15, "moving out of balance did not restore risk")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	await wait(8)
	await check_body()
	await check_stiff_pose()
	for i in 2:
		await check_limbs(i)
		await check_pose_priority(i)
		await check_balance(i)
	stage.queue_free()
	await wait(4)
	print("Control check: %d failures" % errors)
	quit(errors)
