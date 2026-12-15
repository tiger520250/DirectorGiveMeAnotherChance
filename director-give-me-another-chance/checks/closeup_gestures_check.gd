extends "res://checks/performance_check.gd"

func swipe_handle() -> void:
	var v = detail.view
	var step: int = stage.show_run.entry_step
	var p: Vector2 = v.position-stage.body.position
	var from: Vector2 = v.glove
	var grip: Vector2 = v.handle()
	var dest: Vector2 = v.START[step]+v.TRAVEL[step]
	if step==4:
		grip.x += 78
		dest.x += 78
	pointer.press(4,p+from)
	pointer.move(4,p+grip)
	pointer.release(4,p+grip)
	pointer.press(4,p+grip)
	if step==4: check(absf(v.slip_x-(grip.x-78))<1,"edge pickup keeps letter in place")
	for j in 12:
		var pt := grip.lerp(dest,(j+1)/12.0)
		if step==0: pt.x += 58*sin(PI*(j+1)/12.0)
		pointer.move(4,p+pt)
		await physics_frame
		if j==6: await shot("detail"+str(step))
	pointer.release(4,p+dest)
	await wait(3)

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	await click("bill")
	await enter_house(true)
	if detail.item==letter:
		var v = detail.view
		v.press(v.glove)
		v.move(v.handle())
		v.cancel()
		v.press(v.glove)
		for j in 25:
			v.move(Vector2(-267+j*22,-133+j*1.2))
			await physics_frame
			if j==16: await shot("detail5")
		check(letter.step()==1,"tear ends inside tolerance")
		v.move(v.handle())
		v.cancel()
		v.press(v.glove)
		v.move(Vector2(12,-181))
		check(letter.step()==2,"pull")
		v.move(v.handle())
		v.cancel()
		v.press(v.glove)
		v.move(Vector2(235,190))
		check(letter.step()==3,"unfold short of edge")
	print("Gesture check: ",errors," failures")
	quit(errors)
