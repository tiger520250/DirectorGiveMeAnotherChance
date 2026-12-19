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
	var part:Dictionary=book.acts[0]
	part.opening.pages=2
	part.opening.scenery=["town","pines"]
	part.scenes.append({"id":"inside","name":"入厅","flats":["hall",""],"fly_seconds":1.4})
	var destination:=S.event("inside","欢迎光临")
	destination.routes=[S.route({"kind":"timeout","seconds":30},"@end")]
	part.events=[part.events[0],destination]
	part.events[0].routes=[S.route({"kind":"action","role":"right","ref":"wave","seconds":0.3},destination.id),S.route({"kind":"timeout","seconds":30},"@fail")]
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
	expect(host.can_start(),"ready with transferred scene")
	host.begin()
	await wait_frames(25)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g or not h.play or not g.play: push_error("stage not ready");quit(1);return
	var main=h.play.scenery
	var peer=g.play.scenery
	var before=g.play.stage.body
	expect(main.panels==["town","pines"] and main.panels==peer.panels,"two opening flats after transfer")
	await lift(before)
	for i in 95:
		if peer.progress>0.03 and peer.progress<1.0: break
		await process_frame
	expect(main.scene_key=="inside" and peer.scene_key=="inside","guest gesture advances both: "+str([main.scene_key,peer.scene_key]))
	expect(main.progress<1.0 and peer.progress<1.0 and absf(main.progress-peer.progress)<0.18,"both fly in time")
	expect(peer.offsets.size()==2 and peer.offsets[0]<0 and peer.offsets[1]==0,"only first panel moves")
	await wait_frames(115)
	expect(main.panels==["hall","pines"] and main.panels==peer.panels and main.progress==1.0 and peer.progress==1.0,"independent clients settle on same flats")
	expect(before==g.play.stage.body and h.play.runner.act_epoch==1 and g.play.runner.event_id==destination.id,"same actor and act")
	host.cancel()
	await wait_frames(16)
	a.room.leave();b.room.leave()
	print("Workshop dual scenery: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
