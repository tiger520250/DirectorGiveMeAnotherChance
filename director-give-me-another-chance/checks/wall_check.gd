extends "res://checks/dance_check.gd"

# 持续把手向障碍内拖，监视整个动作期间的关节跳变，不能只验证松手后的姿势。
func brace(x:float,low:bool) -> void:
	if low: body.wall.set_beam(x+88,x+332,575)
	else: body.wall.set_gate(x+88)
	stage.tasks.set_physics_process(false)
	body.reset_pose(x)
	await wait(10)
	var origin:=body.controls[1]
	body.begin(1,origin)
	var peak:=0.0
	var jitter:=0.0
	for i in 130:
		var prev:=body.controls[Body.ELBOW+1]
		body.drag(origin+Vector2(i*1.2,3*sin(i*0.09)))
		await physics_frame
		var jump:=prev.distance_to(body.controls[Body.ELBOW+1])
		peak=maxf(peak,jump)
		if i>55: jitter=maxf(jitter,jump)
	print("brace ",low," peak ",peak," held ",jitter)
	check(jitter<4 and peak<19,"no elbow flips while pushing")
	check(body.controls[1].x<=body.wall.x+0.1,"palm blocked")
	body.finish()

func _run():
	stage=Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled=false
	body=stage.body
	await wait(60)
	click(stage,"bill")
	await wait(90)
	click(stage,"script_0")
	await wait(12)
	click(stage,"script_2")
	click(stage,"dance_ready")
	await wait(270)
	var r=stage.room.dance.race
	for low in [false,true]:
		body.wall.x=INF
		await brace(902,low)
	stage.tasks.set_physics_process(true)
	r.steps[r.me]=4
	r._barrier()
	body.reset_pose(3760)
	await wait(30)
	await pull(Body.CHEST,Vector2(99,147))
	var tested:=false
	for cycle in 14:
		if r.steps[r.me]==5: break
		var x:=body.rig.position.x
		for i in [1,0]:
			if body.pinned[i]: await pull(i,Vector2(0,-62))
			await pull(i,Vector2(x+106+i*76,658)-body.controls[i])
		await pull(Body.CHEST,Vector2(43,16))
		await pull(Body.HIP,Vector2(38,0))
		for i in 2: await pull(Body.FOOT+i,Vector2(56,0))
		if not tested and body.rig.position.x>3870 and r.steps[r.me]==4:
			tested=true
			var before:=body.rig.position.x
			var p:=body.controls[Body.CHEST]
			body.begin(Body.CHEST,p)
			var worst:=0.0
			var prev:=before
			for n in 60:
				body.drag(p+Vector2(0,-150*sin(PI*n/59.0)))
				await physics_frame
				worst=maxf(worst,prev-body.rig.position.x)
				prev=body.rig.position.x
			body.finish()
			print("beam push ",before," -> ",prev," max backward ",worst)
			check(worst<15 and prev>=before-24,"no backwards teleport")
	check(tested and r.steps[r.me]==5,"resume crawling after lifting torso")
	# 复现身体留在梁下、头和掌先越过右沿；移动到右侧后必须能向上伸展。
	stage.tasks.set_physics_process(false)
	body.set_physics_process(false)
	body.wall.set_gate(INF)
	body.reset_pose(3980)
	var soles:Array[Vector2]=[Vector2(3850,688),Vector2(3890,688)]
	var palms:Array[Vector2]=[Vector2(4100,658),Vector2(4240,550)]
	for i in 25: body.drive_recovery(1.0/60,Vector2(3980,563),PI/2,soles,palms,1,false)
	body.wall.set_beam(3838,4082,432)
	var before_head:=body.controls[Body.HEAD]
	var before_hand:=body.controls[1]
	palms[1]=Vector2(4190,397)
	body.nod=-0.35
	for i in 35: body.drive_recovery(1.0/60,Vector2(3998,520),1.26,soles,palms,1,false)
	print("Exit head ",before_head," -> ",body.controls[Body.HEAD]," hand ",before_hand," -> ",body.controls[1])
	check(body.controls[1].x>4106 and body.controls[1].y<432,"hand above exit")
	check(body.controls[Body.HEAD].y<before_head.y-60 and body.controls[Body.HEAD].x>4082,"head lifted outside")
	check(body.controls[Body.CHEST].y>=474,"chest below beam")
	print("Wall check: ",errors," failures")
	quit(int(errors>0))
