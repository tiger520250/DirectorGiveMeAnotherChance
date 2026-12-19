extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const P=preload("res://workshop/core/package.gd")
const O=preload("res://workshop/core/opening.gd")
var checks:=0
var errors:=0
func expect(ok:bool,note:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(note)
func frames(n:int):
	for i in n: await physics_frame
func _initialize(): run.call_deferred()
func run():
	for kind in ["Letter","Ring"]:
		await check_bag(kind)
	print("Workshop satchel: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
func check_bag(kind:String):
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/satchel.json")).book
	var part:Dictionary=book.acts[0]
	var other=O.default_item("Letter","other",850)
	other.owner="lead"
	other.hand=1
	part.opening.props.push_front(other)
	if kind=="Ring":
		book.acts=[part]
		book.assets=[]
		part.opening.props[1].kind="Ring"
		part.events.resize(1)
		part.events[0].routes[0].to="@end"
	var pkg=P.pack_book(book)
	expect(pkg.error=="",kind+" package "+pkg.error)
	if pkg.error!="": return
	var bad=book.duplicate(true)
	bad.acts[0].opening.props[0].owner=""
	bad.acts[0].opening.props[0].bag="lead"
	expect(P.pack_book(bad).error!="","duplicate contents rejected")
	var h=House.instantiate()
	root.add_child(h)
	var issue=h.launch(P.unpack_book(pkg.bytes).book,false)
	if issue!="": push_error(issue);errors+=1;h.queue_free();return
	var p=h.play
	var stage=p.stage
	var body=stage.body
	stage.sound.enabled=false
	var detail=stage.detail
	await frames(15)
	expect(not p.items.note.visible and p.items.note not in stage.props.items and p.items.other.lifted(),"hidden before extraction")
	var start=body.controls[0]
	body.begin(0,start)
	for i in 38:
		var target=stage.hud.bag_clasp()-body.position
		body.aim_drag(start.lerp(target,(i+1)/38.0))
		await physics_frame
	body.finish()
	await frames(4)
	var target=stage.hud.bag_clasp()-body.position
	expect(stage.command_at(target+body.position)=="workshop_bag","clasp "+str([body.controls[0],target,stage.buttons().keys()]))
	stage.pointer.press(1,target)
	stage.pointer.release(1,target,false)
	await frames(6)
	expect(detail.visible and detail.view.kind=="bag","tap opens bag")
	if not detail.visible: h.queue_free();await frames(3);return
	detail.close()
	await frames(4)
	expect(p.runner.event_id=="unpack" and not p.items.note.lifted(),"cancel leaves item packed")
	stage.activate("workshop_bag")
	await frames(12)
	if not detail.visible: errors+=1;push_error("reopen failed");h.queue_free();return
	var view=detail.view
	var center=view.position
	detail.press(2,center+view.glove)
	detail.release(2,center+view.handle(),false)
	expect(view.track.step==2,"placement is not a pull")
	detail.press(2,center+view.glove)
	detail.move(2,center+Vector2(0,50))
	detail.move(2,center+Vector2(0,49.5))
	await frames(5)
	expect(view.track.step==3 and view.track.progress>0 and view.track.progress*140<1,"subpixel flap before fully open")
	detail.release(2,center+Vector2(0,-110),false)
	expect(view.track.step==4,"bag open, contents remain")
	detail.press(2,center+view.glove)
	detail.release(2,center+view.handle(),false)
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var path=ProjectSettings.globalize_path("user://workshop_bag_"+kind+".png")
		expect(root.get_texture().get_image().save_png(path)==OK,"snapshot")
		print("CAP ",path)
	detail.press(2,center+view.glove)
	detail.release(2,center+Vector2(0,-240),false)
	await frames(8)
	expect(p.items.note.lifted() and p.items.note.grips[0]==0 and p.items.other.grips[0]==1,"correct hand and second letter preserved")
	expect(not stage.buttons().has("workshop_bag") and stage.props.items.count(p.items.note)==1,"single item")
	if kind=="Letter":
		expect(detail.visible and detail.item==p.items.note and p.runner.event_id=="read","correct letter and next event "+p.runner.event_id)
		detail.close()
		await frames(3)
		expect(p.runner.event_id=="open","cancel returns to prompt")
		detail.open(p.items.note)
		await frames(4)
		expect(p.runner.event_id=="read" and detail.item==p.items.note,"reopen after cancellation")
	else: expect(not detail.visible and p.runner.finished,"ring returns to stage")
	p.retry()
	await frames(4)
	expect(not p.items.note.visible and p.satchel.bag_track.step==2 and p.items.note not in stage.props.items,"fresh bag on retry")
	h.queue_free()
	await frames(3)
