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
func approach(stage):
	var body=stage.body
	var door=stage.get_node("Door")
	var target=door.KNOCKER+door.position-body.position
	var start=body.controls[1]
	body.begin(1,start)
	for i in 32:
		body.aim_drag(start.lerp(target,(i+1)/32.0))
		await physics_frame
	body.finish()
	await wait_frames(12)
	expect(stage.command_at(door.position+door.KNOCKER)=="workshop_door","prompt on second screen "+str([body.controls[1],target,stage.scroll]))
func depress(stage):
	var d=stage.detail
	var view=d.view
	var center=view.position
	d.press(2,center+view.glove)
	d.move(2,center+view.handle())
	d.release(2,center+view.glove,false)
	d.press(2,center+view.glove)
	d.move(2,center+Vector2(130,68))
	expect(view.track.step==1,"depressed knocker")
func push(stage):
	var d=stage.detail
	var point=d.view.position+Vector2(316,68)
	d.move(2,point)
	d.release(2,point,false)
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
	act.opening.pages=2
	for actor in act.opening.actors: actor.x=2302
	act.opening.doors=[{"id":"ring","name":"铜环门","x":2453,"personal":true,"open":false}]
	act.events[0].seconds=75
	act.events[0].routes=[S.route({"kind":"timeout"},"@fail")]
	for order in ["left","right","shared","open"]:
		book.revision+=1
		if order=="shared": act.opening.doors[0].erase("personal")
		if order=="open": act.opening.doors[0].merge({"personal":true,"open":true},true)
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
		var l=h.play.entry
		var r=g.play.entry
		var first=h.play.stage if order=="left" else g.play.stage
		var last=g.play.stage if order=="left" else h.play.stage
		if order=="open":
			expect(l.reached and r.reached and not r.blocked() and is_inf(first.body.wall.x),"initially open")
			host.cancel()
			await wait_frames(25)
			continue
		h.receive(["workshop_live",h.token,h.epoch,"door_result","ring","left",true])
		g.receive(["workshop_live",g.token,g.epoch-1,"door_result","ring","right",true])
		expect(l.blocked() and r.blocked() and first.body.wall.x==2477.5 and last.body.wall.x==2477.5,"fresh walls, forged and stale grants ignored")
		await approach(first)
		await approach(last)
		g.play.stage.activate("workshop_door")
		await wait_frames(18)
		if not g.play.stage.detail.visible: push_error("guest contact rejected");quit(1);return
		g.play.stage.detail.close()
		await wait_frames(14)
		expect(not l.authorized and not r.reached,"guest cancels and can re-open")
		for stage in [first,last]: stage.activate("workshop_door")
		await wait_frames(20)
		if not first.detail.visible or not last.detail.visible: push_error("cannot enter both");quit(1);return
		depress(last)
		depress(first)
		push(first)
		await wait_frames(8)
		expect(is_finite(first.body.wall.x),"wait for panel to move")
		await wait_frames(50)
		expect(is_inf(first.body.wall.x) and not first.detail.visible,"leader passes")
		if order=="shared":
			expect(not last.detail.visible and l.reached and r.reached and is_inf(last.body.wall.x),"legacy shared grant")
		else:
			var trailing=last.workshop_run.entry
			expect(trailing.shadow.visible and trailing.shadow.amount==1 and trailing.blocked() and not trailing.blocked(order),"separate shadow and wall")
			expect(last.detail.visible and trailing.door_track.step==1 and last.body.wall.x==2477.5,"follower still pressing")
			if not last.detail.visible: quit(1);return
			if order=="left": expect(l.authorized,"host must preserve pending guest gesture")
			push(last)
			await wait_frames(65)
			expect(l.reached and r.reached and not l.shadow.visible and not r.shadow.visible and is_inf(last.body.wall.x),"two grants, no ghost "+str([order,l.swings,r.swings,l.reached,r.reached,l.shadow.visible,r.shadow.visible,last.body.wall.x,last.detail.visible,l.authorized,r.waiting,trailing.door_track.step]))
		host.cancel()
		await wait_frames(25)
	a.room.leave();b.room.leave()
	print("Workshop dual door: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
