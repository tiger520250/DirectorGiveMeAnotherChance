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
func lift(body):
	var p:Vector2=body.controls[0]
	body.begin(0,p)
	for i in 24:
		body.aim_drag(p.lerp(Vector2(body.controls[10].x-55,172),(i+1)/24.0))
		await physics_frame
	body.finish()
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
	a.finish_line("等等我",true)
	b.finish_line("好",true)
	await wait_frames(8)
	expect(a.speech_cards.messages.get(a.room.remote.rig.get_instance_id(),{}).get("words")=="好" and b.speech_cards.messages.get(b.room.remote.rig.get_instance_id(),{}).get("words")=="等等我","room lines reach the opposite actor")
	var host:Exchange=a.room.exchange
	var guest:Exchange=b.room.exchange
	var book:=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book as Dictionary
	S.find(book.acts[0].events,"thanks").routes[0].winners=["left","right"]
	book.acts[0].opening.patience=73
	book.show_seconds=60
	book.acts[0].synopsis+="长幕".repeat(3000)
	expect(a.buttons().has("workshop") and not b.buttons().has("workshop"),"host workshop entry")
	a.activate("workshop")
	expect(a.room.workshop.active and a.room.workshop.body.get_child_count()>0,"two-player catalog")
	a.room.workshop.back()
	var problem:=host.invite(book)
	expect(problem=="",problem)
	if problem!="": quit(1);return
	await wait_frames(14)
	expect(guest.phase=="offer" and guest.received_bytes==0 and guest.book.is_empty() and guest.size>Exchange.CHUNK,"consent before transfer")
	var public_packet:=Exchange.Package.unpack_book(host.buffer)
	expect(public_packet.error=="" and not public_packet.book.acts[0].events[0].has("role_prompts") and host.book.acts[0].events[0].role_prompts.size()==2,"pre-casting packet omits both private notes without mutating original")
	var old:=guest.token
	guest.cancel("拒绝")
	await wait_frames(9)
	expect(host.phase=="closed" and host.buffer.is_empty(),"refusal cleared host")
	host.invite(book)
	await wait_frames(9)
	guest.receive(["workshop",old,"cancel","旧消息"])
	expect(guest.phase=="offer","old invitation ignored")
	guest.accept(book)
	await wait_frames(14)
	expect(guest.phase=="ready" and host.phase=="ready" and guest.received_bytes==0,"matching version skips transfer")
	expect(not guest.book.acts[0].events[0].has("role_prompts"),"local shortcut also uses public view")
	host.cancel()
	await wait_frames(8)
	host.invite(book)
	await wait_frames(9)
	var other:=book.duplicate(true)
	other.title="本机改稿"
	guest.accept(other)
	await wait_frames(55)
	expect(guest.phase=="ready" and guest.received_bytes==host.size and guest.book.title==book.title and other.title=="本机改稿","transfer verified without overwriting local draft")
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
	host.begin()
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
	h.play.stage.finish_line("快来",true)
	g.play.stage.finish_line("这就来",true)
	await wait_frames(8)
	var guest_head=g.play.ensemble.actors[g.play.remote_role].get_instance_id()
	var host_head=h.play.ensemble.actors[h.play.remote_role].get_instance_id()
	expect(g.play.stage.speech_cards.messages.get(guest_head,{}).get("words")=="快来" and h.play.stage.speech_cards.messages.get(host_head,{}).get("words")=="这就来","workshop lines reach both stages")
	h.play.stage.finish_line("超出三个字",true)
	g.receive(["workshop_live",g.token,g.epoch,"stage_line","四字台词",true])
	g.receive(["workshop_live",g.token,g.epoch-1,"stage_line","上场",true])
	await wait_frames(6)
	expect(g.play.stage.speech_cards.messages.get(guest_head,{}).get("words")=="快来" and h.run.event_id=="serve" and g.run.event_id=="serve","ignore long or stale chat without triggering cues")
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
	var separate:=book.duplicate(true)
	S.find(separate.acts[0].events,"thanks").routes[0].winners=["right"]
	separate.acts[0].events[0].routes[0].when.kind="each"
	separate.variables.points=3
	separate.variables.miss=true
	separate.report={"score":"points","label":"得分","total":4,"marks":["miss"],"mark_label":"漏拍"}
	var stale_token:=host.token
	host.invite(separate)
	await wait_frames(9)
	guest.accept(separate)
	await wait_frames(12)
	host.choose("left")
	guest.choose("right")
	await wait_frames(10)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(10)
	host.begin()
	await wait_frames(15)
	h=a.room.workshop.live
	g=b.room.workshop.live
	if not h or not g: push_error("second show not loaded");quit(1);return
	expect(g.play.received_progress==Vector2i(0,1) and g.play.task_caption()=="跟着领舞举手","second session starts without stale progress")
	g.receive(["workshop_live",stale_token,g.epoch,"cue","thanks",0.2,["thanks"],false,"","旧台词",Vector2i(1,1),[],900,"wave",[],73.0,g.run.total_elapsed,false])
	expect(g.run.event_id=="serve" and g.play.received_progress==Vector2i(0,1),"previous show cannot overwrite instructions")
	await lift(g.play.stage.body)
	await wait_frames(52)
	expect(g.play.received_progress==Vector2i(1,1) and h.run.personal_progress("left")==Vector2i(0,1),"guest credit only")
	g.play.stage.body.reset_pose(1100)
	await wait_frames(30)
	expect(g.play.received_progress==Vector2i(1,1) and not h.play.Scorer.evaluate(h.play.book.assets[0],h.play.ensemble.actors.right).matched,"credit remains after lowering arm")
	await lift(h.play.stage.body)
	await wait_frames(50)
	expect(h.run.event_id=="thanks" and g.run.event_id=="thanks" and g.play.received_progress==Vector2i.ZERO,"asynchronous goals complete and clear")
	await wait_frames(155)
	expect(h.play.report_lines==["得分 3 / 4","漏拍 1"] and g.play.report_lines==h.play.report_lines,"host and guest see the same score "+str([h.play.report_lines,g.play.report_lines,h.run.variables]))
	expect(h.run.winners==["right"] and g.run.winners==h.run.winners,"only right wins after recast")
	expect(h.play.task_caption().begins_with("本场惜败") and g.play.task_caption()=="你获胜了","guest wins, host loses")
	h.house.leave()
	await wait_frames(12)
	await dance(a,b,host,guest)
	await shared_entry(a,b,host,guest)
	await shared_entry(a,b,host,guest,true)
	await clock_end(a,b,host,guest)
	host.invite(book)
	await wait_frames(8)
	guest.accept()
	guest.receive(["workshop",guest.token,"data",999,PackedByteArray([0])])
	expect(guest.phase=="closed" and guest.book.is_empty(),"reject wrong chunk")
	await wait_frames(10)
	# Reconnect the transport itself, not just a second performance on one peer.
	var old_host=a.room.exchange
	var old_guest=b.room.exchange
	a.room.peer.disconnect_peer(a.room.member)
	for frame in 480:
		await process_frame
		if not a.room.admitted and not b.room.peer: break
	expect(not a.room.admitted and a.room.exchange==null and b.room.peer==null and b.room.exchange==null,"disconnected session retained its exchange")
	await wait_frames(90)
	expect(b.room.join("127.0.0.1"),"client can reconnect to the same room")
	await wait_frames(145)
	expect(a.room.admitted and b.room.admitted and old_host!=a.room.exchange and old_guest!=b.room.exchange,"new room session was not established")
	if a.room.admitted and b.room.admitted:
		var fresh_host:Exchange=a.room.exchange
		var fresh_guest:Exchange=b.room.exchange
		expect(fresh_host.invite(book)=="","fresh invite after rejoin")
		await wait_frames(14)
		expect(fresh_guest.phase=="offer" and fresh_guest.book.is_empty() and fresh_guest.received_bytes==0,"rejoin reused the last transfer")
		fresh_guest.accept({})
		await wait_frames(55)
		expect(fresh_guest.phase=="ready" and fresh_guest.received_bytes>0 and fresh_guest.book.get("id")==book.id,"new transfer after rejoin")
	b.room.leave(false)
	a.room.leave(false)
	b.queue_free()
	a.queue_free()
	for i in 24:
		OS.delay_msec(12)
		await process_frame
	print("Workshop network: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

const Bridge=preload("res://workshop/runtime/pose_bridge.gd")
const Catalog=preload("res://workshop/assets/catalog.gd")
func dance(a,b,host,guest):
	var dance_book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/midnight_ball.json")).book
	expect(host.invite(dance_book)=="","invite dancers")
	await wait_frames(10)
	guest.accept(dance_book)
	await wait_frames(12)
	host.choose("left")
	guest.choose("right")
	await wait_frames(10)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(10)
	host.begin()
	await wait_frames(22)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g: push_error("dance unavailable");quit(1);return
	expect(h.play.pose_card.id=="move_salute" and g.play.pose_card.id=="move_diagonal","different cards per dancer")
	var obsolete:=["workshop_live",g.token,g.epoch,"cue","beat_1",0.1,["beat_1"],false,"","过期目标",Vector2i.ZERO,[],g.last_cue,"move_salute",[],73.0,g.run.total_elapsed,false]
	g.receive(obsolete)
	expect(g.play.pose_card.received=="move_diagonal" and g.play.task_caption().contains("斜展双臂"),"reject duplicate same-event cue")
	for live in [h,g]:
		var p=live.play
		var asset=S.find(dance_book.assets,p.pose_card.id)
		p._restore_face(Catalog.official("face","smile").face,p.stage.body)
		expect(Bridge.apply(p.stage.body,Catalog.expand(asset),p.stage.body.controls[10].x)=="","pose "+asset.id)
	await wait_frames(35)
	expect(h.play.pose_card.score.matched and g.play.pose_card.score.matched,"both sides score their respective pose")
	g.play.stage.body.reset_pose(990)
	await wait_frames(32)
	expect(h.run.event_id=="beat_1","breaking pose cancels shared hold")
	Bridge.apply(g.play.stage.body,Catalog.expand(S.find(dance_book.assets,"move_diagonal")),990)
	await wait_frames(70)
	expect(h.run.event_id=="beat_1" and g.play.pose_card.score.matched,"right action but missing smile cannot pass")
	g.play._restore_face(Catalog.official("face","smile").face,g.play.stage.body)
	await wait_frames(38)
	expect(h.run.event_id=="beat_1","must repeat full hold")
	await wait_frames(48)
	g.receive(obsolete)
	expect(h.run.event_id=="beat_2" and g.run.event_id=="beat_2" and h.run.variables.hits==1,"advance both only once: "+str([h.run.event_id,g.run.event_id,h.run.variables.hits]))
	expect(g.play.pose_card.received!="move_salute" and g.play.task_caption().contains("弧形拱门"),"late target cannot replace next beat")
	h.play.peer_fresh=true
	h.partner_age=0.35
	h.receive(["workshop_live",h.token,h.epoch,"pulse"])
	h._physics_process(0.01)
	expect(not h.play.peer_fresh,"heartbeat is not a pose sample")
	h.house.leave()
	await wait_frames(15)

func clock_end(a,b,host,guest):
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	book.show_seconds=3
	book.id="clock_duet"
	expect(host.invite(book)=="","invite timed show")
	await wait_frames(10)
	guest.accept(book)
	await wait_frames(12)
	host.choose("left")
	guest.choose("right")
	await wait_frames(10)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(10)
	host.begin()
	await wait_frames(36)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g: push_error("clock unavailable");quit(1);return
	h.play.stage.activate("talk")
	g.play.stage.activate("face")
	await wait_frames(16)
	expect(h.play.stage.detail.visible and g.play.stage.detail.visible,"independent detail views before deadline")
	await wait_frames(170)
	expect(h.run.time_up and g.run.time_up and h.run.total_elapsed==3.0 and g.run.total_elapsed==3.0,"identical final cut time")
	expect(not h.play.stage.detail.visible and not g.play.stage.detail.visible and g.play.task_caption()=="整场时间到","both detail panels close on host deadline")
	h.house.leave()
	await wait_frames(15)

func shared_entry(a,b,host,guest,reverse:=false):
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/doorstep.json")).book
	book.roles.append({"id":"witness","name":"同伴","control":"player","substitute":false})
	book.acts[0].opening.actors.append(S.actor("witness",630))
	if reverse:
		book.acts[0].opening.actors[0].x=1124
		book.acts[0].opening.areas[0].x=788
		book.id="reverse_door"
	book.max_players=2
	book.min_players=2
	book.mode="coop"
	expect(host.invite(book)=="","invite to shared door")
	await wait_frames(10)
	guest.accept(book)
	await wait_frames(12)
	host.choose("witness")
	guest.choose("guest")
	await wait_frames(10)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(10)
	host.begin()
	await wait_frames(22)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g: push_error("entry unavailable");quit(1);return
	var stage=g.play.stage
	var body=stage.body
	g._send("door_input",["front","completed"])
	await wait_frames(10)
	expect(not h.play.entry.reached and not g.play.entry.reached,"cannot skip contact and opening")
	var hand:=0 if reverse else 1
	expect(body.wall.from_right==reverse and not h.play.stage.body.wall.from_right,"each client stays on its side")
	var start=body.controls[hand]
	body.begin(hand,start)
	for i in 32:
		body.aim_drag(start.lerp(Vector2(949,462),(i+1)/32.0))
		await physics_frame
	body.finish()
	await wait_frames(9)
	stage.activate("workshop_door")
	await wait_frames(12)
	var d=stage.detail
	expect(h.play.entry.authorized and d.visible,"guest can interact after touching ring")
	if reverse and d.visible:
		d.close()
		await wait_frames(35)
		expect(not h.play.entry.authorized and not h.play.entry.reached and not d.visible,"cancel releases door without unlocking it")
		stage.activate("workshop_door")
		await wait_frames(14)
		expect(h.play.entry.authorized and d.visible,"guest can reopen after cancelling from inside")
	if d.visible:
		var view=d.view
		var center=view.position
		d.press(2,center+view.glove)
		d.move(2,center+view.handle())
		d.release(2,center+view.glove,false)
		d.press(2,center+view.glove)
		d.move(2,center+Vector2(130,68))
		d.release(2,center+Vector2(316,68),false)
	await wait_frames(55)
	expect(g.run.event_id=="walk" and h.run.event_id=="walk" and g.play.entry.reached and h.play.entry.reached,"door opens on both stages")
	expect(is_inf(body.wall.x) and is_inf(h.play.stage.body.wall.x),"both players may enter")
	body.translate_pose(-336 if reverse else 336)
	await wait_frames(45)
	expect(g.run.finished and h.run.finished,"guest crossed threshold")
	h.house.leave()
	await wait_frames(15)
