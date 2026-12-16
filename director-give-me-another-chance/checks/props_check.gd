extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
var stage
var props
var body: Body
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL ", msg, " palms ", body.controls.slice(0,2), " feet ", body.feet, " grips ", props.bindings, " cup ", props.get_node("Cup").position, " crate ", props.get_node("Crate").position)
		errors += 1


func wait(n: int) -> void:
	for j in n: await physics_frame


func shot(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, key)


func click(key: String) -> void:
	if not stage.buttons().has(key):
		check(false, "no button " + key)
		return
	var p: Vector2 = stage.buttons()[key].get_center() - body.position
	stage.pointer.press(-1, p)
	stage.pointer.release(-1, p)
	await wait(46 if key == "room" else 6)


func pull(part: int, to: Vector2, cancel := false, linger := 0) -> void:
	var p := body.controls[part]
	var delta := to - p
	var pointer = stage.pointer
	pointer.press(-1, p)
	if not pointer.choices.is_empty():
		check(pointer.choices.has(part), "missing overlap option")
		p = pointer.marker(pointer.choices.find(part))
		pointer.move(-1, p)
	check(pointer.selected == part, "pick %s" % part)
	for j in 24:
		pointer.move(-1, p + delta * (j+1)/24.0)
		await wait(1)
	if linger > 0: await wait(linger)
	pointer.release(-1, p + delta, cancel)
	await wait(12)



func at(x: float, y: float) -> Vector2:
	return Vector2(x + stage.Props.SPAN, y)


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	body = stage.body
	props = stage.props
	var cup = props.get_node("Cup")
	var crate = props.get_node("Crate")
	var chair = props.get_node("Chair")
	await wait(12)
	check(not props.room and body.surface_y(310) == 592, "rehearsal")
	await click("room")
	await wait(12)
	check(props.room and body.surface_y(at(310,0).x) == 688 and stage.wipe == 0, "room")
	await shot("prop-room")
	check(not props.automatic,"manual pickup is the default")
	await click("mode")
	check(not chair.touches(at(540,665), 9), "chair gap")
	await pull(1, at(865,487))
	check(props.bindings.is_empty() and props.candidate == null, "near miss")
	await pull(1, at(906,485), true)
	check(props.bindings.is_empty(), "cancel")
	await pull(1, at(906,485))
	check(props.bindings.get(1) == cup and props.done[0], "auto cup")
	var initial := body.attachment(1).get_rotation()
	var initial_cup: float = cup.rotation
	await pull(1, at(939,307))
	var angle := angle_difference(initial, body.attachment(1).get_rotation())
	check(absf(angle) > 0.1 and absf(angle_difference(initial_cup + angle,cup.rotation)) < 0.01, "palm angle")
	await shot("cup-lift")
	await pull(0, at(554,470),false,30)
	check(props.bindings.get(0) == chair and props.bindings.get(1) == cup, "independent hands")
	check(body.load_weight == cup.weight + chair.weight and not body.shared_grip, "summed weight")
	var other: Vector2 = chair.position
	await pull(1, at(901,379))
	check(chair.position.distance_to(other) < 2, "no cross movement")
	await pull(0, at(564,354))
	await shot("dual-grip")
	await click("drop_Chair")
	check(props.bindings.get(1) == cup and body.load_weight == cup.weight, "independent release")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await click("mode")
	await pull(1, at(903,478))
	check(props.bindings.is_empty() and props.candidate == cup, "confirm offer")
	await click("take")
	await click("skin")
	check(props.bindings.get(1) == cup and body.carrying[1], "costume preserves grip")
	await click("skin")
	await click("turn_Cup")
	check(cup.rotation > 1.4, "turn")
	await click("turn_Cup")
	await click("drop_Cup")
	await wait(64)
	check(props.done[1] and cup.resting, "cup back")
	await click("mode")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await pull(1, at(905,482))
	await click("room")
	check(props.bindings.get(1) == cup and cup.position.x < 1100 and crate.position == crate.home and not props.room, "transport")
	await click("drop_Cup")
	await wait(45)
	check(cup.resting and cup.position.y > 640, "rehearsal drop")
	await click("room")
	check(cup.position.x < 1100, "remember location")
	await pull(1, at(845,387))
	await pull(Body.HIP, at(752,510))
	await pull(1, at(920,512))
	check(body.pinned[1] and props.candidate == crate and props.bindings.is_empty(), "rest on crate")
	await shot("crate-top")
	await click("take")
	check(props.bindings.get(1) == crate and not body.pinned[1] and not crate.lifted(), "grip from top")
	await shot("first-grip")
	await pull(1, at(785,503))
	check(crate.position.x < at(860,0).x and crate.position.y == 610, "drag crate")
	await pull(0, at(757,531),false,32)
	check(crate.lifted() and body.shared_grip, "two hands")
	await pull(1, body.controls[1] + Vector2(50,-108))
	check(props.done[2] and crate.position.y < 555, "carry crate")
	await shot("crate-lift")
	await click("room")
	check(not props.room and crate.lifted() and crate.position.x < 1100, "carry box between rooms")
	await click("room")
	await click("drop_Crate")
	await wait(60)
	check(crate.resting and not body.carrying.has(true), "crate dropped")
	check(body.planted(0) and body.planted(1) and not body.fallen, "no platform teleport")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await pull(0, at(590,461),false,30)
	check(props.bindings.get(0) == chair, "take chair")
	await click("turn_Chair")
	await click("drop_Chair")
	await wait(50)
	check(chair.resting and not chair.supports(chair.position.x), "chair on side")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await pull(0, at(540,488),false,30)
	check(props.bindings.get(0) == chair, "backrest")
	await pull(2, body.controls[2] + Vector2(-42,0))
	await pull(3, body.controls[3] + Vector2(42,0))
	await pull(0, at(781,474))
	await click("turn_Chair")
	await click("turn_Chair")
	await click("drop_Chair")
	await wait(48)
	await pull(Body.HIP, body.controls[Body.HIP] + Vector2(0,90))
	check(body.contacts.has(Body.HIP) and not body.fallen, "sit on seat")
	await shot("chair-seat")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await pull(2, at(649,483))
	await pull(2, at(555,545))
	check(props.done[3] and body.planted(0) and props.bindings.is_empty(), "step on chair")
	check(not stage.tasks.done.has(true), "isolated tasks")
	await shot("chair-step")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	check(cup.position == cup.home and not props.done.has(false), "reset")
	await pull(3, body.controls[3] + Vector2(115,0))
	check(crate.position.x > crate.home.x + 4, "foot pushes crate")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await pull(3, at(854,466))
	await pull(3, at(955,528))
	check(body.planted(1) and absf(body.feet[1].y + Body.SOLE - crate.top()) < 1, "step onto box")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await click("room")
	var middle := false
	for j in 13:
		if props.room: break
		var part := 3 - j%2
		var x := body.rig.position.x
		await pull(part, body.controls[part] + Vector2(118,0))
		check(absf(body.rig.position.x - x) < 160 and stage.wipe == 0, "no jump")
		if stage.scroll > 250 and stage.scroll < 900 and not middle:
			middle = true
			await shot("continuous")
	await wait(30)
	check(middle and props.room and stage.scroll < 1150, "walk past boundary")
	for j in 6:
		if not props.room: break
		var part := 2 + j%2
		await pull(part, body.controls[part] - Vector2(118,0))
	check(not props.room and stage.wipe == 0, "reverse through boundary")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await click("room")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await pull(1, at(905,478))
	body.stumbled.emit()
	check(props.bindings.is_empty() and not body.carrying.has(true), "lose grip on stumble")
	await click("menu")
	await wait(52)
	check(stage.menu and not props.visible and not props.done.has(true), "exit resets session")
	print("Props check: ", errors, " failures")
	quit(1 if errors else 0)




