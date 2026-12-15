extends "res://checks/performance_check.gd"

func tab(key: String) -> void:
	check(detail.links().has(key),"missing tab "+key)
	if detail.links().has(key): point(detail.links()[key].get_center())
	await wait(5)
	check(detail.visible and stage.stage_rate==0.4,"stay in detail")

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	await wait(4)
	await click("bill")
	await shot("tickets")
	await enter_house(true)
	check(detail.item==letter and letter.lifted(),"open the same letter directly from bag")
	point(detail.BACK.get_center())
	await wait(6)
	var run = stage.show_run
	await click("pause_show")
	var prev: float = run.reception.elapsed
	await wait(32)
	check(not stage.can_perform() and prev==run.reception.elapsed and stage.sound.stream_paused,"pause freezes play")
	await shot("break")
	await click("resume_show")
	check(stage.can_perform() and not stage.sound.stream_paused and letter.lifted(),"resume same pose")
	point(stage.body.controls[stage.body.HEAD]+stage.body.position)
	await wait(5)
	check(stage.buttons().has("near:face"),"head shortcut")
	await shot("head")
	await click("near:face")
	await tab("letter")
	letter.tear=1
	letter.pull=1
	letter.unfold=1
	for i in range(1,5):
		for j in letter.lines[i-1].length(): detail.view.move_eye(detail.view.cell(i,j))
	await wait(16)
	await shot("page")
	await tab("talk")
	var v = detail.view
	for word in ["他","不会","回来","了"]:
		var i: int = v.bubbles.find(word)
		if i>=0: point(v.position+v.center(i))
	var lip: Vector2 = v.position+Vector2(0,-27)-stage.body.position
	pointer.press(3,lip)
	pointer.move(3,lip-Vector2(0,76))
	pointer.release(3,lip)
	await wait(4)
	await shot("words")
	await tab("face")
	await tab("talk")
	check(detail.view.line.words.size()==4 and detail.view.line.spoken==1 and run.state=="scene" and not run.pending_line,"preserve the line until return")
	point(detail.BACK.get_center())
	await wait(10)
	check(not detail.visible and not run.pending_line and stage.stage_rate==1,"unfinished phrase is not submitted")
	print("Stage UI check: ",errors," failures")
	quit(errors)
