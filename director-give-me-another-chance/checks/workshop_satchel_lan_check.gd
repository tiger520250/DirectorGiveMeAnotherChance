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
	var host:Exchange=a.room.exchange
	var guest:Exchange=b.room.exchange
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/satchel.json")).book
	book.roles.append({"id":"reader","name":"同伴","control":"player","substitute":false})
	for part in book.acts: part.opening.actors.append(S.actor("reader",1100))
	book.max_players=2
	book.min_players=2
	book.mode="coop"
	var err=host.invite(book)
	if err!="": push_error(err);quit(1);return
	await wait_frames(12)
	guest.accept(book)
	await wait_frames(14)
	host.choose("reader")
	guest.choose("lead")
	await wait_frames(12)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(12)
	host.begin()
	await wait_frames(23)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not g or not h: push_error("could not start");quit(1);return
	var stage=g.play.stage
	var d=stage.detail
	var body=stage.body
	expect(h.play.satchel.key=="" and g.play.satchel.key=="note","owner only")
	expect(not h.play.items.note.visible and not g.play.items.note.visible,"neither can pick up early")
	g._send("bag_input",["note","completed",0])
	await wait_frames(12)
	expect(h.run.event_id=="unpack" and not h.play.items.note.visible,"no early completion")
	var start=body.controls[0]
	body.begin(0,start)
	for f in 38:
		body.aim_drag(start.lerp(stage.hud.bag_clasp()-body.position,(f+1)/38.0))
		await physics_frame
	body.finish()
	await wait_frames(10)
	stage.activate("workshop_bag")
	await wait_frames(13)
	expect(d.visible and h.play.satchel.guest_open=="note","host confirms clasp contact")
	if d.visible:
		var v=d.view
		var c=v.position
		d.press(1,c+v.glove)
		d.release(1,c+v.handle(),false)
		d.press(1,c+v.glove)
		d.move(1,c+Vector2(0,50))
		d.release(1,c+Vector2(0,-110),false)
		d.press(1,c+v.glove)
		d.release(1,c+v.handle(),false)
		d.press(1,c+v.glove)
		d.release(1,c+Vector2(0,-240),false)
	await wait_frames(35)
	expect(h.run.event_id=="read" and g.run.event_id=="read","both advance: "+str([h.run.event_id,g.run.event_id]))
	expect(h.play.ensemble.owner(h.play.items.note)=="lead" and g.play.items.note.lifted(),"both see letter in guest hand")
	expect(d.visible and d.item==g.play.items.note,"guest enters letter view")
	expect(h.play.reading.offered()==h.play.items.note,"host can join reading")
	if h.play.reading.offered(): h.play.stage.detail.open(h.play.items.note)
	await wait_frames(12)
	expect(h.play.stage.detail.item==h.play.items.note and g.play.stage.detail.visible,"shared reading started")
	d.close()
	await wait_frames(24)
	expect(not h.play.stage.detail.visible and h.run.event_id=="open" and g.run.event_id=="open","owner closes shared view, prompt returns on both stages")
	g.house.leave()
	await wait_frames(15)
	b.room.leave(false)
	a.room.leave(false)
	b.queue_free()
	a.queue_free()
	await wait_frames(20)
	print("Workshop satchel LAN: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
