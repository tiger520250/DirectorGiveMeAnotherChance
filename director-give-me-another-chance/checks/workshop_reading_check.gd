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
var stage
var detail
var pointer
func use(side):
	stage=side.play.stage
	detail=stage.detail
	pointer=stage.pointer
func swipe(a: Vector2, delta: Vector2, id := -1) -> void:
	var p: Vector2 = detail.view.position + a - stage.body.position
	pointer.press(id,p)
	for j in 12:
		pointer.move(id,p+delta*(j+1)/12)
		await physics_frame
	pointer.release(id,p+delta)
	await frames(3)


func move_hand(target: Vector2, id := -1) -> void:
	var origin: Vector2 = detail.view.glove
	await swipe(origin,target-origin,id)
	expect(detail.view.glove.is_equal_approx(target),"glove stays at release point")



func tap(word: String) -> void:
	var index: int = detail.view.bubbles.find(word)
	expect(index>=0,"missing bubble "+word)
	if index<0: return
	var at: Vector2 = detail.view.position+detail.view.center(index)
	pointer.press(1,at)
	pointer.release(1,at)
	await frames(2)
func pull(sign_lip: int) -> void:
	await swipe(detail.view.ANCHOR+Vector2(0,30*sign_lip),Vector2(0,79*sign_lip),2)
func run():
	var a=Stage.instantiate()
	var b=Stage.instantiate()
	for s in [a,b]:
		root.add_child(s)
		s.sound.enabled=false
	await frames(55)
	if not a.room.host() or not b.room.join("127.0.0.1"): push_error("join failed");quit(1);return
	await frames(145)
	await perform(a,b,false)
	if errors==0:
		a.room.exchange.cancel()
		await frames(20)
		await perform(a,b,true)
	if errors==0:
		a.room.exchange.cancel()
		await frames(20)
		await private_read(a,b)
	b.room.leave(false)
	a.room.leave(false)
	b.queue_free()
	a.queue_free()
	for i in 24:
		OS.delay_msec(12)
		await process_frame
	print("Workshop reading: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

func perform(a,b,swap:bool):
	var host=a.room.exchange
	var guest=b.room.exchange
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/telegram.json")).book
	var err:String=host.invite(book)
	if err!="": push_error(err);quit(1);return
	await frames(12)
	guest.accept(book)
	await frames(15)
	host.choose("lead" if swap else "keeper")
	guest.choose("keeper" if swap else "lead")
	await frames(12)
	host.confirm(true)
	guest.confirm(true)
	await frames(12)
	host.begin()
	await frames(24)
	var h=b.room.workshop.live if swap else a.room.workshop.live
	var g=a.room.workshop.live if swap else b.room.workshop.live
	use(g)
	expect(not stage.buttons().has("read_together"),"no invitation before open")
	stage.detail.open(g.play.items.note)
	expect(not detail.visible,"cannot inspect from partner hand")
	use(h)
	stage.activate("inspect_Letter")
	await frames(12)
	use(g)
	expect(stage.buttons().has("read_together"),"invited to read")
	stage.activate("read_together")
	await frames(9)
	expect(detail.visible and h.play.stage.detail.visible,"two views")
	if not detail.visible: quit(1);return
	var stale:Array=g.play.reading.remote_page.duplicate(true)
	detail.close()
	await frames(10)
	expect(h.play.stage.detail.visible and stage.buttons().has("read_together"),"companion can leave")
	stage.activate("read_together")
	await frames(8)
	h.play.stage.detail.close()
	await frames(9)
	g.receive(stale)
	expect(not detail.visible and not stage.buttons().has("read_together"),"holder closed, stale packet rejected")
	h.play.stage.activate("inspect_Letter")
	await frames(10)
	stage.activate("read_together")
	await frames(10)
	if not detail.visible: push_error("failed to rejoin");quit(1);return
	use(h)
	await move_hand(Vector2(-350,-133))
	await move_hand(detail.view.handle())
	await move_hand(Vector2(280,-133))
	await frames(8)
	use(g)
	expect(detail.view.letter.step()==1,"holder broke seal")
	await move_hand(detail.view.handle(),3)
	await move_hand(Vector2(0,-196),3)
	await frames(8)
	use(h)
	expect(detail.view.letter.step()==2,"partner extracted paper")
	await move_hand(detail.view.handle())
	await move_hand(Vector2(224,205))
	await frames(8)
	use(g)
	expect(detail.view.letter.step()==3,"unfold visible: "+str([swap,h.play.items.note.unfold,g.play.items.note.unfold,h.play.reading.serial,g.play.reading.received,h.play.understudy.slots,g.play.understudy.slots]))
	await swipe(detail.view.gaze,detail.view.cell(1,0)-detail.view.gaze)
	await frames(9)
	expect(h.play.stage.detail.view.seen[1][0]==1,"eye revealed letter for both")
	expect(h.run.act_id=="letter" and not h.play.partner_clues.get("note",{}).has("车站"),"no credit before clue")
	use(h)
	await swipe(detail.view.gaze,detail.view.cell(3,5)-detail.view.gaze)
	await frames(30)
	use(g)
	expect(h.run.act_id=="reply" and g.run.act_id=="reply","partner sees clue and advances")
	expect((swap or h.play.partner_clues.get("note",{}).has("车站")) and g.play.clues.get("note",{}).has("车站") and h.play.clues.is_empty(),"only designated actor inherits")
	if errors: quit(1);return
	stage.activate("talk")
	await frames(6)
	if swap:
		await tap("等")
		await tap("我")
		await pull(-1)
		await pull(1)
		await frames(40)
		expect(h.run.event_id=="waited" and g.run.event_id=="waited","second cast, free vocabulary alternate ending")
		return
	await tap("别")
	await tap("去")
	await tap("车站")
	await pull(-1)
	await pull(1)
	expect(h.run.event_id=="answer","partial speech ignored")
	await pull(-1)
	await frames(40)
	expect(h.run.event_id=="stopped" and g.run.event_id=="stopped","guest speaks unlocked line")

func private_read(a,b):
	var host=a.room.exchange
	var guest=b.room.exchange
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/telegram.json")).book
	var first=book.acts[0]
	first.opening.props[0].personal=true
	first.opening.props[0].owner="lead"
	first.events[0].routes[0].when.role="lead"
	first.events[1].routes[1].when.role="lead"
	var error:String=host.invite(book)
	if error!="": push_error(error);quit(1);return
	await frames(12)
	guest.accept(book)
	await frames(15)
	host.choose("keeper")
	guest.choose("lead")
	await frames(12)
	host.confirm(true)
	guest.confirm(true)
	await frames(12)
	host.begin()
	await frames(28)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	use(g)
	stage.activate("inspect_Letter")
	await frames(10)
	expect(detail.visible and h.run.event_id=="read","guest opens own copy")
	if not detail.visible: return
	expect(not h.play.stage.buttons().has("read_together"),"personal letter is not an invitation")
	expect(h.play.reading.remote_page.is_empty() and h.play.reading.partner=="" and h.play.reading.private_id=="note","private receipt only; no remote mask, gaze or glove")
	h.play.stage.detail.open(h.play.items.note)
	expect(not h.play.stage.detail.visible,"host cannot open other player copy")
	await move_hand(detail.view.handle())
	await move_hand(Vector2(280,-133))
	await move_hand(detail.view.handle())
	await move_hand(Vector2(0,-196))
	await move_hand(detail.view.handle())
	await move_hand(Vector2(224,205))
	await frames(8)
	expect(detail.view.letter.step()==3 and h.play.items.note.step()==0,"private envelope state isolated")
	expect(h.play.reading.remote_page.is_empty() and h.play.reading.received==1,"no progress updates during private envelope handling")
	await swipe(detail.view.gaze,detail.view.cell(3,5)-detail.view.gaze)
	await frames(28)
	expect(h.run.act_id=="reply" and h.play.partner_clues.get("note",{}).has("车站") and h.play.clues.is_empty(),"private clue advances only recipient")
	if errors: return
	stage.activate("talk")
	await frames(8)
	await tap("我")
	await tap("等")
	await pull(-1)
	await pull(1)
	await frames(34)
	expect(h.run.event_id=="waited" and g.run.event_id=="waited","guest keyword bank actual sequence")
