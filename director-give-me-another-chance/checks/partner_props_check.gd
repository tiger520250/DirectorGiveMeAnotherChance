extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
var stage
var letter
var pointer
var detail
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	if ok: return
	errors += 1
	print("FAIL ", msg)


func wait(n: int) -> void:
	for i in n: await physics_frame


func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty(): return
	await process_frame
	RenderingServer.force_draw()
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path)==OK, key)


func click(key: String) -> void:
	if not stage.buttons().has(key):
		check(false, "missing " + key)
		return
	var p: Vector2 = stage.buttons()[key].get_center() - stage.body.position
	pointer.press(-1,p)
	pointer.release(-1,p)
	await wait(52 if key in ["room","desk"] else 4)


func grab() -> void:
	var p: Vector2 = stage.body.controls[1]
	var target: Vector2 = letter.position
	pointer.press(-1,p)
	for j in 22:
		pointer.move(-1,p.lerp(target,(j+1)/22.0))
		await physics_frame
	pointer.release(-1,target)
	await wait(8)
	if not stage.props.automatic:
		check(not letter.lifted(),"unexpected automatic grip")
		await click("take")
	check(letter.lifted() and not detail.visible, "held without opening")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage._rehearse()
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	var npc = stage.partner
	var a = npc.activities
	var b = npc.body
	var cup = a.cup
	var sat := false
	var drank := false
	var stumbled := false
	await wait(8)
	await click("room")
	for j in 2350:
		await physics_frame
		stumbled = stumbled or b.fallen
		if not sat and a.seat.occupied and b.contacts.has(b.HIP):
			sat = true
			check(not stage.props.available(a.seat),"occupied seat stays put")
			await shot("seated")
		if not drank and cup.guest_hand>=0 and absf(cup.rotation)>0.72:
			drank = true
			check(not stage.props.available(cup) and not cup.lifted(),"cup is reserved")
			check(cup.position.distance_to(b.controls[b.HEAD])<95,"cup near mouth")
			await shot("sip")
		if drank and cup.guest_hand<0 and cup.resting: break
	check(not stumbled,"balanced walk between props")
	check(sat,"real hip contact")
	check(drank,"sip")
	check(cup.resting and cup.position.distance_to(cup.home)<16 and not stage.props.done[0] and not stage.props.done[1],"replace without scoring")
	await click("desk")
	await grab()
	letter.tear = 0.42
	stage.say("信给你",2,true)
	a.stop()
	check(letter.lifted() and letter.guest_hand<0,"cancel handoff")
	stage.say("信给你",2,true)
	for i in 1500:
		await physics_frame
		if letter.guest_hand>=0: break
	await wait(32)
	check(letter.guest_hand>=0 and not letter.lifted() and stage.props.bindings.is_empty(),"one holder")
	check(not stage.buttons().has("inspect_Letter"),"guest owns the letter")
	await shot("holding")
	await click("exchange")
	await click("exchange")
	check(letter.guest_hand>=0 and not letter.lifted(),"cancel return")
	await click("exchange")
	for i in 700:
		await physics_frame
		if letter.lifted(): break
	check(letter.lifted() and letter.guest_hand<0 and letter.tear==0.42,"return with progress")
	await shot("returned")
	await click("inspect_Letter")
	check(detail.visible and letter.tear==0.42,"resume closeup after return")
	detail.close()
	await wait(3)
	stage.say("信给你",2,true)
	await wait(65)
	check(letter.guest_hand>=0,"second handoff before reset")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	check(not a.seat.occupied and letter.guest_hand<0 and not b.carrying.has(true),"reset ownership")
	print("Partner props check: ",errors," failures")
	quit(errors)
