extends "res://checks/workshop_journey_check.gd"
const PlayScene=preload("res://workshop/runtime/playhouse.tscn")
const Package=preload("res://workshop/core/package.gd")

func run():
	for which in ["last_letter","proposal"]:
		var draft=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/"+which+".json")).book
		var packed=Package.pack_book(draft)
		expect(packed.error=="",which+" pack: "+packed.error)
		if packed.error!="": continue
		var book=Package.unpack_book(packed.bytes).book
		for event in ["knock","respond" if which=="last_letter" else "question"]:
			await visit(book,event,"noise")
			if event!="knock": await visit(book,event,"aside")
	print("Workshop speech routes: ",checks," checks, ",errors," failures")
	quit(int(errors>0))

func visit(book:Dictionary,event:String,branch:String):
	var h=PlayScene.instantiate()
	root.add_child(h)
	var issue:String=h.launch(book,true,book.entry,event,{"role":"lead"})
	expect(issue.is_empty(),"preview: "+issue)
	if not issue.is_empty(): h.queue_free();return
	var p=h.play
	stage=p.stage
	detail=stage.detail
	pointer=stage.pointer
	await wait_frames(26)
	stage.activate("talk")
	await wait_frames(24)
	expect(detail.visible,"open speech at "+event)
	if not detail.visible: h.leave();return
	if branch=="noise":
		await pull(-1)
	else:
		var words=S.find(book.assets,"improvise").data.words
		for word in words: await tap(word)
		expect(p.runner.event_id==event,"choosing does not speak")
		for i in words.size():
			if i+1==words.size(): expect(p.runner.event_id==event,"not yet spoken final word")
			if not detail.visible: expect(false,"closed before the final word");break
			await pull(detail.view.required_lip())
	await wait_frames(24)
	var wanted="porch_noise" if event=="knock" else "end_"+branch
	expect(p.runner.event_id==wanted,book.title+" "+event+" → "+p.runner.event_id+" expected "+wanted)
	expect(not detail.visible,"speech closes when changing events")
	if event!="knock":
		await wait_frames(230)
		expect(p.runner.finished and p.runner.result=="end","ending "+wanted)
	h.leave()
	await wait_frames(6)
