extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Package=preload("res://workshop/core/package.gd")
const W=preload("res://workshop/ui/workbench.gd")
var checks:=0
var errors:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
func run():
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/doorstep.json")).book
	var pkg=Package.pack_book(book)
	expect(pkg.error=="","package: "+pkg.error)
	if pkg.error!="": quit(1);return
	book=Package.unpack_book(pkg.bytes).book
	var house=House.instantiate()
	root.add_child(house)
	var issue=house.launch(book,false)
	if issue!="": push_error(issue);quit(1);return
	var p=house.play
	var stage=p.stage
	stage.sound.enabled=false
	var body=stage.body
	var door=stage.get_node("Door")
	var d=stage.detail
	await frames(20)
	expect(door.visible and is_finite(body.wall.x) and door.swing==0,"initial gate")
	var target=door.KNOCKER+door.position-body.position
	var start=body.controls[1]
	body.begin(1,start)
	for i in 32:
		body.aim_drag(start.lerp(target,(i+1)/32.0))
		await physics_frame
	body.finish()
	await frames(5)
	var cmd=stage.command_at(door.position+door.KNOCKER)
	expect(cmd=="workshop_door","door prompt "+str([cmd,body.controls[1],target,stage.buttons().keys()]))
	stage.pointer.press(1,target)
	stage.pointer.release(1,target,false)
	await frames(6)
	if not d.visible: push_error("entry not opened");quit(1);return
	expect(d.view.kind=="door" and d.view.track==p.entry.door_track,"same glove view")
	d.close()
	await frames(6)
	expect(p.runner.event_id=="knock" and not p.entry.reached,"cancel must not open door")
	stage.activate(cmd)
	await frames(14)
	if not d.visible: push_error("cannot reopen");quit(1);return
	var view=d.view
	var center=view.position
	d.press(2,center+view.glove)
	d.move(2,center+view.handle())
	d.release(2,center+view.glove,false)
	expect(view.track.step==0 and not view.held,"place then grip")
	d.press(2,center+view.glove)
	d.move(2,center+Vector2(130,68))
	expect(view.track.step==1,"depressed knocker")
	# 真正渲染极小门缝，而不是同帧从关门跳到全开。
	d.move(2,center+Vector2(131,68))
	await frames(5)
	expect(view.track.step==1 and view.track.progress>0 and view.track.progress*186*0.18<1,"subpixel door shadow before full slide")
	d.move(2,center+Vector2(316,68))
	d.release(2,center+Vector2(316,68),false)
	await frames(4)
	expect(not d.visible and p.runner.event_id=="walk" and p.entry.reached,"opens only after push "+str([d.visible,p.runner.event_id,p.entry.door_track.step]))
	expect(is_finite(body.wall.x),"wall waits for door animation")
	await frames(52)
	expect(door.swing==1 and is_inf(body.wall.x) and not p.runner.finished,"must walk through independently")
	expect(not stage.buttons().has("workshop_door") and stage.show_run.state=="","no legacy plot")
	body.translate_pose(336)
	await frames(20)
	expect(p.runner.finished and p.runner.result=="end","walk into area: "+str(body.controls[body.HIP]))
	p.retry()
	await frames(6)
	expect(not p.entry.reached and door.swing==0 and is_finite(body.wall.x),"fresh gate after retry")
	house.queue_free()
	await frames(3)
	var ui=W.new()
	root.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.doc.commit(book)
	await frames(3)
	ui._switch_view(true)
	ui._choose_object("front")
	await frames(4)
	expect(ui.layout_view._boxes.has("front"),"door appears on editor canvas")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var path=ProjectSettings.globalize_path("user://workshop_gate.png")
		expect(root.get_texture().get_image().save_png(path)==OK,"snapshot")
		print("CAP ",path)
		var opened=book.duplicate(true)
		opened.acts[0].opening.doors[0].open=true
		ui.doc.commit(opened)
		await frames(4)
		await RenderingServer.frame_post_draw
		var open_path=ProjectSettings.globalize_path("user://workshop_gate_open.png")
		expect(root.get_texture().get_image().save_png(open_path)==OK,"open snapshot")
		print("CAP ",open_path)
	ui.queue_free()
	await frames(3)
	print("Workshop entry: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
