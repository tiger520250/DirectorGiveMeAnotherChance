extends SceneTree

const Stage = preload("res://theatre/theatre.tscn")
var stage
var body
var pointer
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func verify(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		errors += 1


func frame(count: int) -> void:
	for i in count: await physics_frame


func capture(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	verify(root.get_texture().get_image().save_png(path) == OK, "capture " + key)


func click(pos: Vector2) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.position = body.get_global_transform_with_canvas() * pos
	button.pressed = true
	pointer._input(button)
	button.pressed = false
	pointer._input(button)


func drag(index: int, delta: Vector2, duration := 12) -> void:
	var start: Vector2 = body.controls[index]
	pointer.press(-1,start)
	verify(pointer.selected == index, "wrong selection %d -> %d" % [index, pointer.selected])
	for i in duration:
		pointer.move(-1,start + delta * (i+1)/duration)
		await physics_frame
	pointer.release(-1,start + delta)
	await frame(24)


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	body = stage.body
	pointer = stage.pointer
	await frame(12)
	await capture("main-menu")
	click(Vector2(409,652))
	verify(stage.skin_index == 1,"menu skin")
	click(Vector2(640,651))
	verify(stage.guide, "guide")
	await capture("help")
	click(Vector2(790,689))
	click(Vector2(520,555))
	await frame(12)
	verify(stage.menu and not stage.can_pose(),"ticket tear precedes change")
	await frame(62)
	verify(stage.can_perform(),"start rehearsal")
	await capture("rehearsal")
	for i in body.handles.size():
		body.reset_pose()
		var before: Vector2 = body.controls[i]
		var shift := Vector2(65, -40) if i not in [4,5] else Vector2(0, 95)
		await drag(i,shift)
		verify(before.distance_to(body.controls[i]) > 8, "part not moving %d" % i)
	body.reset_pose()
	stage.tasks.reset()
	await drag(0,Vector2(-15,-357))
	await frame(24)
	verify(stage.tasks.done[0], "raise hand: " + str(body.controls))
	await capture("wave")
	await drag(3,Vector2(85,0))
	await drag(2,Vector2(85,0))
	verify(stage.tasks.done[1] and body.controls[0].y < body.controls[8].y-40, "walk and hold")
	await drag(5,Vector2(0,125))
	await frame(32)
	verify(stage.tasks.done[2],"kneel")
	await capture("kneel")
	await drag(9,Vector2(0,-140))
	await drag(9,Vector2(94,0))
	await drag(9,Vector2(-94,0))
	verify(stage.tasks.done[3], "bow")
	await frame(24)
	await capture("encore")
	click(Vector2(1455,76))
	verify(not stage.tasks.done.has(false),"reset preserves sheet")
	var start: Vector2 = body.controls[8]
	pointer.press(0,start)
	pointer.move(0,start+Vector2(44,0))
	pointer.press(1,start)
	pointer.release(1,start)
	verify(body.held == 8, "second finger stole drag")
	pointer.cancel()
	verify(body.held == -1 and body.nod == 0, "cancel restores head")
	await drag(2, Vector2(-180,0))
	verify(body.feet[0].x >= 553,"riser not solid")
	body.reset_pose()
	for target in [Vector2(580,655),Vector2(684,655),Vector2(503,623),Vector2(597,655),Vector2(406,591),Vector2(503,623),Vector2(261,559),Vector2(350,559)]:
		var i := 0 if target.x < body.feet[0].x else 1
		var src: Vector2 = body.controls[2+i]
		var delta: Vector2 = target - body.feet[i]
		pointer.press(-1,src)
		pointer.move(-1,src+Vector2(0,-80))
		await frame(6)
		pointer.move(-1,src + Vector2(delta.x,-80))
		await frame(10)
		pointer.release(-1,src+delta)
		await frame(15)
		verify(body.feet[i].distance_to(target) < 2 and body.planted(i),"step "+str(target)+" got "+str(body.feet))
	await capture("stairs")
	await drag(3, Vector2(63,0))
	verify(body.feet[1].y == 591, "step down")
	body.reset_pose()
	await drag(3,Vector2(270,0))
	await frame(85)
	verify(body.planted(0) and body.planted(1) and body.danger == 0, "wide stance should stay stable")
	await capture("wide-stance")
	body.reset_pose()
	await drag(3,Vector2(35,-120))
	await drag(9,Vector2(135,0))
	await frame(110)
	verify(body.fallen and body.fall == 1, "unsupported lean should fall")
	await capture("fall")
	await drag(9,Vector2(0,-148))
	verify(not stage.buttons().has("stand"), "unexpected stand control")
	click(stage.buttons().reset.get_center())
	await frame(10)
	verify(not body.fallen and body.planted(0) and body.planted(1), "reset after fall")
	body.reset_pose()
	for n in 10:
		var side := n % 2 if n >= 5 else 1 - n % 2
		var shift := -72 if n >= 5 else 72
		var old: Vector2 = body.feet[side]
		await drag(2+side,Vector2(shift,0),6)
		verify(absf(body.feet[side].x - old.x - shift) < 1 and body.planted(side), "step %s" % n)
	verify(not body.fallen, "walking stability")
	body.reset_pose()
	var touch := InputEventScreenTouch.new()
	touch.index = 3
	touch.position = body.get_global_transform_with_canvas() * body.controls[0]
	touch.pressed = true
	pointer._input(touch)
	var motion := InputEventScreenDrag.new()
	motion.index = 3
	motion.position = touch.position - Vector2(0,340)
	pointer._input(motion)
	await frame(3)
	verify(body.held == 0, "touch drag")
	touch.canceled = true
	touch.pressed = false
	pointer._input(touch)
	await frame(5)
	verify(body.held == -1 and body.controls[0].y > 450,"touch cancel")
	body.feet[0].x = body.feet[1].x + 24
	await frame(20)
	pointer.press(0,body.controls[2])
	verify(pointer.choices.is_empty(), "instant menu")
	await frame(25)
	verify(pointer.choices.size() >= 2, "overlap labels")
	var choice: int = pointer.choices[1]
	pointer.move(0,pointer.marker(1))
	await frame(6)
	verify(not pointer.choices.is_empty(), "premature selection")
	await frame(12)
	verify(pointer.choices.is_empty() and pointer.selected == choice, "dwell selection")
	pointer.cancel()
	body.reset_pose()
	click(Vector2(108,76))
	await frame(50)
	verify(stage.menu, "exit stage")
	stage.queue_free()
	await frame(3)
	print("Rehearsal check: ",errors," failures")
	quit(errors)
