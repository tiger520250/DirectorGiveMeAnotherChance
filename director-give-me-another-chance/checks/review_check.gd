extends "res://checks/performance_check.gd"

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	await wait(50)
	await click("bill")
	await click("perform")
	await shot("new-door")
	var run = stage.show_run
	var door = stage.get_node("Door")
	await reach_prop(1,door.KNOCKER)
	await click("enter")
	await wait(15)
	await shot("new-ring")
	await swipe_handle()
	await swipe_handle()
	await wait(48)
	check(not detail.visible and run.state=="walking","ring unlocks and pushes")
	await shot("opened")
	run.reception.stage_beat(run,75)
	await wait(225)
	check(run.state=="review" and run.reception.verdict=="导演喊停","patience exhausted")
	check(not stage.can_pose(),"keep the bow intact")
	await wait(180)
	check(stage.can_pose() and not stage.can_perform(),"return control without restarting the scene")
	var palm: Vector2 = stage.body.controls[0]
	var scores: Dictionary = run.reception.scores.duplicate()
	pointer.press(-1,palm)
	for j in 18:
		pointer.move(-1,palm+Vector2(-2,-6)*(j+1))
		await physics_frame
	check(stage.body.controls[0].distance_to(palm)>45,"drag hand after bow")
	await shot("cut")
	pointer.release(-1,palm+Vector2(-36,-108))
	check(run.reception.scores==scores,"review is final")
	await click("restart")
	check(stage.show_run.state=="bill","choose a script")
	await click("switch_play")
	await click("perform")
	run = stage.show_run
	check(run.proposal(),"select the other play")
	run.expression = "微笑"
	run.finish("yes")
	await wait(289)
	check(run.reception.verdict=="完美演出","perfect verdict")
	await shot("perfect")
	await click("perform")
	check(stage.show_run!=run and stage.show_run.proposal() and stage.show_run.state=="door" and not stage.curtain_call,"retry same play directly")
	stage.show_run.finish("train")
	await wait(265)
	check(stage.show_run.reception.verdict=="分支结局","branch verdict")
	print("Review check: ",errors," failures")
	quit(errors)
