extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
const Pose = preload("res://actors/face_pose.gd")
const P = Pose.Part
var stage
var detail
var pointer
var pose: Pose
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		print("FAIL ",label)


func wait(n := 3) -> void:
	for j in n: await physics_frame


func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("face-"+key+".png"))==OK,key)


func click(p: Vector2) -> void:
	var world: Vector2 = p-stage.body.position
	pointer.press(-1,world)
	pointer.release(-1,world)
	await wait()


func button(key: String) -> void:
	await click(stage.buttons()[key].get_center())


func local_at(point: Vector2) -> Vector2:
	return detail.view.ORIGIN + detail.view.ZOOM * point


func anchor(part: int) -> Vector2:
	return local_at(detail.view.paint.anchor(pose,part))


func drag(part: int, delta: Vector2, id := -1) -> void:
	var p: Vector2 = detail.view.position+anchor(part)-stage.body.position
	pointer.press(id,p)
	pointer.move(id,p+delta)
	check(detail.view.selected==part,"pick "+str(part))
	pointer.release(id,p+delta)
	await wait()


func check_direct_drag() -> void:
	var view = detail.view
	for i in 2:
		for t in [-0.78,-0.35,0.35,0.78]:
			for part in [P.UPPER_L+i,P.LOWER_L+i]:
				check(view.pick(local_at(view.paint.eyelid(pose,part,t)))==part,"follow lid arc")
		var tip: Vector2 = view.paint.anchor(pose,i)+Vector2(12,0).rotated(view.paint.brow_angle(pose,i))
		check(view.pick(local_at(tip))==i,"brow tip")
	check(view.pick(local_at(Vector2(72,88)))==-1,"nose not draggable")
	check(view.pick(local_at(view.paint.lip(pose,-0.74)))==P.LIP_L,"near corner")
	check(view.pick(local_at(view.paint.lip(pose,0.32)))==P.LIP_MID,"near lip center")
	for change in [59,-60]:
		var start:Vector2=view.position+local_at(view.paint.lip(pose,0,true))-stage.body.position
		pointer.press(4,start)
		pointer.move(4,start+Vector2(0,change))
		check(view.selected==P.JAW and pose.lip_mid==Vector2.ZERO,"direct lower lip drag")
		pointer.release(4,start+Vector2(0,change))
		check(pose.jaw>0.85 if change>0 else pose.jaw==0,"jaw travels both ways")
	var p: Vector2 = view.position+anchor(P.EYE_L)-stage.body.position
	pointer.press(3,p)
	pointer.move(3,p+Vector2(2,1))
	pointer.move(6,p+Vector2(70,20))
	pointer.release(6,p)
	check(view.selected==P.EYE_L and pose.gaze[0]==Vector2.ZERO,"ignore second touch and jitter")
	pointer.move(3,p+Vector2(0,-78))
	check(pose.gaze[0].y< -0.9 and pose.upper[0]==Pose.UPPER_REST,"keep initial feature")
	pointer.release(3,p)
	pose.reset()


func touch_brow() -> void:
	var view = detail.view
	var touch := InputEventScreenTouch.new()
	touch.index = 4
	touch.pressed = true
	touch.position = view.get_global_transform_with_canvas()*anchor(1)
	root.push_input(touch,true)
	var motion := InputEventScreenDrag.new()
	motion.index = touch.index
	motion.position = touch.position+view.get_global_transform_with_canvas().basis_xform(Vector2(-41,24))
	root.push_input(motion,true)
	touch.pressed = false
	touch.position = motion.position
	root.push_input(touch,true)
	await wait()
	check(pose.brows[1].x<0 and pose.brows[1].y>0 and view.selected==-1,"viewport touch drag")


func check_moods() -> void:
	var face := Pose.new()
	check(face.expression_name()=="平静","resting")
	face.jaw=0.38
	face.brows.fill(Vector2(0,-0.7))
	check(face.expression_name()=="惊呼" and face.matches_expression("惊讶"),"surprise variant")
	face.jaw=0.95
	face.upper.fill(0.0)
	face.lower.fill(1.0)
	check(face.expression_name()=="目瞪口呆" and not face.matches_expression("微笑"),"wide eyes and jaw")
	face.reset()
	face.drag(P.LIP_MID,Vector2(0,35))
	check(face.expression_name()=="微笑","smile")
	face.drag(P.JAW,Vector2(0,73))
	check(face.expression_name()=="大笑","laugh")
	face.reset()
	face.drag(P.LIP_L,Vector2(0,45))
	face.drag(P.LIP_R,Vector2(0,45))
	check(face.expression_name()=="难过","sad")
	face.drag(P.BROW_L,Vector2(64,20))
	face.drag(P.BROW_R,Vector2(-64,20))
	check(face.expression_name()=="生气","angry")
	face.reset()
	face.drag(P.JAW,Vector2(0,80))
	check(face.expression_name()=="惊讶","surprised")
	face.reset()
	face.drag(P.EYE_L,Vector2(41,0))
	face.drag(P.EYE_R,Vector2(-41,0))
	check(face.expression_name()=="对眼","crossed eyes")
	face.drag(P.LOWER_L,Vector2(0,-75))
	face.drag(P.UPPER_R,Vector2(0,75))
	check(face.expression_name()=="闭目养神","both eyes shut")


func check_lid_triangles() -> void:
	var view = detail.view
	var paint = view.paint
	for part: int in [P.UPPER_L,P.UPPER_R,P.LOWER_L,P.LOWER_R]:
		pose.reset()
		var other := part+8 if part<P.LOWER_L else part-8
		var still: Vector2 = paint.lid_triangle(pose,other)[1]
		var tip: Vector2 = paint.lid_triangle(pose,part)[1]
		var dy := 24.0 if part<P.LOWER_L else -24.0
		var start: Vector2 = view.position+local_at(tip+Vector2(0,signf(dy)))-stage.body.position
		pointer.press(2,start)
		check(view.selected==part,"grab triangle "+str(part))
		pointer.release(2,start+Vector2(0,dy))
		check(paint.lid_triangle(pose,part)[1].is_equal_approx(tip+Vector2(0,dy/view.ZOOM)),"triangle travels with lid")
		check(paint.lid_triangle(pose,other)[1]==still,"other triangle remains in place")
	pose.reset()


func _run() -> void:
	check_moods()
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	detail = stage.detail
	pointer = stage.pointer
	pose = stage.body.rig.expression
	await wait(6)
	await shot("entry")
	await button("face")
	check(detail.visible and stage.stage_rate==0.4 and stage.buttons().is_empty(),"face modal")
	if not detail.visible:
		quit(1)
		return
	await shot("mirror")
	check_lid_triangles()
	check_direct_drag()
	await drag(P.BROW_L,Vector2(2,-15),4)
	check(pose.brows[0].x==0 and pose.brows[0].y<0,"raise brow without tilt jitter")
	pose.reset()
	await drag(P.BROW_L,Vector2(-32,18))
	await drag(P.BROW_R,Vector2(36,2))
	await drag(P.UPPER_L,Vector2(0,33))
	await drag(P.UPPER_R,Vector2(0,24))
	await drag(P.LIP_L,Vector2(19,6))
	await drag(P.LIP_R,Vector2(-17,4))
	check(pose.expression_name()=="担心","worried pose with narrow eyes")
	await shot("worried")
	pose.reset()
	await drag(P.LOWER_L,Vector2(0,-80),3)
	check(pose.opening(0)==0 and pose.upper[0]==Pose.UPPER_REST and pose.lower[1]==Pose.LOWER_REST,"lower lid independent")
	await drag(P.LOWER_L,Vector2(0,80))
	await drag(P.LOWER_R,Vector2(0,-22))
	check(pose.lower[1]<0.6 and pose.lower[0]==1 and pose.upper[1]==Pose.UPPER_REST,"right lower lid only")
	await drag(P.LIP_MID,Vector2(14,-36),7)
	check(pose.lip_mid.y< -0.8 and pose.corners[0]==Vector2.ZERO and pose.corners[1]==Vector2.ZERO and pose.jaw==0,"independent lip center")
	await shot("lower")
	await click(detail.view.position+Vector2(-326,237))
	await click(detail.view.position+Vector2(326,237))
	check(pose.lip_mid.y< -0.8 and detail.view.selected==-1,"empty sides are inert")
	pose.reset()
	var before: Vector2 = stage.body.rig.position
	await drag(0,Vector2(-59,-39))
	check(pose.brows[0].y<0 and pose.brows[0].x<0 and pose.brows[1]==Vector2.ZERO,"brow independent")
	await touch_brow()
	await drag(2,Vector2(0,85),2)
	check(pose.opening(0)==0 and pose.upper[1]==Pose.UPPER_REST and pose.lower[0]==Pose.LOWER_REST,"wink")
	await drag(2,Vector2(0,-95))
	check(pose.upper[0]==0 and pose.lower[0]==Pose.LOWER_REST,"reopen")
	await drag(4,Vector2(-31,-7))
	var first := pose.gaze[0]
	check(first.x< -0.6 and pose.gaze[1]==Vector2.ZERO,"left pupil only")
	await drag(5,Vector2(70,11))
	check(pose.gaze[1].x>0.8 and pose.gaze[0]==first,"separate gaze")
	await shot("eyes")
	await drag(3,Vector2(0,78),4)
	await drag(6,Vector2(-37,-45))
	check(pose.corners[0].y<0 and pose.corners[1]==Vector2.ZERO,"independent lips")
	await drag(7,Vector2(24,-32))
	await drag(P.LIP_MID,Vector2(0,10))
	await drag(8,Vector2(0,43))
	check(pose.expression_name()=="俏皮眨眼","live verdict")
	check(pose.jaw>0.5 and stage.body.held==-1 and stage.body.rig.position.distance_to(before)<5,"jaw, body isolation")
	await shot("edit")
	await click(detail.BACK.get_center())
	check(not detail.visible and stage.stage_rate==1 and pose.opening(1)==0,"persist")
	await shot("stage")
	await button("skin")
	check(stage.body.rig.skin.face.masked and pose.opening(1)==0 and pose.gaze[0]==first and pose.lip_mid.y>0,"skin preserves pose")
	await button("face")
	await shot("velvet")
	await drag(3,Vector2(0,-75))
	await drag(8,Vector2(0,155))
	await drag(8,Vector2(0,-4))
	check(pose.jaw<1 and pose.jaw>0.9,"reverse after clamp")
	await drag(7,Vector2(-22,95))
	await drag(6,Vector2(10,95))
	await drag(1,Vector2(122,-88))
	await shot("shock")
	await click(detail.BACK.get_center())
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	await button("face")
	check(pose.jaw==0 and pose.lip_mid==Vector2.ZERO and pose.expression_name()=="平静","face reset")
	for i in 2:
		check(pose.gaze[i]==Vector2.ZERO and pose.upper[i]==Pose.UPPER_REST and pose.lower[i]==Pose.LOWER_REST and pose.corners[i]==Vector2.ZERO and pose.brows[i]==Vector2.ZERO,"reset both sides")
	await drag(8,Vector2(0,82))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	detail._input(esc)
	check(not detail.visible and pose.jaw==1,"esc")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(6)
	check(pose.jaw==0,"stage reset")
	await button("room")
	await wait(55)
	await button("face")
	await drag(7,Vector2(20,30),7)
	check(pose.corners[1].y>0,"scroll compensation")
	stage.body._collapse(-1)
	await wait()
	check(not detail.visible and stage.stage_rate==1 and pose.corners[1].y>0,"fall restores clock")
	# 覆盖快闭眼的交集碎片、瞳孔与眼睑相切及两侧独立运动。
	stage._rehearse()
	var sweep = stage.body.rig.expression
	for n in 180:
		var t := n/179.0
		sweep.upper[0] = 0.94*t
		sweep.lower[0] = minf(1.0,sweep.upper[0]+0.061)
		sweep.upper[1] = 0.46*t
		sweep.lower[1] = 1.0-0.48*t
		sweep.gaze[0] = Vector2.RIGHT.rotated(t*TAU*3)
		sweep.gaze[1] = -sweep.gaze[0]
		sweep.changed.emit()
		await process_frame
	print("Face check: ",errors," failures")
	quit(errors)
