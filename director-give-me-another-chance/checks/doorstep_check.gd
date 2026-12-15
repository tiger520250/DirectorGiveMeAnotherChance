extends "res://checks/performance_check.gd"

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	for second in [false,true]:
		stage._rehearse()
		var run = stage.show_run
		run.book = run.SECOND if second else run.FIRST
		run.begin()
		await wait(21)
		point(stage.flies.lamp)
		check(not stage.flies.lamp_on,"dim lamp")
		await click("face")
		check(detail.visible,"mirror before knock")
		point(detail.BACK.get_center())
		await click("talk")
		var v = detail.view
		if not v:
			quit(errors+1)
			return
		for word in (["是","我"] if second else ["我","来","送信"]):
			var j: int = v.bubbles.find(word)
			check(j>=0,word)
			if j>=0: point(v.position+v.center(j))
		await wait(12)
		await speak_line(v)
		await wait(92)
		check(stage.offstage and stage.subtitle.contains("听出来" if second else "他的信"),"script-specific answer: "+stage.subtitle)
		check(run.state=="door" and run.spoken.is_empty() and run.entry_step==0,"no story skip")
		await shot("outside"+str(int(second)))
		if second: break
		stage._show_menu()
		await click("bill")
		await enter_house()
		stage.show_run.finish("silent")
		await wait(288)
		check(stage.curtain_call!=null and stage._pending.is_empty(),"on-stage finale")
		var words: String = stage.subtitle
		point(Vector2(178,848))
		point(Vector2(1400,770))
		check(stage.subtitle==words and pointer.selected<0 and stage.show_run.prompts==0,"no audience or director input")
		await shot("bow")
		await wait(115)
		await shot("standing")
	print("Doorstep check: ",errors," failures")
	quit(errors)
