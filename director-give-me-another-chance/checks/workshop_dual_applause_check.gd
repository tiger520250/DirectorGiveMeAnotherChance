extends "res://checks/workshop_applause_check.gd"
## Exercise the actual published lesson, including the partner's independent response.
func run():
	var a=Stage.instantiate()
	var b=Stage.instantiate()
	for s in [a,b]:
		root.add_child(s)
		s.sound.enabled=false
	await wait_frames(55)
	expect(a.room.host(),"host")
	expect(b.room.join("127.0.0.1"),"join")
	await wait_frames(135)
	if not a.room.admitted or not b.room.admitted: push_error("join timeout");quit(1);return
	var host:Exchange=a.room.exchange
	var guest:Exchange=b.room.exchange
	var shelf:=Shelf.new("user://"+S.uid("dual_applause"))
	shelf.refresh()
	var doc:=Doc.new()
	if shelf.open("applause",doc)!="": push_error("missing lesson");quit(1);return
	var book:=doc.book
	var issue:String=host.invite(book)
	if issue!="": push_error(issue);quit(1);return
	await wait_frames(12)
	guest.accept({})
	await wait_frames(55)
	host.choose(book.roles[1].id)
	guest.choose(book.roles[0].id)
	await wait_frames(12)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(14)
	expect(host.can_start(),"lesson invited")
	host.begin()
	await wait_frames(25)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g or not h.play or not g.play: push_error("stage not ready");quit(1);return
	var fx:=[]
	h.play.runner.effect_requested.connect(func(e):fx.append(e.kind))
	await wait_frames(52)
	expect(h.play.runner.event_id==book.acts[0].entry and g.play.runner.event_id==book.acts[0].entry,"both at rest must wait for first hand")
	await lift(g.play.stage.body)
	await wait_frames(90)
	await face_and_voice(g.play,"remote lead")
	await wait_frames(90)
	expect(g.play.runner.event_id=="reply" and h.play.runner.event_id=="reply" and not h.play.runner.finished and fx.is_empty(),"waiting for partner on both sides: "+str([h.play.runner.event_id,g.play.runner.event_id,h.play.runner.finished,fx,h.play.scores]))
	await lift(h.play.stage.body)
	await wait_frames(65)
	expect(g.play.runner.event_id=="clap" and h.play.runner.event_id=="clap" and fx.count("applause")==1,"one clap after partner answers")
	await wait_frames(110)
	expect(h.play.runner.result=="end" and g.play.runner.result=="end" and fx.count("applause")==1,"together at curtain")
	host.cancel()
	await wait_frames(18)
	a.room.leave();b.room.leave()
	print("Workshop dual applause: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
