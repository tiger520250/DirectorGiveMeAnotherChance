extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const P=preload("res://workshop/core/package.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Speech=preload("res://actors/speech.gd")
var count:=0
var fails:=0
var h
var p
var book:Dictionary
func expect(ok:bool,msg:String):
	count+=1
	if not ok:
		fails+=1
		push_error(msg)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
var stage
var detail
var pointer
func use(side):
	stage=side.play.stage
	detail=stage.detail
	pointer=stage.pointer
func swipe(a: Vector2, delta: Vector2, id := -1) -> void:
	var p: Vector2 = detail.view.position + a - stage.body.position
	pointer.press(id,p)
	for j in 12:
		pointer.move(id,p+delta*(j+1)/12)
		await physics_frame
	pointer.release(id,p+delta)
	await frames(3)


func tap(word: String) -> void:
	if not detail.visible: expect(false,"speech closed before "+word);return
	var index: int = detail.view.bubbles.find(word)
	expect(index>=0,"missing bubble "+word)
	if index<0: return
	var at: Vector2 = detail.view.position+detail.view.center(index)-stage.body.position
	pointer.press(1,at)
	pointer.release(1,at)
	await frames(2)
func pull(sign_lip: int) -> void:
	if not detail.visible:expect(false,"closed before lip drag");return
	await swipe(detail.view.ANCHOR+Vector2(0,30*sign_lip),Vector2(0,79*sign_lip),2)
func capture(file:String):
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var path:="user://"+file+".png"
	expect(root.get_texture().get_image().save_png(path)==OK,"capture")
	print(ProjectSettings.globalize_path(path))
func drag_part(body,i:int,delta:Vector2):
	var start:Vector2=body.controls[i]
	body.begin(i,start)
	for j in 24:
		body.aim_drag(start+delta*(j+1)/24.0)
		await physics_frame
	body.finish()
	await frames(5)
var body
func state(label:String):
	print("STEP ",label," ",snappedf(p.runner.total_elapsed,0.01)," ",body.controls[10]," fallen=",body.fallen," wall=",body.wall.x," prompt=",p.task_caption())
func walk(goal:float):
	for cycle in 24:
		if absf(body.rig.position.x-goal)<6 or body.fallen or p.runner.finished: break
		for i in [1,0]:
			var delta:=clampf(goal+(2*i-1)*55-body.feet[i].x,-85,85)
			if absf(delta)>2:
				await drag_part(body,body.FOOT+i,Vector2(delta,0))
				await frames(7)
	await frames(15)
	state("walk "+str(goal))
	return absf(body.rig.position.x-goal)<42 and not body.fallen
func failed(text:String):
	state(text)
	push_error(text+" "+str(body.controls))
	quit(1)
func run():
	var data=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/obstacle_race.json"))
	h=House.instantiate()
	root.add_child(h)
	var issue:String=h.launch(data.book,false)
	if issue!="":push_error(issue);quit(1);return
	p=h.play
	use(h)
	body=stage.body
	stage.sound.enabled=false
	await frames(195)
	state("start")
	var gates:Dictionary=p.entry.challenges.gates
	expect(body.surface_y(445)==688 and body.surface_y(555)==688 and not stage.get_node("Risers").visible,"flat runway")
	if not await walk(870): failed("walk to smile");return
	stage.activate("face")
	await frames(22)
	if not detail.visible: failed("no face view");return
	var v=detail.view
	var mouth:Vector2=v.ORIGIN+v.paint.anchor(v.pose,v.P.LIP_MID)*v.ZOOM
	await swipe(mouth,Vector2(0,25))
	await frames(22)
	if detail.visible: detail.close()
	await frames(82)
	if not gates.smile_gate.passed.has(p.role): failed("smile "+str(p.scores.smile));return
	state("smile")
	if not await walk(1510): failed("walk to pose");return
	var targets=p.pose_card.points
	if targets.size()<2: failed("missing action");return
	for i in 2:
		var to:Vector2=targets[i]+Vector2(body.controls[10].x,0)
		await drag_part(body,i,to-body.controls[i])
	await frames(102)
	if not gates.pose_gate.passed.has(p.role): failed("arm pose "+str([targets,p.scores.wings]));return
	state("fan")
	if not await walk(2280): failed("walk to voice");return
	stage.activate("talk")
	await frames(22)
	if not detail.visible: failed("no speech view");return
	for word in ["让路","我","来","了"]: await tap(word)
	for lip in [-1,1,-1]: await pull(lip)
	expect(not gates.call_gate.passed.has(p.role),"incomplete phrase")
	await pull(1)
	await frames(68)
	if not gates.call_gate.passed.has(p.role): failed("voice");return
	state("call")
	if not await walk(3089): failed("walk to ring");return
	var door=stage.get_node("Door")
	var target:Vector2=door.position+door.KNOCKER-body.position
	await drag_part(body,1,target-body.controls[1])
	var cmd=stage.command_at(door.position+door.KNOCKER)
	if cmd!="workshop_door": failed("ring not reached "+str([target,cmd]));return
	pointer.press(1,target)
	pointer.release(1,target,false)
	await frames(16)
	var d=detail
	if not d.visible: failed("no glove");return
	var view=d.view
	var center=view.position
	d.press(2,center+view.glove)
	d.move(2,center+view.handle())
	d.release(2,center+view.glove,false)
	expect(view.track.step==0 and not view.held,"place then grip")
	d.press(2,center+view.glove)
	d.move(2,center+Vector2(130,68))
	expect(view.track.step==1,"depressed knocker")
	d.move(2,center+Vector2(316,68))
	d.release(2,center+Vector2(316,68),false)
	await frames(63)
	if not p.entry.reached or p.entry.blocked(): failed("door");return
	state("door")
	if not await walk(3740): failed("walk to beam");return
	await drag_part(body,body.CHEST,Vector2(99,147))
	# 横梁到冲线全程拖动，不恢复姿势。
	for cycle in 15:
		if p.runner.finished: break
		var x:float=body.rig.position.x
		for i in [1,0]:
			if body.pinned[i]: await drag_part(body,i,Vector2(0,-62))
			await drag_part(body,i, Vector2(x + 106 + i * 76,658)-body.controls[i])
		await drag_part(body,body.CHEST,Vector2(43,16))
		if p.runner.finished: break
		await drag_part(body,body.HIP,Vector2(38,0))
		for i in 2:
			if not p.runner.finished: await drag_part(body,body.FOOT+i,Vector2(56,0))
		if cycle==0: await capture("workshop_course_crawl")
	await frames(18)
	state("finish")
	expect(p.runner.result=="end" and p.finish_line.steps==[5] and p.finish_line.times[0]>0 and p.finish_line.times[0]<=180,"five checks completed in time "+str([p.finish_line.steps,p.runner.result,p.finish_line.times]))
	await capture("workshop_course_finish")
	h.queue_free()
	await frames(5)
	print("Workshop complete course: ",count," checks, ",fails," failures")
	quit(int(fails>0))
