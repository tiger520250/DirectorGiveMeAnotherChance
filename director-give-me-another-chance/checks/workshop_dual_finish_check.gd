extends SceneTree
const Stage=preload("res://theatre/theatre.tscn")
const S=preload("res://workshop/core/schema.gd")
const Exchange=preload("res://workshop/runtime/book_exchange.gd")
var errors:=0
var checks:=0
func _initialize(): run.call_deferred()
func expect(value:bool, what:String):
	checks+=1
	if not value:
		errors+=1
		push_error(what)
func wait_frames(n:int):
	for i in n: await process_frame
func walk(body,goal:float):
	for cycle in 25:
		if absf(body.rig.position.x-goal)<6 or body.fallen: break
		for i in [1,0]:
			var index:int=body.FOOT+i
			var foot:Vector2=body.controls[index]
			var delta:=clampf(goal+(2*i-1)*55-foot.x,-85,85)
			if absf(delta)<2: continue
			body.begin(index,foot)
			for k in 24:
				body.aim_drag(foot+Vector2(delta*(k+1)/24.0,0))
				await physics_frame
			body.finish()
			await wait_frames(12)
	await wait_frames(15)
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
	book.mode="race"
	var act:Dictionary=book.acts[0]
	act.opening.actors[0].x=530
	act.opening.actors[1].x=530
	book.show_seconds=90
	act.opening.areas=[{"id":"flag","name":"冲线","part":"hips","x":800,"y":430,"w":200,"h":480,"finish":true,"count_in":2}]
	act.events[0].seconds=75
	act.events[0].routes=[S.route({"kind":"timeout"},"@fail")]
	var issue:String=host.invite(book)
	if issue!="": push_error(issue);quit(1);return
	await wait_frames(12)
	guest.accept({})
	await wait_frames(55)
	host.choose("left")
	guest.choose("right")
	await wait_frames(12)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(14)
	expect(host.can_start(),"ready with transferred gate")
	host.begin()
	await wait_frames(25)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g or not h.play or not g.play: push_error("stage not ready");quit(1);return
	g.receive(["workshop_live",g.token,g.epoch-1,"count_in",0])
	h.receive(["workshop_live",h.token,h.epoch,"count_in",0])
	expect(g.play.race_start.waiting and h.play.race_start.waiting and not h.play.stage.can_pose() and not g.play.stage.can_pose(),"stale or untrusted start signal ignored")
	await wait_frames(50)
	expect(g.run.total_elapsed==0 and h.run.total_elapsed==0,"clocks held at zero")
	await wait_frames(65)
	expect(not g.play.race_start.waiting and not h.play.race_start.waiting and h.run.total_elapsed>0,"both released by host")
	await walk(g.play.stage.body,750)
	await wait_frames(30)
	var line=h.play.finish_line
	var winner_index:int=line.racers.find("right")
	var first:float=line.times[winner_index]
	expect(h.play.peer_pose_current and not g.play.stage.body.fallen and h.play.peer_fresh,"standing guest crosses on a flat course")
	expect(not h.run.finished and not g.run.finished and first>0,"continue after guest passes "+str([line.times,h.run.finished]))
	expect(g.play.task_caption().contains("等待对手") and g.play.finish_line.time_for("right")==first,"guest sees immediate official time")
	g.receive(["workshop_live",g.token,g.epoch,"crossed","right",0.0])
	g.receive(["workshop_live",g.token,g.epoch-1,"crossed","left",1.0])
	h.receive(["workshop_live",h.token,h.epoch,"crossed","left",1.0])
	expect(g.play.finish_line.time_for("right")==first and g.play.finish_line.time_for("left")==-1 and line.time_for("left")==-1,"ignore duplicates, stale grants and client claims")
	var spectator=g.play.race_view
	expect(spectator.button.visible and not h.play.race_view.button.visible,"only finisher can spectate")
	spectator.button.pressed.emit()
	await wait_frames(18)
	expect(spectator.watching and spectator.sequence>0 and not g.play.stage.can_pose() and g.play.stage.buttons().is_empty(),"watching uses live camera and locks stage input")
	spectator.button.pressed.emit()
	await wait_frames(4)
	expect(not spectator.watching and g.play.stage.can_pose(),"back to personal perspective")
	spectator.button.pressed.emit()
	await walk(h.play.stage.body,755)
	await wait_frames(34)
	expect(h.run.finished and g.run.finished and h.run.winners==["right"] and g.run.winners==h.run.winners,"guest wins on both peers "+str([line.times,h.run.winners,g.run.winners]))
	expect(not spectator.watching and not spectator.button.visible,"settlement restores local view")
	expect(first==line.times[winner_index] and h.play.report_lines.size()==3 and g.play.report_lines==h.play.report_lines,"same results, first time frozen")
	host.cancel()
	await wait_frames(24)
	for scenario in ["fall","tie","lead"]:
		var leads:bool=scenario=="lead"
		book.revision+=1
		book.show_seconds=3
		act.opening.areas[0].erase("count_in")
		issue=host.invite(book)
		if issue!="": push_error(issue);quit(1);return
		await wait_frames(12)
		guest.accept({})
		await wait_frames(55)
		host.choose("left")
		guest.choose("right")
		await wait_frames(12)
		guest.confirm(true)
		host.confirm(true)
		await wait_frames(14)
		if not host.can_start(): push_error("restart blocked");quit(1);return
		host.begin()
		await wait_frames(25)
		h=a.room.workshop.live
		g=b.room.workshop.live
		if scenario=="fall":
			# A separate, deterministic motion fixture. The normal walking case above must stay upright.
			var actor=g.play.stage.body
			actor._collapse(1.0)
			await wait_frames(32)
			expect(actor.fallen and h.play.peer_pose_current and not h.play.peer_fresh,"a fresh fallen pose cannot interact")
			if actor.controls[actor.HIP].x<700:
				actor.translate_pose(730-actor.controls[actor.HIP].x)
			await wait_frames(20)
			expect(actor.fallen and h.play.finish_line.time_for("right")>0 and g.play.finish_line.time_for("right")==h.play.finish_line.time_for("right"),"fallen guest time confirmed before deadline "+str([actor.controls[actor.HIP],h.play.finish_line.times]))
		if leads: await walk(h.play.stage.body,570)
		await wait_frames(190)
		var expected:=["right"] if scenario=="fall" else (["left"] if leads else ["left","right"])
		expect(h.run.finished and g.run.finished and h.run.winners==expected and g.run.winners==expected,"timeout rankings "+str([h.run.winners,g.run.winners,h.play.finish_line.best]))
		expect(h.play.report_lines==g.play.report_lines and h.play.report_lines[0].contains("时间到"),"timeout slips")
		host.cancel()
		await wait_frames(24)
	a.room.leave();b.room.leave()
	print("Workshop dual finish: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
