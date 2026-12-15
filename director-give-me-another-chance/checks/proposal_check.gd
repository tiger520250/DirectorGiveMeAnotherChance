extends "res://checks/story_routes_check.gd"
const P = preload("res://actors/face_pose.gd").Part

func makeup(parts: Array, dy: float, expected: String) -> void:
	await click("face")
	var v = detail.view
	for part in parts:
		var p: Vector2 = v.position+v.ORIGIN+v.ZOOM*v.paint.anchor(v.pose,part)-stage.body.position
		pointer.press(-1,p)
		pointer.move(-1,p+Vector2(0,dy))
		check(v.selected==part,"face drag "+str(part))
		pointer.release(-1,p+Vector2(0,dy))
		await wait(3)
	check(v.pose.expression_name()==expected,"wanted "+expected+" got "+v.pose.expression_name())
	await shot("mirror-"+expected)
	point(detail.BACK.get_center())
	await wait(6)

func drag_part(part: int, delta: Vector2) -> void:
	var start: Vector2 = stage.body.controls[part]
	pointer.press(-1,start)
	for j in 19:
		pointer.move(-1,start+delta*(j+1)/19.0)
		await physics_frame
	pointer.release(-1,start+delta)
	await wait(15)

func propose() -> void:
	await click("talk")
	var v = detail.view
	for word in ["你","愿意","嫁给","我","吗"]:
		var i: int = v.bubbles.find(word)
		check(i>=0,word)
		if i>=0: point(v.position+v.center(i))
	await speak_line(v)
	await wait(30)

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	pointer = stage.pointer
	detail = stage.detail
	letter = stage.props.get_node("Letter")
	await wait(5)
	await click("bill")
	await click("switch_play")
	await shot("proposal-bill")
	await click("turn_page")
	check(stage.show_run.page==1 and not stage.can_perform(),"second sheet")
	await shot("proposal-page")
	await enter_house()
	var run = stage.show_run
	await propose()
	check(run.suggested=="wait" and run.reception.crowd=="laugh" and run.reception.director=="frown","premature proposal")
	await shot("proposal-laugh")
	await drag_part(stage.body.KNEE,Vector2(0,83))
	await drag_part(0,Vector2(175,-124))

	check(run.offering(),"presented ring")
	check(stage.body.rig.expression.expression_name()=="平静","neutral start")
	await propose()
	check(run.ending=="" and run.suggested=="wait","flat expression cannot skip to ending")
	await makeup([P.LIP_L,P.LIP_R],-20,"微笑")
	await propose()
	check(run.suggested=="train" and run.state=="scene","departure interrupts proposal")
	await shot("train")
	await reply("明早 就 走 吗")
	check(run.suggested=="train","speech alone is not surprise")
	await makeup([P.LIP_L,P.LIP_R],20,"平静")
	await makeup([P.BROW_L,P.BROW_R],-23,"惊讶")
	await reply("明早 就 走 吗")
	check(run.suggested=="decision","react to departure")
	var stay := OS.get_cmdline_user_args().has("stay")
	var body = stage.body
	if stay:
		await reply("我 等你")
		await drag_part(1,body.controls[body.HEAD]+Vector2(85,0)-body.controls[1])
		check(run.missing_action()=="","raise free palm: "+run.missing_action())
		await reply("一言 为定")
		await makeup([P.LIP_L,P.LIP_R],-20,"微笑")
		await makeup([P.UPPER_L],58,"俏皮眨眼")
		await reply("我 来 接你")
		check(run.ending=="station" and run.reception.recovered,"station promise")
	else:
		await reply("我 陪你 走")
		await reply("我 说到 做到")
		check(run.suggested=="heart","promise requires hand on heart")
		await drag_part(1,body.controls[body.CHEST]-body.controls[1])
		check(run.missing_action()=="","palm over chest: "+run.missing_action())
		await shot("heart")
		await reply("我 说到 做到")
		await makeup([P.LIP_L,P.LIP_R],-20,"微笑")
		await propose()
		check(run.ending=="yes" and run.reception.recovered,"second chance")
	await shot("proposal-yes")
	await wait(245)
	check(run.state=="review" and run.reception.scores.size()==4,"scorecard")
	await shot("proposal-report")
	await click("leave_bill")
	await click("start")
	await wait(56)
	check(not stage.props.has_node("Ring") and stage.props.items.size()==5 and not stage.partner.take.book,"clean exit")
	print("Proposal check: ",errors," failures")
	quit(errors)
