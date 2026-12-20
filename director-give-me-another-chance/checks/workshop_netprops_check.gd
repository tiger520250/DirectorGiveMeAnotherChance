extends SceneTree
const Stage=preload("res://theatre/theatre.tscn")
const S=preload("res://workshop/core/schema.gd")
var errors:=0
var checks:=0
func _initialize(): run.call_deferred()
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func frames(n:int):
	for i in n: await physics_frame
func run():
	var a=Stage.instantiate()
	var b=Stage.instantiate()
	for s in [a,b]:
		root.add_child(s)
		s.sound.enabled=false
	await frames(55)
	if not a.room.host() or not b.room.join("127.0.0.1"): push_error("join failed");quit(1);return
	await frames(145)
	var host=a.room.exchange
	var guest=b.room.exchange
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	var sample:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/last_cup.json")).book.acts[0].opening
	var opening:Dictionary=book.acts[0].opening
	opening.props=sample.props
	opening.actors[0].x=sample.actors[0].x
	var err:String=host.invite(book)
	if err!="": push_error(err);quit(1);return
	await frames(12)
	guest.accept(book)
	await frames(15)
	host.choose("right")
	guest.choose("left")
	await frames(12)
	host.confirm(true)
	guest.confirm(true)
	await frames(12)
	host.begin()
	await frames(24)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	var body=g.play.stage.body
	var room=g.play.stage.props
	var cup=g.play.items.water
	var mirror=h.play.items.water
	var initial:int=g.props.revision.water
	var remote=h.play.ensemble.actors.left
	print("distances at rest ", mirror.distance(remote.controls[0])," / ",mirror.distance(remote.controls[1]))
	expect(not mirror.touches(remote.controls[0],9) and not cup.touches(body.controls[0],9),"far hand outside pickup range on both stages")
	g.props.request(cup,0)
	await frames(12)
	expect(h.play.ensemble.owner(mirror)=="" and not cup.lifted(),"reject distant pickup")
	expect(g.props.pending.is_empty(),"distant request acknowledged "+str(g.props.pending))
	body.begin(1,body.controls[1])
	body.aim_drag(cup.position)
	await frames(36)
	body.finish()
	room.offer(1)
	await frames(4)
	if not cup.lifted(): room.take()
	await frames(15)
	expect(cup.lifted() and room.bindings.get(1)==cup and h.play.ensemble.owner(mirror)=="left","guest and host agree on real pickup")
	expect(mirror.guest_hand==1 and not mirror.grips.size() and not h.play.stage.props.available(mirror),"no duplicate host pickup")
	body.begin(1,body.controls[1])
	body.aim_drag(body.controls[1]+Vector2(-65,-90))
	await frames(36)
	body.finish()
	await frames(20)
	print("carried ",cup.position," vs ",mirror.position)
	expect(cup.position.distance_to(mirror.position)<18,"host sees guest carrying cup")
	var old_angle:float=cup.rotation
	body.begin(1,body.controls[1])
	body.adjust(0.72,0)
	await frames(20)
	body.finish()
	await frames(20)
	print("turned ",old_angle," -> ",cup.rotation," vs ",mirror.rotation)
	expect(absf(angle_difference(old_angle,cup.rotation))>0.25 and absf(angle_difference(cup.rotation,mirror.rotation))<0.08,"guest wrist rotates both cups")
	if cup.can_turn:
		room.turn(cup)
		await frames(20)
		expect(absf(angle_difference(mirror.rotation,cup.rotation))<0.08,"manual turn sync")
	room.drop(cup)
	await frames(58)
	expect(not cup.lifted() and h.play.ensemble.owner(mirror)=="" and mirror.guest_hand<0 and not body.carrying[1],"release clears both hands")
	print("settled ",cup.position," / ",mirror.position," rotation ",cup.rotation," / ",mirror.rotation)
	expect(cup.position.distance_to(mirror.position)<3,"settled at same location")
	expect(absf(angle_difference(cup.rotation,mirror.rotation))<0.05 and cup.resting and mirror.resting,"both resting at same angle")
	h.receive(["workshop_live",host.token,h.epoch,"grasp","water",1,initial,9])
	await frames(12)
	expect(not cup.lifted() and h.play.ensemble.owner(mirror)=="" and h.props.revision.water>initial,"delayed grasp rejected")
	g.house.leave()
	await frames(15)
	var welcome:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json")).book
	welcome.roles.append({"id":"observer","name":"同伴","control":"player","substitute":false})
	welcome.acts[0].opening.actors.append(S.actor("observer",1200))
	welcome.max_players=2
	welcome.mode="coop"
	var thanks=S.find(welcome.acts[0].events,"thanks")
	thanks.seconds=10
	thanks.timeline=[{"at":1.2,"effect":{"kind":"npc","value":"receive","role":"host","target_role":"visitor","ref":"glass"}}]
	thanks.routes=[S.route({"kind":"result","role":"host","value":"success","ref":"glass"},"@end"),S.route({"kind":"timeout"},"@fail")]
	err=host.invite(welcome)
	if err!="": push_error(err);quit(1);return
	await frames(10)
	guest.accept(welcome)
	await frames(15)
	host.choose("observer")
	guest.choose("visitor")
	await frames(12)
	host.confirm(true)
	guest.confirm(true)
	await frames(12)
	host.begin()
	await frames(280)
	h=a.room.workshop.live
	g=b.room.workshop.live
	if not h or not g: push_error("missing play");quit(1);return
	body=g.play.stage.body
	room=g.play.stage.props
	cup=g.play.items.glass
	mirror=h.play.items.glass
	expect(h.play.ensemble.owner(mirror)=="host" and h.run.event_id=="serve" and g.run.event_id=="serve","wait for actual guest acceptance")
	expect(room.offered_items.has(cup) and not cup.net_taken and not body.carrying[1],"offer visible at guest")
	body.begin(1,body.controls[1])
	body.aim_drag(cup.position)
	await frames(28)
	body.finish()
	room.offer(1)
	await frames(4)
	if not cup.lifted(): room.take()
	await frames(28)
	print("guest accepted ",g.run.event_id," / ",h.run.event_id," owners ",h.play.ensemble.owner(mirror)," / ",g.play.ensemble.owner(cup))
	expect(h.play.ensemble.owner(mirror)=="visitor" and g.play.ensemble.owner(cup)=="visitor" and body.carrying[1],"remote accepted NPC offer")
	expect(h.run.event_id==welcome.acts[0].events[0].routes[0].to and h.run.event_id==g.run.event_id,"receipt advanced both stages")
	for i in 490:
		if g.run.finished: break
		await physics_frame
	await frames(18)
	expect(h.run.result=="end" and g.run.result=="end","return to NPC confirmed by contact: "+str(h.play.ensemble.jobs))
	expect(h.play.ensemble.owner(mirror)=="host" and g.play.ensemble.owner(cup)=="host" and not body.carrying[1] and not room.bindings.has(1),"returned cup has one owner on both stages")
	h.house.leave()
	await frames(16)
	# 客机操作专属道具，房主只接受本幕已持有道具的合法操作顺序。
	book = S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	var board := preload("res://workshop/core/opening.gd").default_item("Slate","board",1100)
	board.owner = "right"
	book.acts[0].opening.props = [board]
	book.acts[0].events[0].routes[0].when = {"kind":"detail","role":"right","ref":"board","value":"completed"}
	err = host.invite(book)
	if err!="": push_error(err);quit(1);return
	await frames(12)
	guest.accept(book)
	await frames(15)
	host.choose("left")
	guest.choose("right")
	await frames(12)
	host.confirm(true)
	guest.confirm(true)
	await frames(12)
	host.begin()
	await frames(28)
	h = a.room.workshop.live
	g = b.room.workshop.live
	h.props.receive_detail([null,null,null,null,"board",1,"completed"])
	await frames(5)
	expect(h.run.event_id=="serve","拒绝未打开就发来的完成结果")
	var stage = g.play.stage
	stage.activate("inspect_"+str(g.play.items.board.name))
	await frames(25)
	var detail = stage.detail
	expect(h.props.open_detail=="board" and detail.visible,"房主收到客机打板特写")
	if detail.visible:
		var at: Vector2 = detail.view.position+detail.view.handle()
		detail.press(1,at)
		detail.release(1,at+Vector2.DOWN*230,false)
	await frames(20)
	expect(h.run.event_id=="thanks" and g.run.event_id=="thanks","打板后双方同时进入下一段")
	h.house.leave()
	await frames(16)
	b.room.leave(false)
	a.room.leave(false)
	b.queue_free()
	a.queue_free()
	for i in 24:
		OS.delay_msec(12)
		await process_frame
	print("Workshop shared props: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
