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
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/toast.json")).book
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
	expect(h.play.personal.has("water") and g.play.personal.has("water") and not h.props.owners.has("water"),"not in shared ownership")
	expect(not h.play.copies.shadows.water.visible and not g.play.copies.shadows.water.visible,"no overlapping shadow at rest")
	var original:Vector2=mirror.position
	body.begin(1,body.controls[1])
	body.aim_drag(cup.position)
	await frames(30)
	body.finish()
	room.offer(1)
	await frames(3)
	room.take()
	await frames(32)
	expect(cup.lifted() and not mirror.lifted() and mirror.position.distance_to(original)<1,"one copy only")
	expect(h.run.personal_progress("left")==Vector2i(1,1) and h.run.personal_progress("right")==Vector2i(0,1),"credit only to guest")
	body.begin(1,body.controls[1])
	body.aim_drag(body.controls[1]+Vector2(-75,-95))
	await frames(35)
	body.finish()
	await frames(15)
	var ghost=h.play.copies.shadows.water
	expect(ghost.visible and ghost.position.distance_to(cup.position)<4 and mirror.position.distance_to(original)<1,"moved copy is a ghost only")
	var stale:int=h.play.copies.serial.water-1
	h.receive(["workshop_live",host.token,h.epoch,"personal","water",stale,[],Vector2(0,0),0.0,5])
	expect(ghost.position.distance_to(cup.position)<4,"stale packet ignored")
	var other=h.play.stage.body
	other.begin(0,other.controls[0])
	other.aim_drag(mirror.position)
	await frames(36)
	other.finish()
	h.play.stage.props.offer(0)
	await frames(3)
	h.play.stage.props.take()
	await frames(32)
	print("other ",other.controls[0]," mirror ",mirror.position," cup ",cup.position," event ",h.run.event_id)
	expect(cup.lifted() and mirror.lifted(),"both copies held independently")
	expect(g.run.event_id=="thanks" and h.run.event_id=="thanks","combined branch")
	var old_epoch:int=g.epoch
	await frames(160)
	cup=g.play.items.water
	mirror=h.play.items.water
	expect(h.run.act_id=="farewell" and g.run.act_id=="farewell" and g.epoch==old_epoch+1,"actual change of act")
	expect(cup.grips==[1] and mirror.grips==[0] and g.play.personal.has("water") and h.play.personal.has("water"),"preserve each actor's real grip separately")
	expect(not is_instance_valid(ghost) and h.play.copies.shadows.size()==1,"previous act shadow retired")
	h.receive(["workshop_live",host.token,old_epoch,"personal","water",200000,[],Vector2(0,0),0.0,5])
	expect(h.play.copies.serial.water<200000 and h.run.personal_progress("left")==Vector2i.ZERO,"old act has no effect")
	for actor in [body,other]:
		var slot:=1 if actor==body else 0
		actor.begin(slot,actor.controls[slot])
		actor.aim_drag(actor.controls[slot]+Vector2(0,-132))
	await frames(34)
	body.finish()
	other.finish()
	await frames(72)
	expect(h.run.event_id=="safe_trip" and g.run.event_id=="safe_trip","both raise separate cups above the table for one second")
	room.drop(cup)
	await frames(35)
	expect(not cup.lifted() and mirror.lifted(),"dropping one keeps the other held")
	g.house.leave()
	await frames(12)
	for act_index in 2:
		var show=preload("res://workshop/runtime/runner.gd").new(false)
		var act:Dictionary=book.acts[act_index]
		show.start(book,act.id)
		var limit:float=act.events[0].seconds
		show.advance(limit-0.1,[])
		expect(show.event_id==act.entry,"timeout not early")
		show.advance(0.2,[])
		expect(show.event_id==["leave","left_early"][act_index],"matching timeout scene")
		show.advance(3,[])
		expect(show.finished and show.result=="fail","timeout reaches failed outcome")
	b.room.leave(false)
	a.room.leave(false)
	b.queue_free()
	a.queue_free()
	for i in 24:
		OS.delay_msec(12)
		await process_frame
	print("Workshop personal props: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
