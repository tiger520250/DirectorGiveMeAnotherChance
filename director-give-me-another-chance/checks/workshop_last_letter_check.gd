extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const P=preload("res://workshop/core/package.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Speech=preload("res://actors/speech.gd")
var count:=0
var fails:=0
var h
var p
var book:Dictionary
func expect(ok:bool,msg:String):
	count+=1
	if not ok:
		fails+=1
		push_error(msg)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
func until_event(id:String,limit:int):
	for i in limit:
		if p.runner.event_id==id or p.runner.finished: break
		await physics_frame
	expect(p.runner.event_id==id,"expected "+id+", got "+p.runner.event_id+" "+str(p.understudy.reader.waiting))
func speak(id:String):
	var asset=S.find(book.assets,id)
	var line=Speech.new()
	p.prepare_speech(line)
	for word in asset.data.words: expect(line.choose(word),"available: "+word)
	line.choices()
	var before=p.runner.event_id
	p.accept_line(p.role,id,line,p.clues)
	await frames(3)
	expect(before==p.runner.event_id,"selecting bubbles is not speaking")
	line.spoken=line.words.size()
	p.accept_line(p.role,id,line,p.clues)
	await frames(4)
func phrase(words:String):
	for asset in book.assets:
		if asset.name==words and p.runner.event_id in asset.data.events:
			await speak(asset.id)
			return
	expect(false,"unavailable: "+words+" at "+p.runner.event_id)
func run():
	var raw=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/last_letter.json")).book
	var pkg=P.pack_book(raw)
	if pkg.error!="": push_error(pkg.error);quit(1);return
	book=P.unpack_book(pkg.bytes).book
	for scenario in ["handed","caught","missed","paper_boat","confess","light_on"]:
		await visit(scenario)
	print("Workshop last letter: ",count," checks, ",fails," failures")
	quit(int(fails>0))
func visit(scenario:String):
	# 从进屋后开始；开场模拟手中已拿着信。仍然要实际说词、递物、接触肩膀。
	var draft=book.duplicate(true)
	var act=draft.acts[0]
	act.entry="respond"
	act.opening.doors[0].open=true
	act.opening.actors[0].x=1090
	var note=act.opening.props[0]
	note.erase("bag")
	note.owner="lead"
	note.hand=0
	act.events=S.find(draft.acts,draft.entry).events.filter(func(e):return e.id!="unpack")
	# 保持其余事件与角色引用完整。
	for e in act.events:
		for r in e.routes:
			if r.to=="unpack":r.to="respond"
	h=House.instantiate()
	root.add_child(h)
	var issue=h.launch(draft,false,"","",{"role":"lead"})
	expect(issue=="",scenario+": "+issue)
	if issue!="": h.queue_free();return
	p=h.play
	p.stage.sound.enabled=false
	await frames(6)
	var actor=p.stage.body
	var wife=p.ensemble.actors.wife
	var item=p.items.note
	expect(p.ensemble.owner(item)=="lead","start with letter")
	if scenario=="handed":
		await phrase("信给你")
		await until_event("end_handed",690)
		expect(p.ensemble.owner(item)=="wife" and not actor.carrying[0],"actual letter handed over: "+str([item.position,actor.controls[0],wife.controls[0],p.ensemble.jobs]))
	elif scenario in ["caught","missed"]:
		var line=Speech.new()
		p.prepare_speech(line)
		expect(line.choose("他") and not line.choose("不会"),"unread clue locked")
		p.clues.note={"不会":true}
		await phrase("他不会回来了")
		await frames(45)
		expect(p.ensemble.jobs.get("wife",{}).get("state")=="acting" and wife.drop>0,"physical stagger")
		if scenario=="caught":
			var shoulder=wife.to_local(wife.arms[0].global_position)
			var start=actor.controls[1]
			actor.begin(1,start)
			for i in 35:
				actor.aim_drag(start.lerp(shoulder,(i+1)/35.0))
				await physics_frame
				if p.runner.event_id=="end_caught":break
			actor.finish()
			await until_event("end_caught",5)
			expect(not wife.fallen,"partner remains upright")
		else:
			await until_event("end_missed",260)
			await frames(4)
			expect(wife.fallen,"partner fell without active support")
	elif scenario=="paper_boat":
		p.clues.note={"车票":true}
		await phrase("他把返程的车票留给了我")
		await until_event("ask_ticket",165)
		await phrase("只剩一张")
		await until_event("ask_one_seat",165)
		await phrase("把票折成小船")
	elif scenario=="confess":
		await phrase("他还活着")
		await until_event("ask_hope",165)
		await phrase("明早回来")
		await until_event("ask_promise",165)
		await phrase("我说谎了")
	else:
		await phrase("他回来了")
		await until_event("ask_at_door",165)
		await phrase("留盏灯吧")
	expect(p.runner.event_id=="end_"+scenario,scenario+": "+p.runner.event_id)
	if OS.get_cmdline_user_args().has("--capture") and scenario=="handed":
		await frames(31)
		await RenderingServer.frame_post_draw
		var path=ProjectSettings.globalize_path("user://workshop_last_letter.png")
		expect(root.get_texture().get_image().save_png(path)==OK,"capture")
		print("CAP ",path)
	p.runner.advance(3.6,[])
	expect(p.runner.finished and p.runner.result=="end","normal ending: "+scenario)
	h.queue_free()
	await frames(4)
