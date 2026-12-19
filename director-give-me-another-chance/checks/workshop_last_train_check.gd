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
func run():
	var raw=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/last_train.json")).book
	var pkg=P.pack_book(raw)
	if pkg.error!="": push_error(pkg.error);quit(1);return
	book=P.unpack_book(pkg.bytes).book
	for scenario in ["traveler","lead","interrupted","late"]:
		var role:String="lead" if scenario!="traveler" else "traveler"
		h=House.instantiate()
		root.add_child(h)
		var issue=h.launch(book,false,"","",{"role":role})
		if issue!="": push_error(issue);quit(1);return
		p=h.play
		p.stage.sound.enabled=false
		await frames(8)
		expect(p.understudy.slots.size()==1 and role not in p.understudy.slots,"one substitute")
		if role=="traveler":
			await until_event("visitor",270)
			await until_event("ask",320)
			await speak("ask_now")
			await until_event("read",360)
			expect(not p.stage.detail.visible and p.clues.is_empty(),"no guest knowledge")
			await until_event("decide",780)
			expect(p.understudy.voice.memories.lead.get("note",{}).has("车站"),"substitute unlocked warning")
			await speak("leave_now")
			await until_event("go",8)
		else:
			await until_event("welcome",270)
			if scenario=="late":
				p.runner.advance(40.1,[])
				await until_event("late",5)
				await frames(255)
				expect(p.runner.result=="end","late ending")
				h.queue_free()
				await frames(4)
				continue
			await early_letter(scenario=="interrupted")
			p.stage.body.translate_pose(265)
			await until_event("ask",40)
			if scenario=="interrupted":
				await until_event("open",250)
				await frames(6)
				expect(p.runner.event_id=="open" and p.task_caption().contains("打开") and p.clues.is_empty(),"a cancelled preview is not an active reading session")
				await finish_letter(false)
			await until_event("warn_now",250)
			await speak("warn")
			await until_event("stay",165)
		await frames(255)
		expect(p.runner.result=="end",role+" finale: "+p.runner.event_id)
		h.queue_free()
		await frames(4)
	print("Workshop last train: ",count," checks, ",fails," failures")
	quit(1 if fails else 0)
func early_letter(interrupt:bool):
	var stage=p.stage
	var body=stage.body
	var start=body.controls[0]
	body.begin(0,start)
	for i in 38:
		body.aim_drag(start.lerp(stage.hud.bag_clasp()-body.position,(i+1)/38.0))
		await physics_frame
	body.finish()
	await frames(5)
	stage.activate("workshop_bag")
	await frames(10)
	var d=stage.detail
	if not d.visible: expect(false,"bag accessible");return
	var v=d.view
	var c=v.position
	d.press(2,c+v.glove)
	d.release(2,c+v.handle(),false)
	d.press(2,c+v.glove)
	d.move(2,c+Vector2(0,50))
	d.release(2,c+Vector2(0,-110),false)
	d.press(2,c+v.glove)
	d.release(2,c+v.handle(),false)
	d.press(2,c+v.glove)
	d.release(2,c+Vector2(0,-240),false)
	await frames(12)
	if not d.visible or d.item!=p.items.note: expect(false,"automatic letter");return
	d.close()
	await frames(5)
	if not interrupt: await finish_letter(true)
func finish_letter(early:bool):
	var d=p.stage.detail
	d.open(p.items.note)
	await frames(12)
	var v=d.view
	for point in [Vector2(280,-133),Vector2(0,-196),Vector2(224,205)]:
		v.press(v.glove)
		v.move(v.handle())
		v.cancel()
		v.press(v.glove)
		v.move(point)
		v.cancel()
		await frames(2)
	expect(p.items.note.step()==3,"unfolded")
	for i in v.rows.size():
		v.move_eye(v.cell(i,0))
		v.move_eye(v.cell(i,v.rows[i].length()-1))
	await frames(90)
	expect(p.clues.get("note",{}).has("车站") and not d.visible and p.runner.event_id==("welcome" if early else "warn_now"),"read before or after entry: "+p.runner.event_id)
