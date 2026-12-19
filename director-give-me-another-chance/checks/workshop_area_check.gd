extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const F=preload("res://workshop/core/fragments.gd")
const D=preload("res://workshop/core/diagnostics.gd")
const P=preload("res://workshop/core/package.gd")
const R=preload("res://workshop/runtime/runner.gd")
const W=preload("res://workshop/ui/workbench.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Areas=preload("res://workshop/core/areas.gd")
var count:=0
var errors:=0
func expect(ok:bool,label:String):
	count+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func run():
	var b:=S.blank("进站")
	var part:Dictionary=b.acts[0]
	var event:Dictionary=part.events[0]
	var key:String=b.roles[0].id
	var area:={"id":"spot","name":"站台","part":"hips","x":750,"y":456,"w":120,"h":130}
	part.opening.actors[0].x=750
	part.opening.areas=[area]
	event.routes=[S.route({"kind":"area","role":key,"ref":"spot","seconds":0.4},"@end")]
	var pkg=P.pack_book(b)
	expect(pkg.error=="","pack area: "+pkg.error)
	if pkg.error!="": quit(1);return
	var copy=P.unpack_book(pkg.bytes).book
	expect(copy.acts[0].opening.areas[0].name=="站台","area preserved")
	var clip=F.capture(b,part.id,[event.id],"进站")
	expect(clip.error=="" and clip.slots.has("area:spot"),"area slot")
	var dest:=S.blank()
	var a:Dictionary=dest.acts[0]
	var other=area.duplicate()
	other.id="lobby"
	a.opening.areas=[other]
	var bindings={"role:"+key:dest.roles[0].id}
	var missing=F.place(dest,a.id,a.scenes[0].id,clip,bindings)
	expect(missing.get("slot")=="area:spot","prompt to rebind area")
	bindings["area:spot"]="lobby"
	var placed=F.place(dest,a.id,a.scenes[0].id,clip,bindings)
	expect(placed.error=="" and S.find(placed.book.acts[0].events,placed.entry).routes[0].when.ref=="lobby","rebind area: "+placed.error)
	copy.acts[0].opening.areas=[]
	var rows=D.new().scan(copy)
	expect(rows.any(func(r): return r.event==event.id and r.text.contains("区域")),"missing area points to event")
	for field in ["x","w","h"]:
		var bad=area.duplicate()
		bad[field]=-1
		copy.acts[0].opening.areas=[bad]
		expect(P.pack_book(copy).error!="","bad bounds "+field)
	var r=R.new(false)
	r.start(b)
	var seen=[{"kind":"area","role":key,"ref":"spot"}]
	r.advance(0.25,seen)
	r.advance(0.1,[])
	r.advance(0.3,seen)
	expect(not r.finished,"leaving the region restarts dwell")
	r.advance(0.1,seen)
	expect(r.finished,"continuous dwell")
	var house=House.instantiate()
	root.add_child(house)
	var error=house.launch(b,false)
	if error!="": push_error(error);quit(1);return
	var play=house.play
	play.stage.sound.enabled=false
	for i in 5: await physics_frame
	var body=play.stage.body
	expect(not play.runner.finished and Areas.contains(area,body),"body inside area")
	for selector in ["hand","head","foot"]:
		var probe=area.duplicate()
		probe.part=selector
		expect(not Areas.contains(probe,body),"hip does not count as "+selector)
		var pos:Vector2=body.controls[{"hand":0,"foot":Areas.BODY.FOOT,"head":Areas.BODY.HEAD}[selector]]
		probe.x=pos.x
		probe.y=pos.y
		expect(Areas.contains(probe,body),"real "+selector)
	for i in 30: await physics_frame
	expect(play.runner.finished and play.runner.result=="end","actual stage reaches end")
	house.queue_free()
	await process_frame
	await walk_test()
	await edit_test()
	print("Workshop area: ",count," checks, ",errors," failures")
	quit(1 if errors else 0)

func walk_test():
	var b:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	var part:Dictionary=b.acts[0]
	var first:Dictionary=part.events[0]
	var target:={"id":"station","name":"站台","part":"hips","x":700,"y":440,"w":130,"h":300}
	part.opening.areas=[target]
	for entry in part.opening.actors: entry.x=1100 if entry.role=="right" else 450
	first.routes=[S.route({"kind":"area","role":"right","ref":"station","seconds":0.6},"@end")]
	var h=House.instantiate()
	root.add_child(h)
	var problem=h.launch(b,false,"","",{"role":"left"})
	if problem!="": push_error(problem);quit(1);return
	h.play.stage.sound.enabled=false
	var npc=h.play.ensemble.actors.right
	var start:float=npc.controls[Areas.BODY.HIP].x
	for f in 20: await physics_frame
	expect(start>1000 and not h.play.runner.finished and npc.controls[Areas.BODY.HIP].x>800,"walk in steps")
	for f in 560:
		if h.play.runner.finished: break
		await physics_frame
	expect(h.play.runner.finished and Areas.contains(target,npc),"substitute walks into zone: "+str(npc.controls[Areas.BODY.HIP]))
	h.queue_free()
	await process_frame

func edit_test():
	var ui=W.new()
	root.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.doc.commit(S.blank("区域试排"))
	await process_frame
	ui._switch_view(true)
	var found:=false
	for button in ui.props.find_children("*","Button",true,false):
		if button.text=="＋ 判定区域":
			button.pressed.emit()
			found=true
			break
	if not found:
		expect(false,"missing add area button")
		ui.queue_free()
		return
	await process_frame
	await process_frame
	var zone=ui.doc.book.acts[0].opening.areas[0].duplicate()
	var canvas=ui.layout_view
	await process_frame
	await process_frame
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var path=ProjectSettings.globalize_path("user://workshop_area.png")
		expect(root.get_texture().get_image().save_png(path)==OK,"save layout")
		print("CAP ",path)
	if not canvas._boxes.has(zone.id):
		expect(false,"area missing from visual floorplan: "+str([canvas.visible,canvas.is_visible_in_tree(),canvas.size]))
	else:
		var touch:=InputEventScreenTouch.new()
		touch.position=canvas.origin()+Vector2(zone.x,zone.y)*canvas.fit()
		touch.pressed=true
		canvas._gui_input(touch)
		var move:=InputEventScreenDrag.new()
		move.position=touch.position+Vector2(120,0)*canvas.fit()
		canvas._gui_input(move)
		touch.position=move.position
		touch.pressed=false
		canvas._gui_input(touch)
		await process_frame
		expect(ui.doc.book.acts[0].opening.areas[0].x==zone.x+120,"drag by touch")
		ui.doc.undo()
		await process_frame
		expect(ui.doc.book.acts[0].opening.areas[0].x==zone.x,"undo touch move")
	ui.queue_free()
	await process_frame
