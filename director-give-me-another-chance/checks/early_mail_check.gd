extends "res://checks/performance_check.gd"

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	await click("bill")
	await click("perform")
	var run = stage.show_run
	await reach_prop(0,stage.hud.bag_clasp()-stage.body.position)
	await click("bag")
	if not detail.visible:
		quit(1)
		return
	await wait(14)
	for j in 3: await swipe_handle()
	check(letter.lifted() and detail.item==letter and run.state=="door" and run.door_track.step==0,"early bag leaves door intact")
	await wait(12)
	point(Vector2(120,411))
	check(not detail.visible,"click backdrop closes letter")
	await wait(16)
	await reach_prop(1,stage.get_node("Door").KNOCKER)
	await click("enter")
	if not detail.visible:
		quit(1)
		return
	var door = detail.view
	door.press(door.glove)
	door.move(door.handle())
	door.cancel()
	door.press(door.glove)
	door.move(door.glove+Vector2(-140,0))
	door.move(Vector2(130,68))
	check(not door.attached and run.door_track.progress==0,"lost grip needs another press")
	door.cancel()
	await swipe_handle()
	await swipe_handle()
	check(run.state=="walking" and letter.lifted(),"open door with other hand")
	await wait(24)
	await click("talk")
	run.reception.stage_beat(run,25)
	check(run.reception.patience<100 and run.reception.remark_left>0,"audience and patience")
	await wait(4)
	await shot("late-line")
	run.reception.stage_beat(run,30)
	check(run.state=="finale" and run.ending=="cut" and not detail.visible,"cut from closeup")
	await wait(240)
	check(run.state=="review","curtain after cut")
	print("Early mail check: ",errors," failures")
	quit(errors)
