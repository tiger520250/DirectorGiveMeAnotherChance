extends SceneTree
const EntryPanel=preload("res://props/entry_view.gd")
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
	var book:=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/obstacle_race.json")).book as Dictionary
	var act:Dictionary=book.acts[0]
	act.opening.areas[0].count_in=0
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
	var viewer=g.play
	var runner=h.play
	var seat=viewer.race_view
	var local=viewer.items.water
	var other=runner.items.water
	var ghost=viewer.copies.shadows.water
	var gate=viewer.entry.challenges.gates.smile_gate
	var door=viewer.stage.get_node("Door")
	# 直接设置领先者已经完成的关卡，隔离验证观战。真人手势另测。
	for id in runner.entry.challenges.gates: runner.entry.challenges.grant(id,viewer.role)
	runner.entry.accept(viewer.role,"completed")
	await wait_frames(55)
	viewer.stage.body.translate_pose(3720)
	local.position.x=1030
	other.position.x=820
	await wait_frames(78)
	expect(seat.button.visible and viewer.stage.scroll>2900 and runner.stage.scroll<2,"separate cameras after finish "+str([seat.button.visible,viewer.stage.scroll,runner.stage.scroll,runner.finish_line.times]))
	expect(gate.main.amount==1 and door.swing==1 and not viewer.entry.blocked(),"finisher sees open personal gates")
	expect(ghost.visible and ghost.modulate.a<0.5 and absf(ghost.position.x-other.position.x)<1,"personal shadow before switch")
	var original:Vector2=local.position
	var tint:Color=local.modulate
	seat.button.pressed.emit()
	await wait_frames(75)
	expect(seat.watching and absf(viewer.stage.scroll-runner.stage.scroll)<1,"spectate across three pages "+str([viewer.stage.scroll,runner.stage.scroll]))
	expect(gate.main.amount==0 and door.swing==0 and not gate.shadow.visible and not viewer.entry.shadow.visible,"watch opponent's locked gates")
	expect(not viewer.entry.blocked() and viewer.entry.blocked(runner.role),"camera does not affect collision")
	expect(ghost.visible and ghost.modulate.a==1 and local.self_modulate.a*local.modulate.a==0,"one solid cup after opacity updates "+str([local.modulate,local.self_modulate,ghost.modulate]))
	expect(local.position.distance_to(original)<1,"spectator's cup unmoved")
	expect(absf(viewer.stage.get_node("Pool").position.x-runner.stage.get_node("Pool").position.x)<3,"spotlight follows remote performer")
	expect(viewer.stage.ticket_x<1300 and viewer.task_caption().begins_with("观战中"),"offscreen finisher must not hide the spectator slip "+str(viewer.stage.ticket_x))
	if OS.get_cmdline_user_args().has("--capture"):
		# 两个剧场在同一窗口，截图只保留观看者的舞台和工具栏。
		a.hide()
		b.hide()
		h.play.stage.hide()
		h.house.gui.hide()
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("user://race_watch.png")==OK,"watch screenshot")
		h.play.stage.show()
		h.house.gui.show()
		a.show()
		b.show()
	var detail=runner.stage.detail
	detail.open_face()
	await wait_frames(26)
	expect(seat.insert.visible and seat.insert.mode==1 and seat.insert.rig==viewer.ensemble.actors[runner.role].rig and not viewer.stage.detail.visible,"readonly live face from opponent")
	detail.close()
	await wait_frames(28)
	expect(not seat.insert.visible,"face insert closed")
	detail.open_mouth()
	await wait_frames(20)
	expect(seat.insert.visible and seat.insert.mode==2 and seat.Insert.sample(detail).size()==3,"lip movement without word list")
	detail.close()
	await wait_frames(28)
	detail.open_entry(runner.stage.get_node("Door"))
	await wait_frames(24)
	if detail.visible and detail.view is EntryPanel:
		var v=detail.view
		v.press(v.glove)
		v.move(v.handle())
		v.cancel()
		v.press(v.glove)
		v.move(v.glove+Vector2(0,40))
		await wait_frames(15)
		expect(seat.insert.panel.visible and seat.insert.panel.track.progress>0 and seat.insert.panel.glove.distance_to(v.glove)<1,"remote glove and lever")
		if OS.get_cmdline_user_args().has("--capture"):
			a.hide()
			b.hide()
			h.play.stage.hide()
			h.house.gui.hide()
			await RenderingServer.frame_post_draw
			expect(root.get_texture().get_image().save_png("user://race_watch_door.png")==OK,"watch door screenshot")
			h.play.stage.show()
			h.house.gui.show()
			a.show()
			b.show()
		expect(viewer.entry.door_track.step==2 and not viewer.stage.detail.visible,"watching does not operate own door")
	else: expect(false,"door view did not open")
	detail.close()
	await wait_frames(25)
	var old:int=seat.sequence
	seat.receive(old+40,0.0,[3,0,NAN,Vector2.ZERO,true,true])
	expect(seat.sequence==old and not seat.insert.visible,"reject damaged detail packet")
	other.position.x=910
	runner.entry.challenges.grant("smile_gate",runner.role)
	await wait_frames(58)
	expect(absf(ghost.position.x-other.position.x)<1 and gate.main.amount==1,"live changes to cup and gate")
	runner.stage.body.translate_pose(750)
	await wait_frames(92)
	expect(runner.stage.scroll>400 and absf(viewer.stage.scroll-runner.stage.scroll)<3,"moving camera follows remote")
	var prior:float=seat.scroll_x
	seat.receive(seat.sequence-1,0.0)
	seat.receive(seat.sequence+100,50000.0)
	expect(seat.scroll_x==prior,"reject stale and out of range scroll")
	seat.button.pressed.emit()
	await wait_frames(70)
	expect(not seat.watching and viewer.stage.scroll>2900 and door.swing==1,"local camera and gate restored")
	expect(local.modulate==tint and ghost.modulate.a<0.5 and local.position.distance_to(original)<1,"independent cup restored")
	host.cancel()
	await wait_frames(20)
	a.room.leave();b.room.leave()
	print("Workshop spectator: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
