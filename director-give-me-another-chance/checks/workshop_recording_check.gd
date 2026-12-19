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
const Workbench=preload("res://workshop/ui/workbench.gd")
const Pack=preload("res://workshop/core/package.gd")
const Frag=preload("res://workshop/core/fragments.gd")
func tap_button(b:Button) -> void:
	var at:=b.get_global_rect().get_center()
	expect(root.get_visible_rect().has_point(at),"offscreen: "+b.text)
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=2
		e.position=at
		e.pressed=down
		root.push_input(e,true)
		await process_frame

func touch_take(ui) -> void:
	await frames(8)
	var narrow:=OS.get_cmdline_user_args().has("--narrow")
	if narrow:
		print("narrow view ",root.get_visible_rect()," editor ",ui.size," save ",ui.save.get_global_rect())
		for control in [ui.title,ui.record,ui.preview,ui.save,ui.status,ui.stage]:
			expect(root.get_visible_rect().encloses(control.get_global_rect()),"outside narrow screen: "+str(control.get_global_rect()))
		if failed: return
	await tap_button(ui.record)
	await frames(5)
	expect(ui.recorder!=null,"tap failed to start recording")
	var actor=ui.stage.body
	var initial:Vector2=actor.controls[0]
	var final:=Vector2(630,155)
	var canvas:Transform2D=ui.stage.stage.get_global_transform_with_canvas()
	var press:=InputEventScreenTouch.new()
	press.position=canvas*initial
	press.index=3
	press.pressed=true
	root.push_input(press,true)
	for i in 24:
		var motion:=InputEventScreenDrag.new()
		motion.index=3
		motion.position=canvas*initial.lerp(final,(i+1)/24.0)
		motion.relative=(canvas*final-canvas*initial)/24.0
		root.push_input(motion,true)
		await physics_frame
	await frames(22)
	expect(actor.held==0,"finger did not pick the intended hand")
	var release:=InputEventScreenTouch.new()
	release.index=3
	release.position=canvas*final
	release.pressed=false
	root.push_input(release,true)
	await frames(22)
	expect(actor.held<0,"hand still held after touch release")
	await tap_button(ui.record)
	expect(ui.recorder==null and not ui.save.disabled,"tap failed to stop and validate recording: "+ui.status.text)
	if narrow:
		root.size=Vector2i(740,420)
		await frames(8)
		expect(not ui.preview.disabled and not ui.save.disabled,"rotation lost the take")
		for control in [ui.title,ui.record,ui.preview,ui.save,ui.status,ui.stage]:
			expect(root.get_visible_rect().encloses(control.get_global_rect()),"outside landscape: "+str(control.get_global_rect()))
	await tap_button(ui.preview)
	await frames(92)
	expect(ui.status.text=="回看完成" and actor.controls[0].y<250,"touch review: "+ui.status.text+" "+str(actor.controls[0]))
	if narrow:
		root.size=Vector2i(360,720)
		await frames(8)
		expect(root.get_visible_rect().encloses(ui.save.get_global_rect()),"save cropped on return to portrait")
		if OS.get_cmdline_user_args().has("--capture"):
			await RenderingServer.frame_post_draw
			var path:=ProjectSettings.globalize_path("user://recording_portrait.png")
			expect(root.get_texture().get_image().save_png(path)==OK,"save portrait image")
			print("PORTRAIT ",path)
	await tap_button(ui.save)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.has("--narrow"):
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(390,760)
	var w:=Workbench.new()
	root.add_child(w)
	await frames(2)
	w._make_asset("recording")
	var ui=w.studio._layer.get_child(0)
	ui.title.text="举手致意"
	if OS.get_cmdline_user_args().has("--touch"):
		await touch_take(ui)
	else:
		ui.record.pressed.emit()
		await frames(5)
		var actor=ui.stage.body
		actor.begin(0,actor.controls[0])
		actor.aim_drag(Vector2(630,155))
		await frames(46)
		actor.finish()
		await frames(22)
		ui.record.pressed.emit()
		expect(not ui.save.disabled,"valid gesture captured")
		ui.preview.pressed.emit()
		await frames(80)
		print("review ",ui.status.text," point ",actor.controls[0])
		expect(ui.status.text=="回看完成" and actor.controls[0].y<250,"studio playback")
		ui.save.pressed.emit()
	await frames(3)
	expect(w.doc.book.assets.size()==1,"save to document")
	if w.doc.book.assets.is_empty(): quit(1);return
	var book:=w.doc.book.duplicate(true)
	w.doc.undo()
	expect(w.doc.book.assets.is_empty(),"undo clip")
	w.queue_free()
	var player:String=book.roles[0].id
	var asset: Dictionary=book.assets[0]
	var act:Dictionary=book.acts[0]
	var first:Dictionary=act.events[0]
	first.effects=[{"kind":"recording","ref":asset.id,"role":player}]
	first.routes=[Schema.route({"kind":"result","role":player,"ref":asset.id,"value":"success"},"@end"),Schema.route({"kind":"result","value":"deviated"},"@fail")]
	var piece:=Frag.capture(book,act.id,[first.id],"问好")
	expect(piece.error=="" and piece.assets.size()==1 and piece.slots.size()==1,"clip travels with result condition")
	var packed:=Pack.pack_book(book)
	expect(packed.error=="",packed.error)
	if packed.error!="": quit(1);return
	var decoded:=Pack.unpack_book(packed.bytes)
	expect(decoded.error=="",decoded.error)
	if decoded.error!="": quit(1);return
	var stage = Stage.instantiate()
	root.add_child(stage)
	var play := ShowDriver.new()
	stage.add_child(play)
	var problem:=play.begin(decoded.book,false)
	expect(problem=="",problem)
	await frames(18)
	expect(not stage.can_pose() and stage.body.held==0,"player leased")
	await frames(75)
	print("show ",play.ensemble.last_status," deviation ",play.ensemble.deviations," point ",stage.body.controls[0])
	expect(play.runner.result=="end" and stage.can_pose() and stage.body.held==-1 and stage.body.controls[0].y<245,"release on natural end")
	play.retry()
	await frames(18)
	play.runner._finish("fail")
	expect(stage.can_pose() and stage.body.held==-1 and play.ensemble.performances.is_empty(),"release mid-drag on cancel")
	var bad=play.book.duplicate(true)
	for row in bad.assets[0].data.rows:
		if row[1]==4: row[2]+=200
	play.book=bad
	play.runner.start(bad)
	await frames(92)
	expect(play.runner.result=="fail" and play.ensemble.deviations.has(player) and play.ensemble.deviations[player].part==0,"first deviation enters branch")
	var npc:=Schema.role("客人","npc")
	book.roles.append(npc)
	act.opening.actors.append(Schema.actor(npc.id,1050))
	first.effects[0].role=npc.id
	first.routes[0].when.role=npc.id
	play.book=book
	play.runner.start(book)
	await frames(18)
	expect(stage.can_pose() and play.ensemble.actors[npc.id].held==0,"npc playback independent of player")
	await frames(75)
	expect(play.runner.result=="end" and play.ensemble.actors[npc.id].held==-1,"npc completion")
	play.stop_audio()
	stage.queue_free()
	# The dummy audio driver runs in real time even at fixed FPS.
	var deadline := Time.get_ticks_msec()+250
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	print("Workshop recording ",count," checks: ","FAILED" if failed else "passed")
	quit(1 if failed else 0)
