extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
var stage
var letter
var pointer
var detail
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	if ok: return
	errors += 1
	print("FAIL ", msg)


func wait(n: int) -> void:
	for i in n: await physics_frame


func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty(): return
	await process_frame
	RenderingServer.force_draw()
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path)==OK, key)


func click(key: String) -> void:
	if not stage.buttons().has(key):
		check(false, "missing " + key)
		return
	var p: Vector2 = stage.buttons()[key].get_center() - stage.body.position
	pointer.press(-1,p)
	pointer.release(-1,p)
	await wait(52 if key in ["enter","restart","perform","desk","bill","leave_bill","start"] else 4)
	if key in ["bill","start"]: await wait(20)


func speak_line(v) -> void:
	var count: int = v.line.words.size()
	for i in count:
		var side: int = v.required_lip()
		var lip: Vector2 = v.position+Vector2(0,19+side*40)-stage.body.position
		pointer.press(3,lip)
		pointer.move(3,lip+Vector2(0,side*76))
		pointer.release(3,lip+Vector2(0,side*76))
		await wait(5)
	await wait(16)
	check(not detail.visible,"spoken line closes on its own")

func swipe_handle() -> void:
	var v = detail.view
	var p: Vector2 = v.position-stage.body.position
	var start: Vector2 = v.glove
	var grip: Vector2 = v.handle()
	var dest: Vector2 = v.START[v.track.step]+v.TRAVEL[v.track.step]
	pointer.press(4,p+start)
	for i in 8:
		pointer.move(4,p+start.lerp(grip,(i+1)/8.0))
		await physics_frame
	pointer.release(4,p+grip)
	pointer.press(4,p+grip)
	for i in 8:
		pointer.move(4,p+grip.lerp(dest,(i+1)/8.0))
		await physics_frame
	pointer.release(4,p+dest)
	await wait(3)


func reach_prop(hand: int, target: Vector2) -> void:
	var from: Vector2 = stage.body.controls[hand]
	pointer.press(3,from)
	for j in 22:
		pointer.move(3,from.lerp(target,(j+1)/22.0))
		await physics_frame
	pointer.release(3,target)
	await wait(6)
	check(not detail.visible,"contact alone does not open a closeup")


func enter_house(stay_in_letter := false) -> void:
	if stage.show_run.state=="review": await click("restart")
	check(stage.show_run.state=="bill" and not stage.can_perform(),"confirm script first")
	await click("perform")
	await shot("knock")
	check(stage.command_at(Vector2(890,401))=="","door corners stay available for dragging")
	var door = stage.get_node("Door")
	point(door.KNOCKER)
	check(stage.show_run.state=="door" and not detail.visible,"no remote door interaction")
	await reach_prop(1,door.KNOCKER)
	check(stage.buttons().has("enter"),"hand on knocker")
	await shot("invited")
	point(stage.buttons()["enter"].get_center())
	await wait(4)
	await shot("unfold")
	await wait(20)
	await shot("lever")
	await swipe_handle()
	point(detail.BACK.get_center())
	await click("enter")
	check(stage.show_run.entry_step==1,"handle stays depressed")
	await swipe_handle()
	check(not detail.visible,"door closes on completed push")
	await wait(14)
	await shot("swing")
	await wait(21)
	check(stage.show_run.state=="walking" and absf(stage.body.rig.position.x-752)<3 and stage._travel==0,"no auto walk")
	for i in 12:
		var p: Vector2 = stage.body.controls[stage.body.KNEE+i%2]
		pointer.press(-1,p)
		for j in 15:
			pointer.move(-1,p+Vector2(8*(j+1),0))
			await physics_frame
		pointer.release(-1,p+Vector2(120,0))
		await wait(12)
		if i==5: await shot("threshold")
		if stage.show_run.state=="scene": break
	await wait(24)
	check(stage.show_run.state=="scene" and stage.scroll>0 and not letter.visible,"manual entrance")
	await shot("inside")
	await reach_prop(0,stage.hud.bag_clasp()-stage.body.position)
	check(stage.buttons().has("bag"),"hand on clasp")
	await shot("ready-bag")
	if not stage.buttons().has("bag"):
		quit(1)
		await physics_frame
	await click("bag")
	await wait(16)
	await shot("buckle")
	await swipe_handle()
	await swipe_handle()
	await shot("satchel")
	await swipe_handle()
	if stage.show_run.proposal():
		check(not detail.visible and stage.show_run.ring.grips.has(0),"automatic exit with ring in touching hand")
	else:
		check(detail.visible and detail.item==letter and letter.grips.has(0),"direct handoff into letter")
		await wait(13)
		await shot("direct-letter")
		if stay_in_letter: return
		point(detail.BACK.get_center())
	await wait(8)
	if stage.show_run.proposal():
		check(stage.show_run.ring.lifted() and not letter.visible,"ring replaces letter")
	else:
		check(letter.lifted() and stage.buttons().has("inspect_Letter") and not stage.buttons().has("bag"),"single letter in palm")


func point(screen: Vector2) -> void:
	var p: Vector2 = screen-stage.body.position
	pointer.press(-1,p)
	pointer.release(-1,p)


func scripted_take() -> void:
	await enter_house()
	point(letter.position+stage.body.position)
	check(detail.item==letter,"tap the held letter to reopen")
	letter.tear = 1
	letter.pull = 1
	letter.unfold = 1
	for i in range(1,5):
		for j in letter.lines[i-1].length():
			detail.view.move_eye(detail.view.cell(i,j))
	await wait(4)
	point(detail.BACK.get_center())
	await wait(4)
	check(stage.show_run.read_letter,"read the actual final line")
	await click("talk")
	var v = detail.view
	for word in ["他","不会","回来","了"]:
		var i: int = v.bubbles.find(word)
		check(i>=0,word)
		if i>=0: point(v.position+v.center(i))
	await wait(12)
	check(stage.show_run.spoken=="" and stage.show_run.state=="scene","silent composing")
	await speak_line(v)
	await wait(38)
	check(stage.show_run.state=="swoon","react on spoken line")
	var palm: Vector2 = stage.body.controls[1]
	pointer.press(-1,palm)
	for j in 39:
		var target: Vector2 = stage.partner.body.to_local(stage.partner.body.arms[0].global_position)
		pointer.move(-1,palm.lerp(target,(j+1)/39.0))
		await physics_frame
	pointer.release(-1,stage.body.controls[1])
	await wait(20)
	check(stage.show_run.ending=="caught","free hand at shoulder")
	await shot("caught")
	await wait(240)
	check(stage.show_run.state=="review","curtain after rescue")
	await shot("saved")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	await wait(5)
	await shot("foyer")
	await click("bill")
	await shot("bill")
	await enter_house()
	await click("prompt")
	check(not stage.buttons().has("exchange"),"no handoff button")
	await click("talk")
	var mouth = detail.view
	for word in ["信","给","你"]:
		var index: int = mouth.bubbles.find(word)
		check(index>=0,"offer word: "+word)
		if index>=0: point(mouth.position+mouth.center(index))
	await speak_line(mouth)
	for i in 520:
		await physics_frame
		if stage.show_run.ending!="": break

	check(stage.show_run.ending=="handed","handoff")
	await wait(245)
	check(stage.show_run.state=="review","curtain")
	await shot("review")
	await enter_house()
	stage.say("他还活着",2,true)
	await wait(8)
	check(stage.partner.reply=="那他什么时候回来？" and stage.show_run.prompts==0,"improvise")
	stage.say("他不会回来了",2,true)
	await wait(305)
	check(stage.show_run.ending=="missed","unassisted fall")
	await wait(241)
	await scripted_take()
	await click("leave_bill")
	await click("start")
	await wait(52)
	check(stage.can_perform() and not stage.partner.take.book and stage.props.items.size()==5,"restore rehearsal")
	print("Performance check: ",errors," failures")
	quit(errors)
