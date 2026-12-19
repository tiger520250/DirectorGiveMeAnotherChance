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
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/satchel.json")).book
	var part:Dictionary=book.acts[0]
	var guest:=S.role("代收人","npc")
	book.roles.append(guest)
	part.opening.actors.append(S.actor(guest.id,925))
	part.opening.actors[0].x=440
	part.opening.props[0].bag=guest.id
	var other:=O.default_item("Letter","other",440)
	other.owner="lead"
	other.hand=0
	part.opening.props.push_front(other)
	var cup:=O.default_item("Cup","water",1120)
	part.opening.props.append(cup)
	var scene:=S.event(part.scenes[0].id,"轮流取信")
	scene.routes=[S.route({"kind":"bag","ref":"note","role":guest.id,"value":"completed"},"wait")]
	var wait:=S.event(scene.scene,"读来信")
	wait.id="wait"
	wait.routes=[S.route({"kind":"take_prop","ref":"water","role":guest.id},"@end")]
	part.entry=scene.id
	part.events=[scene,wait]
	book.acts=[part]
	var h=House.instantiate()
	root.add_child(h)
	var problem:String=h.launch(book,true)
	if problem!="": push_error(problem);quit(1);return
	var p=h.play
	var stage=p.stage
	stage.sound.enabled=false
	var detail=stage.detail
	await frames(10)
	h._pause()
	expect(p.direct_actor(guest.id),"cannot direct NPC")
	h._pause()
	var body=p.ensemble.actors[guest.id]
	expect(p.satchel.key=="note" and p.items.other.lifted(),"wrong satchel or initial grip")
	await bag(p,body,detail,h,stage,guest.id)
	if is_instance_valid(h): h.queue_free()
	await frames(4)
	await test_door()
	for i in 22:
		OS.delay_msec(12)
		await process_frame
	print("Workshop directed props: ",checks," checks, ",errors," failures")
	quit(int(errors>0))

func bag(p,body,detail,h,stage,who:String):
	var start=body.controls[0]
	body.begin(0,start)
	for i in 38:
		var target=stage.hud.bag_clasp()-stage.body.position
		body.aim_drag(start.lerp(target,(i+1)/38.0))
		await physics_frame
	body.finish()
	await frames(4)
	var target=stage.hud.bag_clasp()-stage.body.position
	expect(stage.command_at(target+stage.body.position)=="workshop_bag","clasp "+str([body.controls[0],target,stage.buttons().keys()]))
	stage.pointer.press(1,target)
	stage.pointer.release(1,target,false)
	await frames(6)
	expect(detail.visible and detail.view.kind=="bag","tap opens bag")
	if not detail.visible: h.queue_free();await frames(3);return
	detail.close()
	await frames(4)
	expect(not p.items.note.lifted(),"cancel leaves item packed")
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
	detail.release(2,center+Vector2(0,-110),false)
	expect(view.track.step==4,"bag open, contents remain")
	detail.press(2,center+view.glove)
	detail.release(2,center+view.handle(),false)
	detail.press(2,center+view.glove)
	detail.release(2,center+Vector2(0,-240),false)
	await frames(8)
	expect(detail.visible and detail.item==p.items.note and detail.view.reader_id==who,"lost controlled reader or letter")
	expect(p.ensemble.owner(p.items.note)==who and p.items.other.grips==[0] and p.runner.event_id=="wait","extraction did not keep actor ID")
	expect(body.reading_memory.has(p.items.note) and not stage.body.reading_memory.has(p.items.note),"reader memory leaked to lead")
	detail.close()
	await frames(5)
	stage.activate("inspect_"+str(p.items.note.name))
	await frames(5)
	expect(detail.visible and detail.item==p.items.note,"reopen failed")
	detail.close()
	h._pause()
	expect(p.direct_actor(p.role) and p.satchel.key=="" and p.ensemble.owner(p.items.note)==who,"switch lost grip or exposed other bag")
	expect(p.direct_actor(who),"cannot regain control")
	h._pause()
	stage.activate("drop_"+str(p.items.note.name))
	expect(not body.carrying[0] and stage.body.carrying[0] and p.ensemble.owner(p.items.note)=="","drop affected wrong actor")
	await frames(12)
	p.items.water.position=body.controls[1]
	stage.pointer.press(4,body.controls[1])
	stage.pointer.release(4,body.controls[1])
	var buttons:Dictionary=stage.buttons()
	expect(buttons.has("take"),"no hand action: "+str(buttons.keys()))
	if not buttons.has("take"): return
	var tap:Vector2=buttons.take.get_center()-stage.body.position
	expect(tap.distance_to(body.controls[1])<170 and tap.distance_to(stage.body.controls[1])>180,"button anchored on wrong hand")
	if OS.get_cmdline_user_args().has("--capture"):
		stage.hud.queue_redraw()
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[1])==OK,"hand action capture")
	stage.pointer.press(4,tap)
	stage.pointer.release(4,tap)
	await frames(5)
	expect(p.runner.result=="end" and p.ensemble.owner(p.items.water)==who and p.items.other.lifted(),"tap did not credit selected performer")

func test_door():
	var b:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/doorstep.json")).book
	var part:Dictionary=b.acts[0]
	var visitor:=S.role("来客","npc")
	b.roles.append(visitor)
	part.opening.actors.append(S.actor(visitor.id,part.opening.actors[0].x))
	part.opening.actors[0].x=265
	part.opening.doors[0].personal=true
	part.events[0].routes=[S.route({"kind":"door","value":"completed","ref":part.opening.doors[0].id,"role":visitor.id},"@end")]
	var house=House.instantiate()
	root.add_child(house)
	var issue=house.launch(b,true)
	if issue!="": push_error(issue);errors+=1;house.queue_free();return
	var p=house.play
	var stage=p.stage
	stage.sound.enabled=false
	await frames(5)
	house._pause()
	expect(p.direct_actor(visitor.id),"take door actor")
	house._pause()
	var body=p.ensemble.actors[visitor.id]
	var door=stage.get_node("Door")
	var d=stage.detail
	await frames(20)
	expect(door.visible and is_finite(body.wall.x) and door.swing==0,"initial gate")
	var target=door.KNOCKER+door.position-stage.body.position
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
	if not d.visible: push_error("entry not opened");errors+=1;house.queue_free();return
	expect(d.view.kind=="door" and d.view.track==p.entry.door_track,"same glove view")
	d.close()
	await frames(6)
	expect(p.runner.event_id=="knock" and not p.entry.reached,"cancel must not open door")
	stage.activate(cmd)
	await frames(14)
	if not d.visible: push_error("cannot reopen");errors+=1;house.queue_free();return
	var view=d.view
	var center=view.position
	d.press(2,center+view.glove)
	d.move(2,center+view.handle())
	d.release(2,center+view.glove,false)
	expect(view.track.step==0 and not view.held,"place then grip")
	d.press(2,center+view.glove)
	d.move(2,center+Vector2(130,68))
	expect(view.track.step==1,"depressed knocker")
	d.move(2,center+Vector2(316,68))
	d.release(2,center+Vector2(316,68),false)
	await frames(4)
	expect(p.runner.result=="end" and not d.visible and p.entry.has_pass(visitor.id) and not p.entry.has_pass(p.role),"personal door credited wrong performer")
	house.queue_free()
