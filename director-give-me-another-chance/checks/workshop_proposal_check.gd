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
const MouthCheck=preload("res://theatre/mouth_view.gd")
const Part=preload("res://actors/face_pose.gd").Part
const EXTRA=["reverse","slow","vow","forgot","tomorrow","runaway","wait","silent","aside","noise","platform"]
const DIALOGUE_ROUTES={
	"reverse":[["question","我 愿意"]],
	"slow":[["question","我 愿意"],["ask_reverse","慢 一点 好吗"]],
	"vow":[["question","我 愿意"],["ask_reverse","我们 一起 说"]],
	"forgot":[["question","我 忘了 戒指"]],
	"tomorrow":[["question","明天 再 来 吗"]],
	"runaway":[["question","请 等 一下"]],
	"wait":[["question","你 愿意 等 我 吗"]],
	"silent":[],
	"aside":[["question","你 嫁给 我 了 吗"]],
	"noise":[],
	"reverse_yes":[["question","我 愿意"],["ask_reverse","我 愿意"]],
	"partners":[["question","请 等 一下"],["ask_pause_line","换你 问我"],["ask_reverse","慢 一点 好吗"],["ask_slow","一起 吃饭"]],
	"rain":[["question","我 愿意"],["ask_reverse","慢 一点 好吗"],["ask_slow","出去 走走"]],
	"shared_key":[["question","我 愿意"],["ask_reverse","我们 一起 说"],["ask_vow","每天 一起 回家"]],
	"proposal_dawn":[["question","请 等 一下"],["ask_pause_line","我们 一起 说"],["ask_vow","明早 去 看海"]],
	"empty_hands":[["question","我 忘了 戒指"],["ask_forgot","那就 拉钩"]],
	"flowers":[["question","我 忘了 戒指"],["ask_forgot","我 去 找找"],["ask_tomorrow","明天 我 带花"]],
	"different":[["question","你 愿意 等 我 吗"],["ask_wait","明天 再 来 吗"],["ask_tomorrow","再 等 一阵"]]
}
func run():
	var raw=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/proposal.json")).book
	var pkg=P.pack_book(raw)
	if pkg.error!="": push_error(pkg.error);quit(1);return
	book=P.unpack_book(pkg.bytes).book
	var args:=OS.get_cmdline_user_args()
	var cases:Array=["yes","station"]
	if args.has("--branches"): cases=DIALOGUE_ROUTES.keys().filter(func(k):return k not in EXTRA)
	if args.has("--remaining"): cases=EXTRA
	if args.has("--only"): cases=[args[args.find("--only")+1]]
	for route in cases:
		print("Starting ",route)
		await visit(route)
		if fails:break
	print("Workshop proposal: ",count," checks, ",fails," failures")
	quit(int(fails>0))
func drag(part:int,delta:Vector2):
	var body=stage.body
	var start:Vector2=body.controls[part]
	body.begin(part,start)
	for i in 19:
		body.aim_drag(start+delta*(i+1)/19.0)
		await physics_frame
	body.finish()
	await frames(16)
func paint(parts:Array,dy:float,goal:String):
	stage.activate("face")
	await frames(16)
	if not detail.visible or detail.view is MouthCheck:expect(false,"no face");return
	var v=detail.view
	for part in parts:
		var pt:Vector2=v.position+v.ORIGIN+v.ZOOM*v.paint.anchor(v.pose,part)-stage.body.position
		pointer.press(-1,pt)
		pointer.move(-1,pt+Vector2(0,dy))
		pointer.release(-1,pt+Vector2(0,dy))
		await frames(3)
	expect(v.pose.expression_name()==goal,"face: "+v.pose.expression_name()+" wanted "+goal)
	detail.close()
	await frames(10)
func say_line(words:String):
	stage.activate("talk")
	await frames(13)
	if not detail.visible: expect(false,"no mouth");return
	var tokens=words.split(" ")
	for word in tokens: await tap(word)
	for i in tokens.size():
		if not detail.visible:expect(false,"premature close "+words);return
		var v=detail.view
		await pull(v.required_lip())
		expect(v.line.spoken==i+1,"spoken word "+tokens[i]+" "+str([v.line.spoken,v.line.words]))
	await frames(33)
	expect(not detail.visible,"mouth still open: "+words)
func reach(id:String,limit:=190):
	for i in limit:
		if p.runner.event_id==id or p.runner.finished:break
		await physics_frame
	expect(p.runner.event_id==id,"expected "+id+" got "+p.runner.event_id+" score "+str(p.scores.get("kneel"))+" posture "+str([stage.body.kneeling,stage.body.controls[0],stage.body.rig.position,stage.body.rig.expression.expression_name()]))
func visit(route:String):
	h=House.instantiate()
	root.add_child(h)
	var issue=h.launch(book,false,"","",{"role":"lead"})
	if issue!="": push_error(issue);quit(1);return
	p=h.play
	use(h)
	stage.sound.enabled=false
	var body=stage.body
	await door_step(body)
	if DIALOGUE_ROUTES.has(route):
		if route=="noise":
			stage.activate("talk")
			await frames(15)
			await pull(-1)
			await frames(30)
		for line in DIALOGUE_ROUTES[route]:
			await reach(line[0])
			if fails:break
			await say_line(line[1])
			if fails:break
		if not fails: await finish_route(route)
		else:
			h.queue_free()
			await frames(6)
		return
	await bag_step(body)
	await frames(12)
	expect(not detail.visible and p.ensemble.owner(p.items.ring)=="lead","ring in palm")
	if fails:return
	await drag(body.KNEE,Vector2(0,83))
	await drag(0,Vector2(175,-124))
	await paint([Part.LIP_L,Part.LIP_R],-20,"微笑")
	await say_line("你 愿意 嫁给 我 吗")
	await reach("ask_train")
	if fails:return
	if route=="platform":
		await finish_route(route)
		return
	if route=="yes":
		for attempt in 2:
			await say_line("明早 就 走 吗")
			expect(p.runner.event_id=="retry_ask_train","speech alone cannot pass on attempt "+str(attempt))
			await reach("ask_train")
	await paint([Part.LIP_L,Part.LIP_R],20,"平静")
	await paint([Part.BROW_L,Part.BROW_R],-23,"惊讶")
	await say_line("明早 就 走 吗")
	await reach("ask_decision")
	if fails:return
	if route=="yes":
		await say_line("我 陪你 走")
		await reach("ask_heart")
		await drag(1,body.controls[body.CHEST]-body.controls[1])
		await say_line("我 说到 做到")
		await reach("ask_again")
		if fails:return
		await paint([Part.LIP_L,Part.LIP_R],-20,"微笑")
		await say_line("你 愿意 嫁给 我 吗")
	else:
		await say_line("我 等你")
		await reach("ask_signal")
		await drag(1,body.controls[body.HEAD]+Vector2(85,0)-body.controls[1])
		await say_line("一言 为定")
		await reach("ask_wink")
		if fails:return
		await paint([Part.LIP_L,Part.LIP_R],-20,"微笑")
		await paint([Part.UPPER_L],58,"俏皮眨眼")
		await say_line("我 来 接你")
	await finish_route(route)
func finish_route(route:String):
	await reach("end_"+route,3400 if route in EXTRA else 190)
	if OS.get_cmdline_user_args().has("--capture") and route=="yes":
		await frames(32)
		await RenderingServer.frame_post_draw
		var path=ProjectSettings.globalize_path("user://ws_proposal.png")
		expect(root.get_texture().get_image().save_png(path)==OK,"capture")
		print("CAP ",path)
	await frames(220)
	expect(p.runner.result=="end" and not p.runner.assisted,"completed "+route+": "+str(p.runner.result))
	if not fails: print("Reached end_",route)
	h.queue_free()
	await frames(6)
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
	expect(p.runner.event_id=="question","arrival by crossing threshold: "+p.runner.event_id)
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
	expect(p.runner.event_id=="question" and not p.items.ring.lifted(),"cancel leaves item packed")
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
	expect(p.runner.event_id=="question" and p.items.ring.lifted() and p.items.ring.grips[0]==0,"receive actual ring after bag: "+p.runner.event_id)
