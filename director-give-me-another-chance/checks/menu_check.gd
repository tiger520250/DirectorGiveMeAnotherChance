extends "res://checks/performance_check.gd"

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	var b = stage.body
	await wait(76)
	await shot("marquee")
	var original: int = stage.skin_index
	var palm: Vector2 = b.controls[1]
	pointer.press(2,palm)
	check(pointer.selected==1,"catch the moving palm")
	var goal := palm+Vector2(108,-160)
	for i in 26:
		pointer.move(2,palm.lerp(goal,(i+1)/26.0))
		await physics_frame
	check(b.held==1 and b.controls[1].distance_to(palm)>80,"drag live hand")
	await shot("grip")
	await wait(322)
	check(b.held==1,"no timeout during drag")
	pointer.release(2,goal)
	await wait(12)
	var posed: Vector2 = b.controls[1]
	await wait(208)
	check(posed.distance_to(b.controls[1])<10 and original==stage.skin_index,"pose holds and no accidental costume switch")
	await wait(144)
	check(posed.distance_to(b.controls[1])>45 and pointer.focused<0,"resume automatically")
	await shot("resume")
	var head: Vector2 = b.controls[b.HEAD]
	pointer.press(-1,head)
	pointer.move(-1,head+Vector2(-50,0))
	await wait(5)
	check(b.held==b.HEAD,"mouse grabs head")
	pointer.release(-1,head+Vector2(-50,0))
	await click("skin")
	check(stage.skin_index!=original,"costume ticket")
	await shot("costume")
	await click("guide")
	check(stage.guide and not b.is_physics_processing(),"pause under guide")
	await click("close")
	await click("bill")
	check(stage.show_run.state=="bill" and b.is_physics_processing() and not stage.can_perform(),"pose before confirming without starting play")
	var wave: Vector2 = b.controls[0]
	var travel := 0.0
	for i in 45:
		await physics_frame
		travel = maxf(travel,wave.distance_to(b.controls[0]))
	check(travel>10,"playbook actor waves")
	palm = b.controls[1]
	goal = palm+Vector2(95,-132)
	pointer.press(-1,palm)
	for i in 20:
		pointer.move(-1,palm.lerp(goal,(i+1)/20.0))
		await physics_frame
	check(b.held==1 and b.controls[1].distance_to(palm)>70,"pose on playbook")
	pointer.release(-1,goal)
	await wait(10)
	posed = b.controls[1]
	await click("switch_play")
	check(stage.show_run.proposal() and b.controls[1].distance_to(posed)<10,"switch script keeps pose")
	await wait(345)
	check(b.controls[1].distance_to(posed)>40 and pointer.focused<0,"resume on playbook")
	await click("leave_bill")
	await click("start")
	await wait(55)
	check(stage.can_perform() and absf(b.rig.position.x-752)<3,"clean hand-off to rehearsal")
	print("Menu check: ",errors," failures")
	quit(errors)
