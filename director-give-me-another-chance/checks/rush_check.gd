extends "res://checks/performance_check.gd"

var tested_bag := false

func swipe_handle() -> void:
	if stage.show_run.entry_step==4 and not tested_bag:
		tested_bag = true
		await wait(60)
		await shot("pressure-bag")
		await wait(170)
		check(stage.show_run.entry_step==3 and stage.show_run.entry_progress==0,"bag closes if ignored")
		await super.swipe_handle()
	await super.swipe_handle()

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	await click("bill")
	await click("perform")
	var run = stage.show_run
	await reach_prop(1,stage.get_node("Door").KNOCKER)
	await click("enter")
	await wait(15)
	await swipe_handle()
	await wait(38)
	await shot("pressure-door")
	await wait(90)
	check(run.entry_step==0 and run.entry_progress==0,"lever springs back after release")
	var v = detail.view
	var base: Vector2 = v.position-stage.body.position
	pointer.press(3,base+v.glove)
	pointer.move(3,base+v.handle())
	pointer.move(3,base+Vector2(130,68))
	check(run.entry_step==0 and run.entry_progress==0,"passing over handle does not pull")
	pointer.release(3,base+v.handle())
	pointer.press(3,base+v.glove)
	pointer.move(3,base+Vector2(130,68))
	pointer.move(3,base+Vector2(316,68))
	pointer.release(3,base+Vector2(316,68))
	check(run.state=="walking" and not detail.visible,"one-stroke L gesture")
	stage._show_menu()
	await click("bill")
	await enter_house(true)
	var page = detail.view
	letter.tear = 1
	letter.pull = 1
	letter.unfold = 1
	page.move_eye(page.cell(0,0))
	await wait(205)
	await shot("pressure-wind")
	await wait(100)
	check(letter.step()==3,"wind gives time to react")
	await wait(133)
	check(letter.step()==2 and page.seen[0][0]==1,"gust preserves memory")
	page.press(page.glove)
	page.move(page.handle())
	page.cancel()
	page.press(page.glove)
	page.move(Vector2(224,205))
	page.cancel()
	check(letter.step()==3,"restore page with glove")
	await wait(173)
	page.press(page.glove)
	page.move(Vector2(223,147))
	await wait(12)
	page.cancel()
	await wait(135)
	check(letter.step()==3,"hold seal against second gust")
	await wait(181)
	check(stage.show_run.reception.urged,"director cue in closeup")
	await shot("pressure-call")
	page.move_eye(page.cell(4,0))
	page.move_eye(page.cell(4,page.rows[4].length()-1))
	await wait(5)
	check(stage.show_run.reception.recoveries==1,"reward reading, not re-opening")
	print("Rush check: ",errors," failures")
	quit(errors)
