extends SceneTree
## 60 Hz 下用实际指针拖动，覆盖单脚失衡、主动补救和落地时序。

const Stage := preload("res://theatre/theatre.tscn")
const Body := preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0
var impacts := 0
var capture_dir := ""


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func wait(ticks: int) -> void:
	for n in ticks: await physics_frame


func drag(part: int, delta: Vector2, duration := 20) -> void:
	var start := body.controls[part]
	stage.pointer.press(-1, start)
	check(stage.pointer.selected == part, "cannot grab part %d" % part)
	for n in duration:
		stage.pointer.move(-1, start + delta * (n+1) / duration)
		await physics_frame
	stage.pointer.release(-1, start + delta)


func on_impact() -> void:
	impacts += 1
	check(body.fallen and body.fall < 1, "impact outside fall")
	check(absf(body.rig.position.y - (body.level(body.rig.position.x) - 59)) < 3, "early impact")


func capture(index: int) -> void:
	var image := root.get_texture().get_image().get_region(Rect2i(430, 130, 740, 610))
	image.save_png(capture_dir.path_join("balance%03d.png" % index))


func check_wide_stance() -> void:
	# 台阶旁的宽站姿，脚踝相距 294 像素，身体稍向右倾。
	body.reset_pose()
	var before := impacts
	await drag(Body.FOOT, Vector2(-107, 0))
	await drag(Body.FOOT+1, Vector2(77, 0))
	await drag(Body.BODY, Vector2(32, 0))
	check(body.planted(0) and body.planted(1) and body.feet[1].x-body.feet[0].x > 290, "wide stance setup")
	var peak := 0.0
	for n in 600:
		await physics_frame
		peak = maxf(peak, body.danger)
	print("Wide stance after 10s: peak danger %.2f, fallen %s" % [peak, body.fallen])
	check(peak == 0 and not body.fallen and impacts == before, "balanced wide stance triggered stumble")
	if not capture_dir.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture_dir.path_join("wide-stance.png"))
	# 拖到腿长极限后保持按住，再松开。鞋底始终贴地。
	body.reset_pose()
	var foot := body.controls[Body.FOOT+1]
	stage.pointer.press(-1, foot)
	stage.pointer.move(-1, foot + Vector2(360, 0))
	await wait(180)
	check(body.danger == 0 and not body.fallen, "pointer beyond reach triggered stumble")
	stage.pointer.release(-1, foot + Vector2(360, 0))
	await wait(120)
	check(body.planted(0) and body.planted(1) and body.danger == 0, "wide stance unstable after release")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	body.hit_floor.connect(on_impact)
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().is_empty():
		capture_dir = OS.get_cmdline_user_args()[0]
	await wait(6)
	for i in [1,0]:
		body.reset_pose()
		var side: int = 2*i-1
		var support := body.controls[3-i]
		var origin := body.rig.position
		var count := impacts
		await drag(2+i, Vector2(side*35, -120))
		var start_fall := -1
		var lowest := 0.0
		var spread := 0.0
		var max_delta := 0.0
		for n in 390:
			var previous := body.rig.position
			await physics_frame
			if i == 1 and n % 2 == 0 and not capture_dir.is_empty():
				RenderingServer.frame_post_draw.connect(capture.bind(n >> 1), CONNECT_ONE_SHOT)
			if not body.fallen:
				lowest = maxf(lowest, body.rig.position.y - origin.y)
				spread = maxf(spread, absf(body.controls[1].x - body.controls[0].x))
				check(support.distance_to(body.controls[3-i]) < 3, "support moved before collapse")
			elif start_fall == -1:
				start_fall = n
				check(impacts == count, "thud played during takeoff")
			max_delta = maxf(max_delta, previous.distance_to(body.rig.position))
		print("Side %d: onset %.2fs, hip drop %.1f, spread %.1f, max hip step %.1f" % [i,start_fall/60.0,lowest,spread,max_delta])
		check(start_fall > 130 and start_fall < 330, "unexpected endurance")
		check(lowest > 30 and spread > 315 and max_delta < 17, "missing gradual loss of balance")
		check(body.fall == 1 and impacts == count+1, "expected one impact")
		body.reset_pose()
		await drag(2+i, Vector2(side*35, -120))
		await wait(170)
		check(body.danger > 0.45 and not body.fallen, "no chance to recover")
		await drag(2+i, Vector2(-side*35, 120))
		await wait(120)
		check(body.planted(0) and body.planted(1) and body.danger == 0 and not body.fallen, "landing did not arrest fall")
		check(body.rig.position.distance_to(origin) < 3 and impacts == count+1, "residual slump or false impact")
	# 持续按住同一只脚也能失衡。倒下时释放旧手势，抬指不会把腿拉回空中。
	body.reset_pose()
	var foot := body.controls[3]
	stage.pointer.press(-1, foot)
	stage.pointer.move(-1, foot + Vector2(40, -120))
	await wait(370)
	check(body.fallen and body.held == -1 and stage.pointer.selected == -1, "stale pointer on fall")
	var resting := body.controls[3]
	stage.pointer.release(-1, foot + Vector2(30, -150))
	await wait(10)
	check(resting.distance_to(body.controls[3]) < 1 and body.fall == 1, "foot pulled back after release")
	await check_wide_stance()
	stage.queue_free()
	await wait(6)
	print("Balance check: %d failures" % errors)
	quit(errors)
