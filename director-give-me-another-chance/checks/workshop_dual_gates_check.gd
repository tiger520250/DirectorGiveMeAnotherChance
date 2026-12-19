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
	var book:=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book as Dictionary
	book.mode="race"
	var act:Dictionary=book.acts[0]
	act.opening.actors[0].x=530
	act.opening.actors[1].x=530
	act.opening.gates=[{"id":"hands","name":"举手门","x":800,"personal":true,"ref":"wave"}]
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
	var l=h.play.entry.challenges.gates.hands
	var r=g.play.entry.challenges.gates.hands
	expect(h.play.stage.body.wall.x==800 and g.play.stage.body.wall.x==800,"two solid gates")
	expect(not l.shadow.visible and not r.shadow.visible,"no duplicate gate at start")
	expect(h.play.pose_card.id=="wave" and g.play.pose_card.id=="wave","local target cards")
	h.receive(["workshop_live",h.token,h.epoch,"challenge_pass","hands","left"])
	g.receive(["workshop_live",g.token,g.epoch-1,"challenge_pass","hands","right"])
	expect(l.passed.is_empty() and r.passed.is_empty(),"guest cannot self-authorize or replay prior act")
	await lift(h.play.stage.body)
	await wait_frames(10)
	expect(l.passed.is_empty(),"stationary hold required")
	await wait_frames(80)
	expect(l.passed.has("left") and not l.passed.has("right") and r.passed==l.passed,"only host qualified "+str([l.passed,r.passed]))
	expect(is_inf(h.play.stage.body.wall.x) and g.play.stage.body.wall.x==800,"guest remains blocked")
	expect(r.shadow.visible and r.shadow.amount==1 and r.main.amount==0 and not l.shadow.visible,"ghost of open opponent gate")
	await lift(g.play.stage.body)
	await wait_frames(105)
	expect(l.passed.size()==2 and r.passed.size()==2 and is_inf(g.play.stage.body.wall.x),"guest independently qualifies "+str([l.passed,r.passed]))
	expect(not l.shadow.visible and not r.shadow.visible,"ghost gone when animations merge")
	host.cancel()
	await wait_frames(25)
	book.mode="coop"
	act.opening.gates[0].personal=false
	book.assets.append({"id":"wink_gate","name":"惊讶","kind":"face","data":{"builtin":"惊讶"}})
	act.opening.gates[0].extra_refs=["wink_gate"]
	book.revision+=1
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
	if not host.can_start(): push_error("shared invitation not ready");quit(1);return
	host.begin()
	await wait_frames(25)
	h=a.room.workshop.live
	g=b.room.workshop.live
	if not h or not g or not h.play or not g.play: push_error("shared stage not ready");quit(1);return
	l=h.play.entry.challenges.gates.hands
	r=g.play.entry.challenges.gates.hands
	expect(l.passed.is_empty() and r.passed.is_empty() and not r.has("shadow"),"fresh shared gate")
	await lift(g.play.stage.body)
	await wait_frames(95)
	expect(l.passed.is_empty() and l.progress==r.progress and r.progress=={"left":0,"right":1},"only guest advances, both doors still closed")
	expect(g.play.task_caption().contains("2/2") and g.play.pose_card.id=="" and r.main.kind=="face" and l.main.kind=="pose","different goals for host and guest")
	h.play.entry.challenges.evaluate([{"kind":"face","role":"left","ref":"wink_gate"}],1.0)
	expect(l.passed.is_empty(),"shared gate cannot combine two partial sequences")
	h.play.entry.challenges.evaluate([{"kind":"face","role":"right","ref":"wink_gate"}],1.0)
	await wait_frames(55)
	expect(l.passed.size()==2 and r.passed==l.passed,"one completed sequence grants both roles")
	expect(is_inf(h.play.stage.body.wall.x) and is_inf(g.play.stage.body.wall.x),"shared passage both ways")
	host.cancel()
	await wait_frames(16)
	a.room.leave();b.room.leave()
	print("Workshop dual gates: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
