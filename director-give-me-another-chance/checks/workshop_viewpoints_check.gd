extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Pack=preload("res://workshop/core/package.gd")
var failures:=0
func check(ok:bool,what:String):
	if not ok:
		failures+=1
		push_error(what)
func frames():
	for i in 8: await physics_frame
func _initialize(): call_deferred("run")
func run():
	var b:=S.blank("远景")
	b.roles.append(S.role("远处的演员","npc"))
	var a:=S.act("第一幕",b.roles)
	b.acts=[a]
	b.entry=a.id
	a.opening.pages=3
	a.opening.actors[0].x=500
	a.opening.actors[1].x=3510
	a.opening.actors[1].skin="mime"
	a.events[0].routes=[S.route({"kind":"timeout","seconds":50},"@end")]
	var pkg=Pack.pack_book(b)
	if pkg.error!="": push_error(pkg.error);quit(1);return
	check(pkg.manifest.dependencies.any(func(d):return d.kind=="costume" and d.id=="mime"),"costume included")
	for preview in [true,false]:
		var h=House.instantiate()
		root.add_child(h)
		var error=h.launch(Pack.unpack_book(pkg.bytes).book,preview,"","",{"preferred_skin":1})
		if error!="":push_error(error);quit(1);return
		await frames()
		var p=h.play
		var npc=p.ensemble.actors[b.roles[1].id]
		check(p.stage.body.rig.skin==p.stage.SKINS[1] and npc.rig.skin==p.stage.SKINS[0],"preferred and scripted costume")
		var picker=h.gui.find_child("FollowPerformer",true,false)
		if preview:
			if not picker:push_error("no picker");quit(1);return
			h._pause()
			var positions=[npc.controls.duplicate(),p.stage.body.controls.duplicate()]
			picker.item_selected.emit(2)
			check(p.stage.scroll>2450,"far actor scroll "+str(p.stage.scroll))
			check(npc.controls==positions[0] and p.stage.body.controls==positions[1],"same poses after change")
			picker.item_selected.emit(0)
			check(p.stage.scroll<5,"back to self")
			var selector=h.moves.picker
			selector.select(1)
			selector.item_selected.emit(1)
			var direct=h.gui.find_child("DirectPerformer",true,false)
			check(direct and not direct.disabled,"paused takeover missing")
			if not direct: quit(1); return
			var clock:float=p.runner.elapsed
			direct.pressed.emit()
			await frames()
			check(p.runner.paused and p.runner.elapsed==clock and p.runner.assisted,"takeover moved clock or missed assisted flag")
			check(npc.controls==positions[0] and p.stage.pointer.body==npc and p.stage.scroll>2450,"takeover reset actor or kept wrong camera")
			if OS.get_cmdline_user_args().has("--capture"):
				await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[1])==OK,"capture")
			h._pause()
			check(not h.debug_panel.visible,"automatic inspector obstructed resumed input")
			await frames()
			var start:Vector2=npc.get_global_transform_with_canvas()*npc.controls[0]
			var input=InputEventMouseButton.new()
			input.button_index=MOUSE_BUTTON_LEFT
			input.position=start
			input.pressed=true
			root.push_input(input,true)
			var drag=InputEventMouseMotion.new()
			drag.position=start+Vector2(-65,-100)
			root.push_input(drag,true)
			await frames()
			check(npc.held==0 and p.stage.body.held<0 and npc.controls[0].distance_to(positions[0][0])>10,"screen drag did not reach remote actor: "+str([npc.held,start,npc.controls[0]]))
			input.position=drag.position
			input.pressed=false
			root.push_input(input,true)
			check(npc.held<0 and not p.direct_actor(p.role),"release or unpaused control guard")
			p.stage.detail.open_face()
			check(p.stage.detail.visible,"controlled actor cannot open face editor")
			p.stage.detail.close()
			p.stage.detail.open_mouth()
			check(p.stage.detail.visible and p.stage.detail.view.pose==npc.rig.expression,"voice linked to original role")
			p.accept_noise(p.input_role())
			check(p.moments.any(func(m):return m.kind=="noise" and m.role==b.roles[1].id),"noise not credited to controlled actor")
			p.stage.detail.close()
			h._pause()
			var practice=preload("res://workshop/core/rehearsal.gd")
			var writeback:Dictionary=practice.collect(p,["x","action","face"])
			var changed:Dictionary=practice.merge_into(b,writeback)
			check(writeback.role==b.roles[1].id and changed.error=="","wrong actor in rehearsal receipt")
			if changed.error=="":
				var entries:Array=changed.book.acts[0].opening.actors
				check(entries[0]==a.opening.actors[0] and entries[1].action!="" and entries[1].face!="" and entries[1].x>3000,"takeover wrote lead instead of partner")
			check(p.direct_actor(p.role) and p.stage.pointer.body==p.stage.body and p.stage.scroll<5,"failed to return to lead")
			check(p.direct_actor(b.roles[1].id),"second takeover")
			h._retry()
			await frames()
			check(p.stage.pointer.body==p.stage.body and p.ensemble.manual=="","retry retained a freed actor")
		else:
			p.follow_performer(b.roles[1].id)
			check(not picker and p.stage.scroll<5 and not p.direct_actor(b.roles[1].id),"public view locked")
		h.leave()
		await frames()
	# Audio playback is released asynchronously on headless runs too.
	for i in 24:
		OS.delay_msec(12)
		await process_frame
	print("Workshop viewpoints: ",failures," failures")
	quit(int(failures>0))
