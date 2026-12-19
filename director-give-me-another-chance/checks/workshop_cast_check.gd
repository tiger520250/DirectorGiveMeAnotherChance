extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
const ShowDriver = preload("res://workshop/runtime/performance.gd")
const Schema = preload("res://workshop/core/schema.gd")
var failed := false
var count := 0
func _initialize() -> void: call_deferred("run")
func expect(test: bool, message: String) -> void:
	count += 1
	if not test:
		failed = true
		push_error(message)
func frames(n: int) -> void:
	for i in n: await physics_frame
func run() -> void:
	var stage = Stage.instantiate()
	root.add_child(stage)
	var play := ShowDriver.new()
	stage.add_child(play)
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json"))
	var checks:=preload("res://workshop/core/diagnostics.gd").new()
	var issues:=checks.scan(book)
	expect(checks.errors==0,str(issues))
	var pack:=preload("res://workshop/core/package.gd").pack_book(book)
	expect(pack.error=="",pack.error)
	var error := play.begin(book,true)
	expect(error=="", error)
	await frames(8)
	var body=stage.body
	var npc=play.ensemble.actors.host
	var cup=play.items.glass
	expect(play.ensemble.owner(cup)=="host" and npc.carrying[0] and not body.carrying[0],"NPC start ownership")
	await frames(265)
	print("NPC at ",npc.rig.position," cup ",cup.position," hands ",body.controls.slice(0,2)," job ",play.ensemble.jobs," event ",play.runner.event_id)
	expect(npc.rig.position.x<930 and stage.props.offered_items.has(cup),"walk and present")
	expect(play.runner.event_id=="serve" and not cup.lifted(),"no automatic receipt")
	var old_position: float=npc.rig.position.x
	var visitor_x: float=body.rig.position.x
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var path:=ProjectSettings.globalize_path("user://workshop_serve.png")
		expect(root.get_texture().get_image().save_png(path)==OK,"save screenshot")
		print("CAP ",path)
		if OS.get_cmdline_user_args().has("--shot-only"):
			play.stop_audio()
			stage.queue_free()
			for i in 20: await process_frame
			quit(1 if failed else 0)
			return
	body.translate_pose(-140)
	await frames(165)
	print("new position ",npc.rig.position," cup ",cup.position," hand ",body.controls[1])
	expect(body.rig.position.x<visitor_x-100 and npc.rig.position.x<old_position-90 and stage.props.offered_items.has(cup),"follow visitor")
	body.begin(1,body.controls[1])
	body.aim_drag(cup.position)
	await frames(25)
	body.finish()
	stage.props.offer(1)
	await frames(3)
	expect(stage.props.candidate==cup,"real hand offer")
	stage.props.take()
	await frames(4)
	expect(stage.props.bindings.get(1)==cup and not npc.carrying[0] and play.ensemble.owner(cup)=="visitor","one owner after contact")
	expect(play.runner.event_id=="thanks" and play.ensemble.jobs.is_empty(),"event matches actual delivery")
	play.retry()
	await frames(10)
	expect(play.ensemble.actors.size()==2 and play.ensemble.actors.host!=npc and play.ensemble.owner(play.items.glass)=="host","fresh actors on retry")
	await frames(265)
	var held_cup=play.items.glass
	expect(stage.props.offered_items.has(held_cup),"no offer before guest fall")
	var handoff:Dictionary=play.ensemble.jobs.host
	var started:float=handoff.age
	play.ensemble.unavailable_peer="visitor"
	play.ensemble._pursue("host",0.5)
	expect(handoff.state=="waiting" and is_equal_approx(handoff.age,started+0.5) and not stage.props.offered_items.has(held_cup),"waiting for peer must withdraw offer and keep task time")
	play.ensemble.unavailable_peer=""
	play.ensemble._pursue("host",0.25)
	expect(is_equal_approx(handoff.age,started+0.75) and stage.props.offered_items.has(held_cup),"recovered peer should resume offer with no double counting")
	stage.body._collapse(-1.0)
	await frames(15)
	expect(stage.body.fallen and not stage.props.offered_items.has(held_cup),"offer should be withdrawn while guest is down")
	expect(play.ensemble.owner(held_cup)=="host" and play.runner.event_id=="serve","guest fall should not count as receiving")
	await frames(622)
	expect(play.runner.event_id=="leave" and play.ensemble.jobs.is_empty() and stage.props.offered_items.is_empty(),"refusal timeout releases task")
	expect(play.ensemble.owner(play.items.glass)=="host","refusal keeps cup")
	play.retry()
	await frames(6)
	var request:Dictionary=play.ensemble.jobs.host.effect.duplicate(true)
	request.request_id+=12345
	play.ensemble.command(request,play.items)
	expect(play.ensemble.notices.back().status=="busy" and play.ensemble.jobs.host.effect.request_id!=request.request_id,"second command cannot steal actor")
	play.ensemble.actors.host._collapse(1.0)
	await frames(4)
	expect(play.runner.event_id=="leave" and play.ensemble.owner(play.items.glass)=="" and stage.props.guest_actors.is_empty(),"stumble interrupts offer and releases actual cup")
	await frames(280)
	print("recovery: ",play.ensemble.actors.host.fall," floor: ",play.ensemble.actors.host.on_floor()," state: ",play.ensemble.recovering.keys()," performer: ",stage.can_perform())
	expect(not play.ensemble.actors.host.fallen,"actor recovered")
	play.stop_audio()
	stage.queue_free()
	# The dummy audio driver runs in real time even at fixed FPS.
	var deadline := Time.get_ticks_msec()+250
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	print("Workshop cast ",count," checks: ","FAILED" if failed else "passed")
	quit(1 if failed else 0)
