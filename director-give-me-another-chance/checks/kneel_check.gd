extends SceneTree
## Exercise the real pointer path, both legs, and measure contact rather than only the task flag.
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
	for frame in n: await physics_frame


func shot(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "capture " + key)


func press_knee(i: int, approach: String) -> void:
	body.reset_pose()
	stage.tasks.reset()
	var id := -1 if i == 0 else 2
	var part := Body.KNEE+i
	var start := body.controls[part]
	var other := body.controls[Body.FOOT+1-i]
	var other_knee := body.controls[Body.KNEE+1-i]
	var pointer = stage.pointer
	pointer.press(id, start)
	check(pointer.selected == part, "pickup")
	if approach == "side": pointer.move(id, start + Vector2(16, 2))
	if approach == "up": pointer.move(id, start + Vector2(0, -9))
	await wait(3)
	var drift := 0.0
	var delta := Vector2(14 if approach == "side" else 0, 76)
	for n in 38:
		pointer.move(id, start + delta * (n+1)/38.0)
		await physics_frame
		drift = maxf(drift, other.distance_to(body.controls[Body.FOOT+1-i]))
		if n == 18:
			var down := body.controls[part].y - start.y
			var other_down := body.controls[Body.KNEE+1-i].y - other_knee.y
			print(approach, " ", i, " midway knee/other ", snappedf(down,0.1), " / ", snappedf(other_down,0.1))
			check(down > 20 and down > other_down + 8, "knees squatted together")
			if approach == "straight": await shot("half%d" % i)
	pointer.release(id, start + delta)
	await wait(70)
	var knee := body.controls[part]
	var gap := body.level(knee.x) - Body.KNEE_RADIUS - knee.y
	print("  kneeling ",body.kneeling," gap ",snappedf(gap,0.1)," support drift ",snappedf(drift,0.1)," feet ",body.feet)
	check(body.kneeling == i and absf(gap) < 2 and stage.tasks.done[2], "missed half kneel " + approach)
	check(body.planted(1-i) and drift < 2 and body.danger == 0, "other foot slipped")
	if approach == "straight": await shot("kneeling%d" % i)


func check_regrab(i: int) -> void:
	var knee := Body.KNEE + i
	var start := body.controls[knee]
	var pointer = stage.pointer
	pointer.press(-1, start)
	check(pointer.selected == knee and pointer.choices.is_empty(), "cannot regrab kneeling knee")
	pointer.move(-1, start + Vector2(0, -55))
	await wait(18)
	pointer.cancel()
	await wait(24)
	check(body.kneeling == i and start.distance_to(body.controls[knee]) < 2, "kneel cancelled incorrectly")
	pointer.press(-1, start)
	pointer.release(-1, start + Vector2(0, -90))
	await wait(32)
	check(body.kneeling < 0 and body.drop < 1 and body.planted(0) and body.planted(1), "knee did not rise")


func check_stance(i: int, width: float, center := 820.0) -> void:
	body.reset_pose()
	stage.tasks.reset()
	for side in 2:
		var x := center + (2*side-1) * width * 0.5
		body.feet[side] = Vector2(x, body.level(x) - Body.SOLE)
	await wait(40)
	var start := body.controls[Body.KNEE+i]
	var support := body.feet[1-i]
	body.begin(Body.KNEE+i, start)
	for n in 30:
		body.drag(start + Vector2(0, 4*(n+1)))
		await physics_frame
	body.finish()
	await wait(70)
	var knee := body.controls[Body.KNEE+i]
	print("width ",width," gap ",body.level(knee.x)-Body.KNEE_RADIUS-knee.y," steps ",body.feet, " other knee ", body.controls[Body.KNEE+1-i])
	check(body.kneeling == i and stage.tasks.done[2] and body.feet[1-i] == support, "missed kneel after step %d" % width)


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	for i in 2:
		for approach in ["straight", "side", "up"]:
			await press_knee(i, approach)
		await check_regrab(i)
		for width in [48.0, 190.0, 290.0]: await check_stance(i, width)
	await check_stance(0, 110.0, 665.0)
	await check_stance(1, 64.0, 475.0)
	stage.queue_free()
	await wait(3)
	print("Kneel check: %d failures" % errors)
	quit(errors)
