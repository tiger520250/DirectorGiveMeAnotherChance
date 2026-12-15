extends "res://checks/performance_check.gd"

func reply(text: String) -> void:
	await click("talk")
	if not detail.view:
		check(false,"no mouth: "+text)
		return
	var mouth = detail.view
	for word in text.split(" "):
		var i: int = mouth.bubbles.find(word)
		if i<0 or not mouth.line.known.has(word):
			check(false,"unavailable word: "+word+" in "+text)
			detail.close()
			return
		point(mouth.position+mouth.center(i))
	await speak_line(mouth)
	await wait(4)

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	await click("bill")
	await enter_house(true)
	var run = stage.show_run
	letter.tear = 1
	letter.pull = 1
	letter.unfold = 1
	detail.view.move_eye(detail.view.cell(1,0))
	detail.view.move_eye(detail.view.cell(1,4))
	detail.close()
	await reply("他 还 活着")
	check(run.suggested=="hope" and not run.read_letter,"partial read starts a follow-up")
	await click("talk")
	check(not detail.view.line.known.has("不会"),"last line still hidden")
	detail.close()
	await reply("明早 回来")
	check(run.suggested=="promise" and run.reception.cue_id=="ask:promise","new beat after promise")
	await reply("信 给 你")
	for i in 520:
		await physics_frame
		if run.handed: break
	check(run.handed and run.ending=="truth_letter","letter reveals the lie after handoff")
	await wait(248)
	await click("perform")
	await click("switch_play")
	await enter_house()
	run = stage.show_run
	await reply("我 愿意")
	check(run.suggested=="reverse","partner asks first")
	await reply("我们 一起 说")
	check(run.suggested=="vow","second question")
	await reply("每天 一起 回家")
	check(run.ending=="shared_key" and run.state=="finale","shared key finale")
	print("Story routes check: ",errors," failures")
	quit(errors)
