extends SceneTree
## 左右对称地验证真实触点、承重转移和落地后的二次失去支撑。
const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func wait(count: int) -> void:
	for frame in count: await physics_frame


func check(ok: bool, message: String) -> void:
	if not ok:
		print("FAIL ", message, " ", body.contacts, " ", body.controls)
		errors += 1


func shot(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, key)


func drag(part: int, delta: Vector2, cancel := false) -> void:
	var start := body.controls[part]
	stage.pointer.press(-1, start)
	check(stage.pointer.selected == part, "wrong grip %d" % part)
	for n in 18:
		stage.pointer.move(-1, start + delta * (n+1) / 18)
		await physics_frame
	stage.pointer.release(-1, start + delta, cancel)
	await wait(14)


func check_crouch() -> void:
	body.reset_pose()
	await drag(Body.BODY, Vector2(0, 190))
	for i in 2:
		var joint := body.controls[Body.KNEE+i]
		check(joint.y + Body.KNEE_RADIUS <= Body.level(joint.x) + 1, "knee sank through stage")


func check_knee(i: int) -> void:
	body.reset_pose()
	await drag(Body.KNEE+i, Vector2(0,110))
	var pivot := body.controls[Body.KNEE+i]
	check(body.contacts.has(Body.KNEE+i), "no knee contact")
	var foot := body.feet[i]
	await drag(Body.FOOT+i, Vector2(0,-90))
	check(foot.y - body.feet[i].y > 50, "ankle cannot rotate about knee")
	check(body.controls[Body.KNEE+i].distance_to(pivot) < 2, "loaded knee slipped before transfer")
	await drag(Body.FOOT+1-i, Vector2(0,-50))
	check(body.danger > 0, "center outside lone knee did not register risk")
	check(body.mass_center.x < body.support_span.x or body.mass_center.x > body.support_span.y, "expected unbalanced knee stance")
	check(body.contacts.has(Body.KNEE+i) and not body.contacts.has(Body.FOOT+1-i), "knee cannot take over last foot")
	if i == 1: await shot("knee-pivot")
	await drag(Body.FOOT+1-i, Vector2(0,55))
	await wait(100)
	check(body.danger == 0 and not body.fallen, "landing did not restore knee stance")


func check_arm(i: int) -> void:
	var side := i * 2 - 1
	body.reset_pose()
	await drag(Body.BODY, Vector2(side*84, 124))
	var shoulder := body.to_local(body.arms[i].global_position)
	var goal := Vector2(shoulder.x + side*54, Body.level(shoulder.x + side*54) - Body.HAND_RADIUS)
	if body.pinned[i]: await drag(i, Vector2(0, -45))
	await drag(Body.HAND+i, goal - body.controls[i])
	check(body.contacts.has(i), "hand cannot reach stage")
	var hip := body.rig.position
	await drag(Body.FOOT+i, Vector2(0,-80))
	await wait(340)
	print("Palm ",i," ",body.contacts, " risk ",body.danger)
	check(not body.fallen and body.danger == 0 and body.rig.position.distance_to(hip) < 1, "palm did not unload standing foot")
	check(body.controls[i].distance_to(goal) < 2 and not body.contacts.has(Body.FOOT+i), "palm slipped")
	if i == 1: await shot("palm-stance")
	await drag(i, Vector2(0,-85), true)
	check(body.contacts.has(i), "cancel did not restore brace")
	await drag(i, Vector2(0,-85))
	check(not body.contacts.has(i) and body.danger > 0, "removed hand still supporting")
	body.reset_pose()
	await drag(Body.BODY, Vector2(side*98,154))
	if body.pinned[i]: await drag(i, Vector2(0,-80))
	shoulder = body.to_local(body.arms[i].global_position)
	await drag(Body.ELBOW+i, shoulder + Vector2(side*8,120) - body.controls[Body.ELBOW+i])
	print("Elbow ",i," ",body.contacts)
	check(body.contacts.has(Body.ELBOW+i), "elbow cannot reach stage")
	await drag(Body.FOOT+i, Vector2(0,-68))
	await wait(180)
	check(body.contacts.has(Body.ELBOW+i) and body.danger == 0 and not body.fallen, "elbow did not take weight")
	if i == 1: await shot("elbow-stance")


func check_regain_foot(i: int) -> void:
	body.reset_pose()
	var side := i * 2 - 1
	await drag(Body.BODY, Vector2(side*86, 125))
	var base := body.to_local(body.arms[i].global_position)
	var x := base.x - side*43
	if body.pinned[i]: await drag(i, Vector2(0, -45))
	await drag(i, Vector2(x, Body.level(x) - Body.HAND_RADIUS) - body.controls[i])
	await drag(Body.FOOT+i, Vector2(0,-55))
	await drag(Body.FOOT+1-i, Vector2(0,-55))
	check(body.contacts.size() == 1 and body.contacts.has(i), "hand cannot take last foot")
	await drag(i, Vector2(0,-90))
	check(body.contacts.is_empty() and body.danger > 0, "lost contact did not cause instability")
	await drag(Body.FOOT+i, Vector2(0,90))
	check(body.planted(i) and not body.fallen, "cannot put foot back after losing support")


func check_fall(i: int) -> void:
	var side := i * 2 - 1
	body.reset_pose()
	await drag(Body.FOOT+i,Vector2(side*35,-120))
	await wait(340)
	var tilt := absf(body.chest.rotation)
	print("Caught ",i," ",body.contacts," tilt ",rad_to_deg(tilt))
	check(body.on_floor() and tilt < 1.42 and body._upper_support(), "failed to catch fall")
	if i == 1: await shot("caught")
	await drag(i, Vector2(0,-115))
	await wait(55)
	print("Released ",i," ",body.contacts," tilt ",rad_to_deg(absf(body.chest.rotation)))
	check(absf(body.chest.rotation) > tilt + 0.12, "chest hovering without support")
	if i == 1: await shot("released")
	check(body.on_floor() and not stage.buttons().has("stand"), "unexpected assisted stand")
	body.reset_pose()
	await drag(i, Vector2(-side*110,-103))
	body._collapse(side)
	await wait(75)
	print("Bent ",i," ",body.contacts, " roll ",body.chest.rotation)
	check(body.contacts.has(Body.ELBOW+i) and absf(body.chest.rotation) < 1.45, "bent arm did not land on elbow")
	if i == 1: await shot("elbow-catch")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	await wait(6)
	await check_crouch()
	for i in 2:
		await check_knee(i)
		await check_arm(i)
		await check_regain_foot(i)
		await check_fall(i)
	stage.queue_free()
	await wait(5)
	print("Support check: %d failures" % errors)
	quit(errors)
