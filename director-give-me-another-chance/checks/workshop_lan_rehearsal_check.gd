extends "res://checks/workshop_network_check.gd"
const History=preload("res://workshop/core/trial_history.gd")
func verify_invitations(source:Dictionary):
	var sender=Exchange.new(true)
	var offers=[]
	sender.outgoing.connect(func(packet): offers.append(packet))
	for trial in [true,false]:
		sender.reset()
		expect(sender.invite(source,trial)=="","valid invitation")
		var offer:Array=offers.pop_back()
		var client=Exchange.new(false)
		var mismatch=offer.duplicate()
		mismatch[3]=Exchange.PROTOCOL if trial else Exchange.REHEARSAL_PROTOCOL
		client.receive(mismatch)
		expect(client.phase=="closed" and client.received_bytes==0 and client.book.is_empty(),"mismatched invitation rejected before transfer")
		client.reset()
		client.receive(offer)
		expect(client.phase=="offer" and client.is_rehearsal()==trial,"correct mode before transfer")
		client.cancel()
		expect(not client.is_rehearsal(),"closed invite cannot persist rehearsal mode")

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
	var book:=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book as Dictionary
	S.find(book.acts[0].events,"thanks").routes[0].winners=["left","right"]
	book.acts[0].opening.patience=73
	book.show_seconds=60
	book.acts[0].synopsis+="长幕".repeat(3000)
	expect(a.buttons().has("workshop") and not b.buttons().has("workshop"),"host workshop entry")
	verify_invitations(book)
	book.id=S.uid("pair_trial")
	book.title="同台 · 临场掌声"
	var local=preload("res://workshop/core/library.gd").new("user://"+S.uid("trial_room"))
	a.workshop_shelf=local
	local.refresh()
	var doc=preload("res://workshop/core/document.gd").new()
	doc.create()
	doc.commit(book)
	var issue:String=local.save(doc)
	if issue!="": push_error(issue);quit(1);return
	book=doc.book.duplicate(true)
	var original_hash=FileAccess.get_sha256(doc.path)
	a.activate("workshop")
	await wait_frames(12)
	var lobby=a.room.workshop
	var trigger:Button
	for row in lobby.body.get_children():
		if not row.get_child(0).text.begins_with(book.title): continue
		for option in row.get_children():
			if option is Button and option.text=="同台试演": trigger=option
	if not is_instance_valid(trigger) or not trigger.is_visible_in_tree() or trigger.disabled:
		push_error("cannot reach local trial in the two-player catalog");quit(1);return
	expect(lobby.body.get_global_rect().encloses(trigger.get_global_rect()),"trial button inside local row")
	trigger.pressed.emit()
	await wait_frames(12)
	expect(guest.is_rehearsal() and guest.phase=="offer" and guest.book.is_empty(),"consent before shared rehearsal: "+str(host.phase)+"/"+str(lobby.note.text))
	if guest.phase!="offer": quit(1);return
	var guest_lobby=b.room.workshop
	expect(guest_lobby.body.get_child(0).text.contains("试演"),"trial identified before accepting")
	for option in guest_lobby.foot.get_children():
		if option is Button and option.text=="接受邀请": option.pressed.emit()
	await wait_frames(55)
	expect(guest.phase=="ready" and guest.received_bytes==host.size and guest.book.title==book.title,"client has the new book")
	host.choose("right")
	guest.choose("right")
	await wait_frames(10)
	expect(host.cast==["right",""] and guest.cast==host.cast,"competing for same role")
	guest.choose("left")
	await wait_frames(9)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(12)
	expect(host.can_start() and guest.can_start(),"consensus")
	var begin:Button
	for option in lobby.foot.get_children():
		if option is Button and option.text=="开始试演": begin=option
	if not is_instance_valid(begin) or begin.disabled: push_error("trial launch unavailable");quit(1);return
	begin.pressed.emit()
	await wait_frames(10)
	expect(guest.phase=="playing" and host.phase=="playing","opening agreement")
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g or not h.get("play") or not g.get("play"):
		push_error("Live performance failed to load")
		quit(1)
		return
	expect(h.play.role=="right" and g.play.role=="left" and h.peer_ready and g.peer_ready,"independent actors loaded")
	expect(h.play.pose_card.id=="wave" and g.play.pose_card.id=="wave" and not g.play.pose_card.score.is_empty(),"guest sees and scores its own current action")
	expect(h.play.task_caption()=="跟着领舞举手" and g.play.task_caption()=="举手，等同伴跟上","reversed roles receive only their own note")
	expect(not JSON.stringify(g.play.book).contains("跟着领舞举手"),"host note absent from guest script")
	expect(h.rehearsal!=null and g.rehearsal!=null,"both rehearsing")
	expect(not is_instance_valid(g.rehearsal.view) and is_instance_valid(h.rehearsal.view),"only host can inspect")
	expect(not h.run.force_route(book.acts[0].events[0].routes[0].id) and not h.run.paused,"no forced result")
	for button in h.house.toolbar.get_children():
		if button is Button and button.text=="查看判定": button.pressed.emit()
	await wait_frames(22)
	expect(h.rehearsal.view.visible and h.rehearsal.info.text.contains(book.acts[0].events[0].name),"inspector follows the running scene")
	var reader=h.rehearsal
	for button in reader.view.find_children("*","Button",true,false):
		if button.text=="换边": button.pressed.emit()
	await wait_frames(4)
	expect(reader.view.position.x>25 and reader.view.get_viewport_rect().encloses(reader.view.get_global_rect()),"inspector stays on stage")
	for button in reader.view.find_children("*","Button",true,false):
		if button.text=="收起": button.pressed.emit()
	expect(not reader.view.visible,"can uncover the stage")
	await lift(h.play.stage.body)
	await wait_frames(50)
	expect(h.run.show_limit==60 and g.run.show_limit==60 and g.run.total_elapsed>0 and absf(h.run.seconds_left()-g.run.seconds_left())<0.45,"host show clock replicated")
	expect(h.run.patience==73 and g.run.patience==73,"director budget visible on both stages")
	expect(h.run.event_id=="serve" and g.run.event_id=="serve","one hand alone must not trigger the duet")
	var old_cue:=["workshop_live",g.token,g.epoch,"cue","serve",0.1,["serve"],false,"","旧消息",Vector2i.ZERO,[],g.last_cue,"wave",[],100.0,g.run.total_elapsed,false]
	g.receive(old_cue)
	expect(g.run.patience==73,"duplicate cannot refill patience")
	old_cue[12]=g.last_cue+1
	old_cue[15]=101.0
	g.receive(old_cue)
	expect(g.run.patience==73 and g.last_cue<old_cue[12],"invalid patience cannot consume cue sequence")
	await lift(g.play.stage.body)
	await wait_frames(55)
	expect(h.run.event_id=="thanks" and g.run.event_id=="thanks","both players held raised hands")
	expect(h.play.pose_card.id=="" and g.play.pose_card.id=="","finished cue retires both action cards")
	expect(h.play.task_caption()=="默契" and g.play.task_caption()=="默契" and g.play.received_prompt=="","notes cleared on next event")
	await wait_frames(160)
	expect(h.run.finished and g.run.finished and g.run.result=="end" and h.run.result=="end","same ending on both stages")
	expect(h.run.total_elapsed==g.run.total_elapsed and not g.run.time_up,"final host clock agrees")
	expect(h.run.patience<62 and h.run.patience>60 and absf(g.run.patience-h.run.patience)<0.01,"host timeout charged once and replicated on final cue: host=%s guest=%s elapsed=%s"%[h.run.patience,g.run.patience,h.run.elapsed])
	expect(h.play.task_caption()=="你们共同获胜" and g.play.task_caption()==h.play.task_caption(),"team victory on both tickets")
	g.house.leave()
	await wait_frames(12)
	expect(not a.room.workshop.active and not b.room.workshop.active and a.visible and b.visible and a.can_process() and b.can_process(),"menu restored after guest departure")
	var reopened=preload("res://workshop/core/document.gd").new()
	local.refresh()
	expect(local.open(book.id,reopened)=="" and FileAccess.get_sha256(doc.path)==original_hash,"rehearsal never rewrites the source book")
	var report:=History.read(reopened.book)
	expect(report.get("natural",{}).get(book.acts[0].events[0].routes[0].id)==1,"one local trial entry, no duplicate from guest")
	expect(host.invite(book)=="","invite formal next")
	await wait_frames(10)
	expect(not host.is_rehearsal() and not guest.is_rehearsal(),"rehearsal never leaks into formal show")
	host.cancel()
	await wait_frames(10)
	History.clear(book)
	if doc.path.begins_with(local.filename(book.id)) and FileAccess.get_sha256(doc.path)==original_hash:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(doc.path))
	print("LAN rehearsal: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
