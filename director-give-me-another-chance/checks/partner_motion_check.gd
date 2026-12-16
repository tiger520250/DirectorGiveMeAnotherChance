extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
const Letter = preload("res://plays/letter.tres")
const Family = preload("res://plays/family.tres")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(valid: bool, label: String) -> void:
	if not valid:
		failures += 1
		print("FAIL ",label)

func wait(n: int) -> void:
	for j in n: await physics_frame

func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(key+".png"))

func _run() -> void:
	var stage = Stage.instantiate()
	root.add_child(stage)
	stage._rehearse()
	var partner = stage.partner
	var actor = partner.body
	var player = stage.body
	await wait(20)
	for direction in [1,-1]:
		partner._start("walk",5)
		partner.target_x = actor.rig.position.x+75
		await wait(11)
		actor._collapse(direction)
		var grounded := false
		var supported := false
		var landing := Vector2.ZERO
		var last_hip: Vector2 = actor.rig.position
		for j in 260:
			await physics_frame
			if partner.action=="recover":
				if not grounded:
					grounded = true
					landing = actor.rig.position
				if actor.contacts.has(0) or actor.contacts.has(1): supported = true
				check(last_hip.distance_to(actor.rig.position)<14,"no teleport")
				if direction==1 and j%20==0: await shot("rise"+str(j))
			last_hip = actor.rig.position
			if grounded and not actor.fallen: break
		check(grounded and supported,"grounded and braced")
		await wait(34)
		check(not actor.fallen and actor.planted(0) and actor.planted(1) and absf(actor.rig.position.x-landing.x)<50,"standing near landing")
		check(actor.danger<0.05 and not actor.pinned.has(true),"regained balance")
		await shot("stand"+str(direction))
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(10)
	player.begin(1,player.controls[1])
	var palm: Vector2 = player.controls[1]
	for j in 30:
		player.drag(palm.lerp(Vector2(888,300),(j+1)/30.0))
		await physics_frame
	player.finish()
	var touched := false
	for j in 60:
		await physics_frame
		if actor.controls[0].distance_to(player.controls[1])<32:
			touched = true
			await shot("touch")
			break
	check(touched,"high five reaches offered palm")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	player.lean = 0.62
	await wait(28)
	check(partner.action=="curtsy" and actor.drop>3,"answer a bow")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	stage.stage_rate = 0.4
	actor._collapse(-1)
	await wait(210)
	check(actor.fallen,"respect stage clock")
	stage._intermit(true)
	var paused: Vector2 = actor.rig.position
	await wait(20)
	check(actor.rig.position==paused,"pause recovery")
	stage._intermit(false)
	await wait(360)
	check(not actor.fallen and actor.planted(1),"finish at slow speed")
	stage.stage_rate = 1
	actor._collapse(1)
	await wait(100)
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(24)
	check(not actor.fallen and actor.is_physics_processing() and absf(actor.rig.position.x-partner.HOME)<2,"reset cancels rise")
	print("Partner motion check: ",failures," failures")
	quit(failures)
