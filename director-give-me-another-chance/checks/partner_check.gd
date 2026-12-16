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
	var partner = stage.partner
	var actor = partner.body
	var player = stage.body
	check(not partner.visible and not actor.is_physics_processing(),"hidden in menu")
	stage._rehearse()
	await wait(60)
	check(partner.take.book==null and actor.rig.expression!=player.rig.expression,"free and independent")
	await shot("free")
	var start: float = actor.rig.position.x
	await wait(171)
	check(stage.ticket_x+320<1600 and stage.command_at(stage.hud.ticket_transform()*Vector2(125,123))=="task0","task sheet visible and clickable at rest")
	check(not actor.fallen and absf(actor.rig.position.x-start)>30,"walking on own feet")
	var palm: Vector2 = player.controls[0]
	player.begin(0,palm)
	for i in 35:
		player.drag(palm.lerp(Vector2(589,216),(i+1)/35.0))
		await physics_frame
	player.finish()
	await wait(32)
	check(partner.action=="wave" and actor.controls[0].y<actor.controls[8].y,"respond to raised hand")
	await shot("wave")
	player._collapse(-1)
	await wait(46)
	check(partner.action=="concern","notice fall")
	await shot("fall")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	var first := {"妻子":actor,"送信人":player}
	check(partner.cast_in(Letter,first),"first casting")
	stage.say("他还活着",3,true)
	await wait(46)
	check(partner.reply=="那他什么时候回来？","first role")
	await shot("wife")
	stage.say("他不会回来了",3,true)
	await wait(44)
	check(partner.action=="sad","new information")
	check(partner.cast_in(Family,{"女儿":actor,"访客":player}),"second casting")
	stage.say("他还活着",3,true)
	await wait(42)
	check(partner.reply=="谢谢你告诉我。","different outcome")
	await shot("daughter")
	partner.free_rehearsal()
	stage.say("他还活着",3,true)
	await wait(32)
	check(partner.action=="listen" and partner.reply.is_empty() and partner.take.progress.is_empty(),"no plot in rehearsal")
	check(partner.take.begin(Letter,{"妻子":player,"送信人":actor}),"recast")
	check(partner.take.observe(player,"letter").get("say")=="有他的消息吗？" and partner.take.observe(actor,"letter").is_empty(),"branch belongs to role")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	stage._scroll_to(1200)
	check(partner.position.x==-1200 and partner.take.book==null,"world space and reset")
	stage._show_menu()
	check(not partner.visible,"leave stage")
	print("Partner check: ",failures," failures")
	quit(failures)
