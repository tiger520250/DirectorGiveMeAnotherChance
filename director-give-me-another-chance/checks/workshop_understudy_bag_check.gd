extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const O=preload("res://workshop/core/opening.gd")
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
	for kind in ["Ring","Letter","Timeout","Other"]: await check_actor(kind)
	print("Workshop substitute satchel: ",count," checks, ",fails," failures")
	quit(1 if fails else 0)
func check_actor(kind:String):
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/satchel.json")).book
	book.max_players=2
	book.mode="coop"
	book.roles[0].substitute=true
	book.roles.append({"id":"partner","name":"同伴","control":"player","substitute":false})
	for act in book.acts:
		act.opening.actors.append(S.actor("partner",1060))
	var first=book.acts[0]
	if kind=="Timeout":
		first.events[0].seconds=0.65
		first.events[0].routes.append(S.route({"kind":"timeout"},"@fail"))
	elif kind=="Other":
		first.events[0].routes[0].when={"kind":"fall","role":"partner"}
	if kind=="Ring":
		first.opening.props[0].kind="Ring"
		first.events.resize(1)
		first.events[0].routes[0].to="@end"
		book.acts.resize(1)
		book.assets=[]
		for i in 2:
			var cup=O.default_item("Cup","cup"+str(i),660)
			cup.owner="lead"
			cup.hand=i
			first.opening.props.append(cup)
	var h=House.instantiate()
	root.add_child(h)
	var problem=h.launch(book,false,"","",{"role":"partner"})
	if problem!="": push_error(problem);fails+=1;h.queue_free();return
	var p=h.play
	p.stage.sound.enabled=false
	await frames(12)
	expect(p.understudy.slots==["lead"] and p.satchel.key=="","only substitute carries bag")
	if kind in ["Timeout","Other"]:
		var started:=false
		for f in 165:
			if p.understudy.pockets.has("lead") and p.understudy.pockets.lead.phase=="bag": started=true
			await physics_frame
		expect(started==(kind=="Timeout"),kind+": actor acts only on own direction")
		expect(p.runner.finished==(kind=="Timeout"),kind+": correct outcome")
		expect(p.understudy.pockets.is_empty() and p.satchel.packed.get("note")=="lead" and not p.items.note.visible,kind+": no leftover gesture or unrequested unpack")
		h.queue_free()
		await frames(5)
		return
	if kind=="Ring":
		await frames(90)
		expect(not p.items.note.visible and p.runner.event_id=="unpack" and p.ensemble.owner(p.items.cup0)=="lead" and p.ensemble.owner(p.items.cup1)=="lead","no free hands, keep both cups")
		p.ensemble.release(p.items.cup0)
	else:
		for f in 100:
			if p.understudy.pockets.has("lead") and p.understudy.pockets.lead.phase=="bag": break
			await physics_frame
		expect(p.understudy.pockets.has("lead") and p.understudy.pockets.lead.phase=="bag","physical clasp contact")
		expect(p.task_caption()=="报信人　正在打开挎包","watcher is not asked to open another actor's bag")
		var custom=first.events[0].duplicate(true)
		custom.role_prompts={"partner":"在车站等他"}
		expect(p.actor_note(custom,"partner")=="在车站等他" and p.actor_note(custom,"lead")=="","keep author instructions private")
		if OS.get_cmdline_user_args().has("--capture"):
			await frames(25)
			await RenderingServer.frame_post_draw
			var path=ProjectSettings.globalize_path("user://workshop_substitute_satchel.png")
			expect(root.get_texture().get_image().save_png(path)==OK,"snapshot")
			print("CAP ",path)
		var old=p.understudy.pockets.lead
		p.retry()
		await frames(4)
		expect(not is_instance_valid(old) and not p.items.note.visible,"retry destroys old gestures")
	var visited:=[]
	var leaked:=false
	for f in 960:
		if not p.runner.event_id in visited: visited.append(p.runner.event_id)
		if p.stage.detail.visible or not p.stage.body.reading_memory.is_empty() or not p.clues.is_empty(): leaked=true
		if p.runner.finished or p.runner.act_id=="reply": break
		await physics_frame
	if p.understudy.pockets.has("lead"):
		var task=p.understudy.pockets.lead
		print("DEBUG ",kind," ",visited," ",task.phase," ",task.waiting," ",task.bag_track.step," ",task.hand," ",p.ensemble.actors.lead.controls," ",task.view.glove if task.view else null)
	expect(not leaked,"player camera and reading memory untouched")
	if kind=="Ring":
		expect(p.runner.finished and p.ensemble.owner(p.items.note)=="lead" and p.items.note.guest_hand==0,"ring goes into freed hand")
		expect(p.ensemble.owner(p.items.cup1)=="lead","do not replace other cup")
	else:
		expect("open" in visited and "read" in visited and p.runner.act_id=="reply","bag to private reading: "+str(visited))
		expect(not p.understudy.voice.memories.lead.is_empty(),"only the reader keeps clues")
		await frames(250)
		expect(p.runner.event_id=="stopped","speaks using own memory: "+p.runner.event_id)
	h.queue_free()
	await frames(5)
