extends "res://checks/workshop_journey_check.gd"
## Same host/guest path as the published lesson; change the score only in a test copy.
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
	var act:Dictionary=book.acts[0]
	var first:Dictionary=act.events[0]
	var second:Dictionary=act.events[1]
	var third:Dictionary=act.events[2]
	var lead:String=book.roles[0].id
	var asset:Dictionary=book.assets.filter(func(x):return x.kind=="line")[0]
	asset.data.events=[]
	asset.data.mode="bank"
	asset.data.match="exact"
	first.routes=[S.route({"kind":"noise","role":lead},second.id)]
	second.routes=[S.route({"kind":"aside","role":lead},third.id),S.route({"kind":"voice","role":lead,"ref":asset.id},"@fail")]
	third.routes=[S.route({"kind":"aside","role":lead},"@fail"),S.route({"kind":"voice","role":lead,"ref":asset.id},"@end")]
	third.routes[0].priority=30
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
	stage=g.play.stage
	detail=stage.detail
	pointer=stage.pointer
	await wait_frames(34)
	stage.activate("talk")
	await wait_frames(30)
	await pull(1)
	await wait_frames(40)
	expect(h.play.runner.event_id==second.id and g.play.runner.event_id==second.id and not detail.visible,"guest noise moves both and closes mouth")
	h.play.accept_utterance(lead,["不存在的词"],{})
	await wait_frames(14)
	expect(h.play.runner.event_id==second.id,"unknown token not credited as an aside")
	stage.activate("talk")
	await wait_frames(25)
	await tap("来")
	await wait_frames(14)
	expect(h.play.runner.event_id==second.id,"a bubble alone cannot advance")
	await pull(-1)
	await wait_frames(45)
	expect(h.play.runner.event_id==third.id and g.play.runner.event_id==third.id,"guest bank utterance routed to aside")
	stage.activate("talk")
	await wait_frames(25)
	for word in asset.data.words: await tap(word)
	await pull(-1)
	await pull(1)
	await wait_frames(18)
	expect(not h.play.runner.finished and not g.play.runner.finished,"partial delivery waits")
	await pull(-1)
	await wait_frames(60)
	expect(h.play.runner.result=="end" and g.play.runner.result=="end","higher-priority fallback cannot steal correct line")
	host.cancel()
	await wait_frames(18)
	a.room.leave();b.room.leave()
	print("Workshop dual speech routes: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
