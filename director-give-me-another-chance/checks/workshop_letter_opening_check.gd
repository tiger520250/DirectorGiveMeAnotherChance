extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const P=preload("res://workshop/core/package.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Speech=preload("res://actors/speech.gd")
var count:=0
var fails:=0
var h
var p
var book:Dictionary
func expect(ok:bool,msg:String):
	count+=1
	if not ok:
		fails+=1
		push_error(msg)
func _initialize(): run.call_deferred()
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
	expect(detail.view.glove.distance_to(target)<0.001,"glove release: "+str([detail.view.glove,target,stage.body.position,detail.view.position]))



func tap(word: String) -> void:
	if not detail.visible: expect(false,"speech closed before "+word);return
	var index: int = detail.view.bubbles.find(word)
	expect(index>=0,"missing bubble "+word)
	if index<0: return
	var at: Vector2 = detail.view.position+detail.view.center(index)-stage.body.position
	pointer.press(1,at)
	pointer.release(1,at)
	await frames(2)
func pull(sign_lip: int) -> void:
	if not detail.visible:expect(false,"closed before lip drag");return
	await swipe(detail.view.ANCHOR+Vector2(0,30*sign_lip),Vector2(0,79*sign_lip),2)
const EXTRA=["truth_letter","ticket_letter","missed","empty_platform","noise","aside","hope","promise","ticket","platform","at_door","silent"]
const ROUTES={
	"truth_letter":[["respond","他 还 活着"],["ask_hope","信 给 你"]],
	"ticket_letter":[["respond","他 把 返程的 车票 留给了 我"],["ask_ticket","信 给 你"]],
	"missed":[["respond","他 不会 回来 了"]],
	"empty_platform":[["respond","我 去 车站 等 他"],["ask_platform","我们 回家 吧"]],
	"noise":[],
	"aside":[["respond","请 等 我"]],
	"hope":[["respond","他 还 活着"]],
	"promise":[["respond","他 还 活着"],["ask_hope","明早 回来"]],
	"ticket":[["respond","他 把 返程的 车票 留给了 我"]],
	"platform":[["respond","他 去 车站 了"]],
	"at_door":[["respond","他 回来 了"]],
	"silent":[],
	"handed":[["respond","信 给 你"]],
	"paper_boat":[["respond","他 把 返程的 车票 留给了 我"],["ask_ticket","只剩 一张"],["ask_one_seat","把票 折成 小船"]],
	"light_on":[["respond","他 回来 了"],["ask_at_door","留盏 灯 吧"]],
	"wrong_door":[["respond","他 回来 了"],["ask_at_door","是我 送信的"]],
	"confess":[["respond","他 还 活着"],["ask_hope","明早 回来"],["ask_promise","我 说谎 了"]],
	"platform_pair":[["respond","他 去 车站 了"],["ask_platform","一起 等到 天亮"]],
	"return_ticket":[["respond","他 把 返程的 车票 留给了 我"],["ask_ticket","把票 退了 吧"]],
	"one_seat":[["respond","他 把 返程的 车票 留给了 我"],["ask_ticket","只剩 一张"],["ask_one_seat","是 他让我坐的"]]
}
func wait_for(id:String,limit:=310):
	for i in limit:
		if p.runner.event_id==id or p.runner.finished: break
		await physics_frame
	expect(p.runner.event_id==id,"expected "+id+", got "+p.runner.event_id)

func speak_phrase(at_event:String,words:String):
	await wait_for(at_event)
	if fails: return
	stage.activate("talk")
	await frames(15)
	if not detail.visible: expect(false,"no mouth at "+at_event);return
	var tokens:=words.split(" ")
	for token in tokens:
		await tap(token)
		if fails:return
	expect(p.runner.event_id==at_event,"only tapped: "+words)
	for i in tokens.size():
		if not detail.visible: expect(false,"closed before speaking "+tokens[i]);return
		var lips=detail.view
		await pull(lips.required_lip())
		expect(lips.line.spoken==i+1,"not spoken: "+tokens[i])
	await frames(35)
	expect(not detail.visible,"mouth stuck: "+words)

func ending(route:String):
	if route=="noise":
		stage.activate("talk")
		await frames(15)
		await pull(-1)
		await frames(30)
	for row in ROUTES[route]:
		await speak_phrase(row[0],row[1])
		if fails: return
	await wait_for("end_"+route,3900 if route in EXTRA else (930 if route=="handed" else 300))
	if route in ["handed","truth_letter","ticket_letter"]: expect(p.ensemble.owner(p.items.note)=="wife","wife must physically receive the letter")
	await frames(210)
	expect(p.runner.result=="end" and not p.runner.assisted,"not a natural finish: "+route)
	if not fails: print("Reached end_",route)

func run():
	var raw=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/last_letter.json")).book
	var pkg=P.pack_book(raw)
	if pkg.error!="": push_error(pkg.error);quit(1);return
	book=P.unpack_book(pkg.bytes).book
	var args:=OS.get_cmdline_user_args()
	var routes:Array=["caught"]
	if args.has("--branches"): routes=ROUTES.keys().filter(func(k):return k not in EXTRA)
	if args.has("--remaining"): routes=EXTRA
	if args.has("--only"): routes=[args[args.find("--only")+1]]
	for route in routes:
		print("Starting ",route)
		await visit(route)
		if fails:break
	print("Workshop letter opening: ",count," checks, ",fails," failures")
	quit(int(fails>0))
func visit(route:String):
	h=House.instantiate()
	root.add_child(h)
	var issue=h.launch(book,false,"","",{"role":"lead"})
	if issue!="":push_error(issue);quit(1);return
	p=h.play
	use(h)
	stage.sound.enabled=false
	var body=stage.body
	await door_step(body)
	await bag_step(body)
	if not detail.visible or detail.item!=p.items.note: push_error("letter unavailable");quit(1);return
	await frames(10)
	await move_hand(Vector2(-350,-133))
	await move_hand(detail.view.handle())
	await move_hand(Vector2(280,-133))
	await frames(8)
	expect(detail.view.letter.step()==1,"seal opened")
	await move_hand(detail.view.handle())
	await move_hand(Vector2(0,-196))
	await frames(8)
	expect(detail.view.letter.step()==2,"removed letter")
	await move_hand(detail.view.handle())
	await move_hand(Vector2(224,205))
	await frames(8)
	expect(detail.view.letter.step()==3,"unfolded paper")
	expect(not p.clues.get("note",{}).has("不会"),"requires actual reading")
	var clue:={"paper_boat":"车票","return_ticket":"车票","one_seat":"车票","ticket":"车票","ticket_letter":"车票","missed":"不会","caught":"不会"}.get(route,"") as String
	if clue!="":
		var pos:=Vector2.ZERO
		for i in detail.view.rows.size():
			var col:int=detail.view.rows[i].find(clue)
			if col>=0:
				pos=detail.view.cell(i,col).lerp(detail.view.cell(i,col+1),0.5)
				break
		expect(pos!=Vector2.ZERO,"missing word: "+clue)
		await swipe(detail.view.gaze,pos-detail.view.gaze)
		await frames(16)
		expect(p.clues.get("note",{}).has(clue),"clue not revealed: "+str(p.clues))
	detail.close()
	await frames(22)
	if ROUTES.has(route):
		await ending(route)
		h.queue_free()
		await frames(6)
		return
	stage.activate("talk")
	await frames(12)
	if not detail.visible:push_error("speech not available");quit(1);return
	for word in ["他","不会","回来","了"]: await tap(word)
	expect(p.runner.event_id=="respond","bubbles alone do not count")
	for lip in [-1,1,-1,1]: await pull(lip)
	await frames(26)
	expect(p.ensemble.jobs.get("wife",{}).get("state")=="acting" and not detail.visible,"wife staggers after speech: "+p.runner.event_id)
	var wife=p.ensemble.actors.wife
	var shoulder=wife.to_local(wife.arms[0].global_position)
	var start=body.controls[1]
	body.begin(1,start)
	for i in 36:
		body.aim_drag(start.lerp(shoulder,(i+1)/36.0))
		await physics_frame
		if p.runner.event_id=="end_caught": break
	body.finish()
	await frames(35)
	expect(p.runner.event_id=="end_caught" and not wife.fallen,"caught: "+str([p.runner.event_id,body.controls[1],shoulder]))
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var path=ProjectSettings.globalize_path("user://letter_opening.png")
		expect(root.get_texture().get_image().save_png(path)==OK,"snapshot")
		print("CAP ",path)
	await frames(190)
	expect(p.runner.result=="end","normal finish")
	h.queue_free()
	await frames(5)
func door_step(body):
	var door=stage.get_node("Door")
	var d=stage.detail
	await frames(20)
	expect(door.visible and is_finite(body.wall.x) and door.swing==0,"initial gate")
	var target=door.KNOCKER+door.position-body.position
	var start=body.controls[1]
	body.begin(1,start)
	for i in 32:
		body.aim_drag(start.lerp(target,(i+1)/32.0))
		await physics_frame
	body.finish()
	await frames(5)
	var cmd=stage.command_at(door.position+door.KNOCKER)
	expect(cmd=="workshop_door","door prompt "+str([cmd,body.controls[1],target,stage.buttons().keys()]))
	stage.pointer.press(1,target)
	stage.pointer.release(1,target,false)
	await frames(6)
	if not d.visible: push_error("entry not opened");quit(1);return
	expect(d.view.kind=="door" and d.view.track==p.entry.door_track,"same glove view")
	d.close()
	await frames(6)
	expect(p.runner.event_id=="knock" and not p.entry.reached,"cancel must not open door")
	stage.activate(cmd)
	await frames(14)
	if not d.visible: push_error("cannot reopen");quit(1);return
	var view=d.view
	var center=view.position
	d.press(2,center+view.glove)
	d.move(2,center+view.handle())
	d.release(2,center+view.glove,false)
	expect(view.track.step==0 and not view.held,"place then grip")
	d.press(2,center+view.glove)
	d.move(2,center+Vector2(130,68))
	expect(view.track.step==1,"depressed knocker")
	d.move(2,center+Vector2(316,68))
	d.release(2,center+Vector2(316,68),false)
	await frames(4)
	expect(not d.visible and p.runner.event_id=="enter" and p.entry.reached,"opens only after push "+str([d.visible,p.runner.event_id,p.entry.door_track.step]))
	expect(is_finite(body.wall.x),"wall waits for door animation")
	await frames(52)
	expect(door.swing==1 and is_inf(body.wall.x) and not p.runner.finished,"must walk through independently")
	expect(not stage.buttons().has("workshop_door") and stage.show_run.state=="","no legacy plot")
	expect(await preload("res://checks/workshop_walk.gd").enter(self,body,278),"cross threshold by dragging feet")
	await frames(18)
	expect(p.runner.event_id=="unpack","arrival by crossing threshold: "+p.runner.event_id)
func bag_step(body):
	var start=body.controls[0]
	body.begin(0,start)
	for i in 38:
		var target=stage.hud.bag_clasp()-body.position
		body.aim_drag(start.lerp(target,(i+1)/38.0))
		await physics_frame
	body.finish()
	await frames(4)
	var target=stage.hud.bag_clasp()-body.position
	expect(stage.command_at(target+body.position)=="workshop_bag","clasp "+str([body.controls[0],target,stage.buttons().keys()]))
	stage.pointer.press(1,target)
	stage.pointer.release(1,target,false)
	await frames(6)
	expect(detail.visible and detail.view.kind=="bag","tap opens bag")
	if not detail.visible: h.queue_free();await frames(3);return
	detail.close()
	await frames(4)
	expect(p.runner.event_id=="unpack" and not p.items.note.lifted(),"cancel leaves item packed")
	stage.activate("workshop_bag")
	await frames(12)
	if not detail.visible: fails+=1;push_error("reopen failed");h.queue_free();return
	var view=detail.view
	var center=view.position
	detail.press(2,center+view.glove)
	detail.release(2,center+view.handle(),false)
	expect(view.track.step==2,"placement is not a pull")
	detail.press(2,center+view.glove)
	detail.move(2,center+Vector2(0,50))
	detail.release(2,center+Vector2(0,-110),false)
	expect(view.track.step==4,"bag open, contents remain")
	detail.press(2,center+view.glove)
	detail.release(2,center+view.handle(),false)
	detail.press(2,center+view.glove)
	detail.release(2,center+Vector2(0,-240),false)
	await frames(10)
	expect(p.runner.event_id=="respond" and p.items.note.lifted() and p.items.note.grips[0]==0,"receive actual letter after bag: "+p.runner.event_id)
