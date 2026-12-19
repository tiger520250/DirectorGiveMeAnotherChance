extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
const ShowDriver = preload("res://workshop/runtime/performance.gd")
const Schema = preload("res://workshop/core/schema.gd")
var failed := false
var count := 0
func _initialize() -> void: call_deferred("run")
func expect(test: bool, message: String) -> void:
	count += 1
	if not test:
		failed = true
		push_error(message)
func frames(n: int) -> void:
	for i in n: await physics_frame
func run() -> void:
	var stage = Stage.instantiate()
	root.add_child(stage)
	var play := ShowDriver.new()
	stage.add_child(play)
	var book: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://checks/support/fixtures/last_cup.json"))
	var error := play.begin(book,true)
	expect(error=="", error)
	if failed: quit(1); return
	await frames(8)
	var body = stage.body
	var props = stage.props
	var cup = play.items.water
	print("hands ",body.controls.slice(0,2)," cup ",cup.position," desk ",play.items.table.top())
	expect(play.runner.event_id=="pick" and not stage.tasks.enabled,"opening")
	body.begin(1,body.controls[1])
	body.aim_drag(cup.position)
	await frames(36)
	body.finish()
	props.offer(1)
	await frames(2)
	print("grip ",body.controls[1]," on ",cup.position," offer ",props.candidate)
	expect(props.candidate==cup,"reach the actual cup")
	props.take()
	await frames(3)
	expect(play.runner.act_id=="cheers" and play.opening.sources.has("lead:props"),"advance through real pickup")
	expect(play.items.water.lifted() and props.bindings.get(1)==play.items.water,"retained cup")
	expect(play.moments.is_empty(),"no synthetic pickup")
	var buttons:Dictionary=stage.buttons()
	var card=play.pose_card
	expect(card.id=="hand" and card.CLEARANCE.encloses(card.CARD),"toast shows the reference in the reserved area")
	var occupied:Array[Rect2]=[]
	for key in ["mode","drop_"+str(play.items.water.name),"turn_"+str(play.items.water.name)]:
		var rect:Rect2=buttons.get(key,Rect2())
		expect(rect.has_area() and not card.CLEARANCE.intersects(rect.grow(6)),"clear action title and progress: "+key)
		expect(stage.command_at(rect.get_center())==key,"click follows moved tool: "+key)
		for other in occupied: expect(not rect.grow(6).intersects(other),"separate tool hit boxes")
		occupied.append(rect)
	if failed: quit(1); return
	body.begin(0,body.controls[0])
	body.aim_drag(Vector2(650,115))
	await frames(50)
	body.finish()
	await frames(43)
	print("raised ",body.controls[0]," head ",body.controls[8]," score ",play.scores," event ",play.runner.event_id)
	expect(play.runner.event_id=="happy","raise triggers response")
	expect(stage.get_node("House").motion.response.turns.get("small",0)>0,"small applause")
	await frames(96)
	expect(play.runner.result=="end","success")
	props.drop_all()
	play.retry()
	await frames(3)
	expect(play.items.water.lifted(),"retry uses opening")
	await frames(607)
	expect(play.runner.event_id=="sad" and stage.get_node("House").motion.response.turns.get("miss",0)>0,"timeout")
	await frames(95)
	expect(play.runner.result=="fail","failure ending")
	play.stop_audio()
	stage.queue_free()
	# The dummy audio driver runs in real time even at fixed FPS.
	var deadline := Time.get_ticks_msec()+250
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	print("Workshop stage ",count," checks: ","FAILED" if failed else "passed")
	quit(1 if failed else 0)
