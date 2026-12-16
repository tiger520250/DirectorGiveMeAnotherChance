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
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path)==OK, key)


func click(key: String) -> void:
	if stage.buttons().has("near:"+key): key = "near:"+key
	if not stage.buttons().has(key):
		check(false, "missing " + key)
		return
	var p: Vector2 = stage.buttons()[key].get_center() - stage.body.position
	pointer.press(-1,p)
	pointer.release(-1,p)
	await wait(52 if key in ["room","desk"] else 4)


func swipe(a: Vector2, delta: Vector2, id := -1) -> void:
	var p: Vector2 = detail.view.position + a - stage.body.position
	pointer.press(id,p)
	for j in 12:
		pointer.move(id,p+delta*(j+1)/12)
		await physics_frame
	pointer.release(id,p+delta)
	await wait(3)


func move_hand(target: Vector2, id := -1) -> void:
	var origin: Vector2 = detail.view.glove
	await swipe(origin,target-origin,id)
	check(detail.view.glove.is_equal_approx(target),"glove stays at release point")


func back() -> void:
	var p: Vector2 = detail.BACK.get_center() - stage.body.position
	pointer.press(-1,p)
	pointer.release(-1,p)
	await wait(3)
	check(not detail.visible and stage.stage_rate==1.0,"restore stage")


func grab() -> void:
	var p: Vector2 = stage.body.controls[1]
	var target: Vector2 = letter.position
	pointer.press(-1,p)
	for j in 22:
		pointer.move(-1,p.lerp(target,(j+1)/22.0))
		await physics_frame
	pointer.release(-1,target)
	await wait(8)
	if not stage.props.automatic:
		check(not letter.lifted(),"unexpected automatic grip")
		await click("take")
	check(letter.lifted() and not detail.visible, "held without opening")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	letter = stage.props.get_node("Letter")
	pointer = stage.pointer
	detail = stage.detail
	await wait(8)
	await click("room")
	for i in 4:
		var row: Vector2 = stage.hud.ticket_transform() * Vector2(125,123+i*48)
		check(stage.command_at(row)=="task"+str(i),"prop room ticket " + str(i))
	await shot("mail-room")
	await click("desk")
	check(not stage.buttons().has("inspect_Letter"),"button before pickup")
	await shot("mail-desk")
	await grab()
	await shot("mail-button")
	await click("inspect_Letter")
	check(detail.visible, "open button")
	if not detail.visible:
		quit(1)
		return
	await shot("mail-seal")
	check(detail.view.position == Vector2(800,450),"centered")
	check(detail.view.glove.x < -300,"glove beside envelope")
	var hand: Vector2 = detail.view.glove+detail.view.position-stage.body.position
	pointer.press(5,hand)
	check(detail.view.gesture == detail.view.HAND,"closed glove")
	pointer.move(6,hand+Vector2(200,0))
	check(letter.tear == 0,"ignore second finger")
	await wait(3)
	pointer.release(5,hand,true)
	check(detail.view.gesture == -1,"open on cancel")
	var clock: float = stage.body.clock
	await wait(30)
	check(absf(stage.body.clock-clock-0.2)<0.01, "stage clock")
	await swipe(Vector2(0,0),Vector2(500,0))
	check(letter.tear==0 and stage.body.held==-1,"ignore unrelated drag")
	await swipe(detail.view.handle(),Vector2(240,0),2)
	check(letter.tear == 0,"arrow is not a draggable glove")
	await move_hand(Vector2(-350,20),2)
	check(letter.tear == 0,"free movement away from tab")
	await move_hand(detail.view.handle(),2)
	var tab: Vector2 = detail.view.glove+detail.view.position-stage.body.position
	pointer.press(2,tab)
	pointer.move(2,tab+Vector2(240,0))
	await wait(3)
	await shot("mail-grip")
	pointer.release(2,tab+Vector2(240,0))
	var saved: float = letter.tear
	check(saved>0 and saved<1,"partial tear")
	await back()
	await click("drop_Letter")
	await wait(55)
	check(letter.tear==saved and not stage.buttons().has("inspect_Letter"),"retain on drop")
	await click("mode")
	await grab()
	await click("inspect_Letter")
	if not detail.visible:
		quit(1)
		return
	check(detail.view.glove == detail.view.HAND_DOCK,"reopen beside envelope")
	await move_hand(Vector2(-350,-133))
	await move_hand(detail.view.handle())
	await move_hand(Vector2(280,-133))
	check(letter.step()==1,"tear")
	await shot("mail-open")
	await swipe(detail.view.handle(),Vector2(0,-125))
	check(letter.pull==0,"only glove can pull")
	await move_hand(detail.view.handle(),3)
	await move_hand(Vector2(0,-196),3)
	check(letter.step()==2,"pull")
	await shot("mail-fold")
	await move_hand(detail.view.handle())
	await move_hand(Vector2(224,205))
	check(letter.step()==3,"unfold")
	await move_hand(detail.view.HAND_DOCK)
	await shot("mail-masked")
	await swipe(Vector2(-210,-105),Vector2(444,0))
	check(detail.view.seen.all(func(row): return not row.has(1)),"paper cannot reveal text")
	var target: Vector2 = detail.view.cell(2,10)
	await swipe(detail.view.gaze,target-detail.view.gaze,3)
	check(detail.view.seen[2][10]==1 and detail.view.seen[2][0]==0,"out of order")
	await back()
	await click("inspect_Letter")
	check(detail.view.seen[2][10]==1 and detail.view.seen[2][0]==0,"selective memory")
	for i in detail.view.rows.size():
		var left: Vector2 = detail.view.cell(i,0)
		await swipe(detail.view.gaze,left-detail.view.gaze)
		var right: Vector2 = detail.view.cell(i,detail.view.rows[i].length()-1)
		await swipe(detail.view.gaze,right-detail.view.gaze,5)
		if i==2:
			await swipe(detail.view.gaze,detail.view.cell(2,6)-detail.view.gaze)
			await shot("mail-read")
	check(detail.visible and detail.view.finished(),"last word stays on the page while the ink clears")
	await wait(36)
	check(not detail.visible and stage.stage_rate==1.0,"full first read closes letter")
	await click("inspect_Letter")
	await wait(18)
	check(detail.visible and detail.view.finished(),"reread stays open")
	await shot("mail-done")
	pointer.press(4,detail.view.position+detail.view.gaze-stage.body.position)
	stage.body._collapse(-1)
	await wait(3)
	check(not detail.visible and not letter.lifted() and detail.finger==-10 and stage.stage_rate==1.0,"stumble")
	check(letter.step()==3,"letter preserved after fall")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	check(letter.tear==0 and letter.pull==0 and letter.unfold==0 and stage.body.reading_memory.is_empty(), "reset")
	print("Letter check: ",errors," failures")
	quit(errors)
