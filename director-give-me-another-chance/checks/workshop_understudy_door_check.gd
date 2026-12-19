extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
var count:=0
var fails:=0
func expect(ok:bool,why:String):
	count+=1
	if not ok:
		fails+=1
		push_error(why)
func _initialize(): run.call_deferred()
func frames(n:int):
	for f in n: await physics_frame
func run():
	for mode in ["outside","inside","timeout","blocked","first"]: await visit(mode)
	print("Workshop substitute door: ",count," checks, ",fails," failures")
	quit(1 if fails else 0)
func visit(mode:String):
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/doorstep.json")).book
	var act=book.acts[0]
	var reverse:=mode=="inside"
	book.roles[0].substitute=true
	book.roles.append({"id":"witness","name":"同伴","control":"player","substitute":false})
	book.max_players=2
	book.mode="coop"
	act.opening.actors[0].x=1200 if reverse else 620
	act.opening.actors.append(S.actor("witness",610 if reverse else 1210))
	if reverse: act.opening.areas[0].x=650
	if mode=="timeout":
		act.opening.actors[0].x=823
		act.events[0].seconds=0.8
		act.events[0].routes.append(S.route({"kind":"timeout"},"@fail"))
	if mode=="blocked": act.entry="walk"
	if mode=="first":
		act.opening.actors[0].x=823
		act.opening.actors[1].x=1124
		act.events[0].routes.append(S.route({"kind":"door","role":"witness","ref":"front","value":"completed"},"@end"))
	var diagnostic=preload("res://workshop/core/diagnostics.gd").new()
	var report=diagnostic.scan(book)
	expect(diagnostic.errors==0,"valid two-sided opening: "+str(report))
	if mode=="outside":
		var package=preload("res://workshop/core/package.gd")
		var pkg=package.pack_book(book)
		expect(pkg.error=="" and package.unpack_book(pkg.bytes).book.acts[0].opening.actors[1].x==1210,"keep inside placement through sharing")
		var bad=book.duplicate(true)
		bad.acts[0].opening.actors[1].x=974
		diagnostic.scan(bad)
		expect(diagnostic.errors>0,"reject spawning inside the door")
	var h=House.instantiate()
	root.add_child(h)
	var issue=h.launch(book,false,"","",{"role":"witness"})
	expect(issue=="","launch: "+issue)
	if issue!="": h.queue_free();return
	var p=h.play
	p.stage.sound.enabled=false
	var actor=p.ensemble.actors.guest
	var player=p.stage.body
	var door=p.stage.get_node("Door")
	var edge:float=949+door.CENTER_OFFSET
	await frames(6)
	expect(actor.wall.from_right==reverse and player.wall.from_right!=reverse,"actors keep opening sides")
	expect(absf(player.controls[10].x-act.opening.actors[1].x)<12,"witness stays in place")
	if mode=="first":
		var point:Vector2=player.controls[0]
		player.begin(0,point)
		for n in 22:
			player.aim_drag(point.lerp(Vector2(899,462),(n+1)/22.0))
			await physics_frame
		player.finish()
		await frames(5)
		expect(player.controls[0].x>=edge-1 and p.entry.available(),"right-side hand blocked at door but can reach ring")
		p.stage.activate("workshop_door")
		await frames(8)
		var d=p.stage.detail
		expect(d.visible and p.understudy.doors.has("guest"),"both actors at ring")
		if d.visible:
			var v=d.view
			var c=v.position
			d.press(2,c+v.glove)
			d.release(2,c+v.handle(),false)
			d.press(2,c+v.glove)
			d.move(2,c+Vector2(130,68))
			d.release(2,c+Vector2(316,68),false)
		await frames(80)
		expect(p.runner.result=="end" and p.entry.reached and p.understudy.doors.is_empty() and not d.visible,"only witness completion wins")
		h.queue_free()
		await frames(4)
		return
	var touched:=false
	var pressed:=false
	var leak:=false
	var slide:=false
	var crossed:=false
	var seen:=[]
	var gate_early:=false
	for f in 630:
		if p.runner.finished: break
		if p.stage.detail.visible: leak=true
		if door.swing<0.7:
			if is_inf(actor.wall.x) or is_inf(player.wall.x): gate_early=true
			if (actor.controls[10].x>edge)!=reverse: crossed=true
		if p.entry.reached and door.swing>0 and door.swing<0.7: slide=true
		if p.understudy.doors.has("guest"):
			var task=p.understudy.doors.guest
			if task.phase not in seen: seen.append(task.phase)
			if task.phase=="place" and actor.controls[task.hand].distance_to(Vector2(949,462))<=55: touched=true
			if task.track.step==1 and not p.entry.reached and task.view.attached:
				if not pressed and mode=="outside" and OS.get_cmdline_user_args().has("--capture"):
					await RenderingServer.frame_post_draw
					var path=ProjectSettings.globalize_path("user://workshop_substitute_door.png")
					expect(root.get_texture().get_image().save_png(path)==OK,"snapshot")
					print("CAP ",path)
				pressed=true
		if mode=="blocked" and f>180: break
		await physics_frame
	print(mode," ",seen," ",p.runner.event_id," ",actor.controls[10]," ",actor.controls[0]," ",actor.controls[1]," ",actor.feet," ",p.entry.reached)
	expect(not crossed and not gate_early and not leak,mode+": no bypass or player popup")
	if mode=="blocked":
		expect(not p.runner.finished and not p.entry.reached and seen.is_empty(),"area alone never opens gate")
	elif mode=="timeout":
		expect(touched and p.runner.result=="fail" and not p.entry.reached,"interrupt active gesture")
	else:
		expect(touched and pressed and slide,mode+": physical contact before handle and swing")
		expect(p.runner.result=="end" and p.entry.reached and is_inf(actor.wall.x) and is_inf(player.wall.x),mode+": walk through after swing")
	expect(p.understudy.doors.is_empty(),"cleanup")
	h.queue_free()
	await frames(4)
