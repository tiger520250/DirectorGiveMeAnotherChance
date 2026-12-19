extends SceneTree
## Launch two processes with -- host and -- guest. Both use real GUI input.
const Stage=preload("res://theatre/theatre.tscn")
var side: String
var actor
var lobby
var deal
var until:int
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await process_frame
func require(test:Callable,label:String):
	until=Time.get_ticks_msec()+9000
	while not test.call():
		if Time.get_ticks_msec()>until:
			push_error(side+" timed out: "+label+" / "+str(deal.phase if deal else actor.room.status)+" / "+(lobby.note.text if lobby and lobby.active else ""))
			quit(1)
			await process_frame
		await process_frame
func click(button:Button):
	await frames(3)
	print(side," click ",button.text," ready=",button.is_visible_in_tree()," rect=",button.get_global_rect())
	button.pressed.connect(func(): print(side," pressed"),CONNECT_ONE_SHOT)
	var p:=button.get_global_transform_with_canvas()*(button.size*0.5)
	var motion:=InputEventMouseMotion.new()
	motion.position=p
	root.push_input(motion,true)
	print("hover: ",root.gui_get_hovered_control()," p=",p," btn=",button)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=p
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		root.push_input(e,true)
	await process_frame
func shot(label:String):
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var path:="user://workshop-"+side+"-"+label+".png"
	if root.get_texture().get_image().save_png(path)!=OK: push_error("capture")
	print(ProjectSettings.globalize_path(path))
func run():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or args[0] not in ["host","guest"]:
		push_error("Launch one process with -- host and a second with -- guest")
		quit(2)
		return
	side=args[0]
	var host:=side=="host"
	actor=Stage.instantiate()
	root.add_child(actor)
	actor.sound.enabled=false
	await frames(55)
	if not host: actor.activate("skin")
	if host: actor.room.host()
	else: actor.room.join("127.0.0.1")
	await require(func(): return actor.room.admitted,"connect")
	lobby=actor.room.workshop
	deal=actor.room.exchange
	await require(func():return actor.room.entrance<=0,"entrance")
	if host:
		actor.activate("workshop")
		await frames(20)
		for row in lobby.body.get_children():
			if row.get_child(0).text.begins_with("镜中致意"):
				await click(row.get_child(1))
				break
	else:
		await require(func():return deal.phase=="offer","invite")
		await frames(16)
		await shot("invite")
		await click(lobby.foot.get_child(-1))
	await require(func():return deal.phase=="ready","ready")
	if not host: await require(func():return deal.cast[0]=="left","host role")
	await click(lobby.body.get_child(1 if host else 2).get_child(-1))
	await require(func():return not deal.cast.has(""),"choose")
	if not host: await require(func():return deal.prepared[0],"host ready")
	await click(lobby.foot.get_child(2))
	await require(func():return deal.can_start(),"consensus")
	if host:
		await frames(4)
		await shot("cast")
		await click(lobby.foot.get_child(-1))
	await require(func():return deal.phase=="playing" and lobby.live.peer_ready,"loaded")
	var stage=lobby.live.play.stage
	stage.sound.enabled=false
	await frames(32)
	var body=stage.body
	var start:Vector2=body.controls[0]
	var target:=Vector2(body.controls[10].x-55,172)
	for i in 27:
		var event:InputEventMouse
		if i==0 or i==26:
			event=InputEventMouseButton.new()
			event.button_index=MOUSE_BUTTON_LEFT
			event.pressed=i==0
		else:
			event=InputEventMouseMotion.new()
			event.button_mask=MOUSE_BUTTON_MASK_LEFT
		event.position=body.get_global_transform_with_canvas()*start.lerp(target,minf(1,i/25.0))
		root.push_input(event,true)
		await physics_frame
	await frames(17)
	if lobby.live.play.task_caption()!=("举手，等同伴跟上" if host else "跟着领舞举手"): push_error("wrong role note")
	await shot("stage")
	var cast=lobby.live.play.ensemble.actors
	if cast.left.rig.skin!=stage.SKINS[0] or cast.right.rig.skin!=stage.SKINS[1]: push_error("costume mismatch")
	await require(func():return lobby.live.run.finished,"ending")
	if lobby.live.run.result!="end": push_error("duet missed")
	print(side," ending: ",lobby.live.run.result)
	if host:
		await frames(18)
		await shot("ending")
		await click(lobby.live.house.toolbar.get_child(0))
	await require(func():return not is_instance_valid(lobby) or not lobby.active and actor.visible and actor.can_process(),"return")
	if not is_instance_valid(lobby) or not actor.room.admitted: push_error("room lost on return")
	await frames(12)
	actor.room.leave(false)
	actor.queue_free()
	await create_timer(0.35).timeout
	print(side," process complete")
	quit()
