extends "res://checks/control_check.gd"

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	body = stage.body
	await wait(6)
	for i in 2:
		await folded(i)
	await inverted()
	await fling()
	for i in 2:
		await distance_response(i)
	await free_leg()
	await release_hand()
	await take_over()
	stage.queue_free()
	await wait(3)
	print("Whole body check: %d failures" % errors)
	quit(errors)


func folded(i: int) -> void:
	var side := i * 2 - 1
	body.reset_pose()
	body.hands[i] = Vector2(90 * side,-8)
	body.elbow_sign[i] = side
	await wait(16)
	var pt := body.controls[Body.ELBOW+i]
	var last := pt
	body.begin(Body.ELBOW+i, pt)
	for n in range(1,31):
		body.adjust(0,4*n*side)
		await physics_frame
		var next := body.controls[Body.ELBOW+i]
		check((next.x-last.x)*side > -0.2, "folded elbow dragged backwards")
		last = next
	print("Probe elbow ",i," outward travel ",(last.x-pt.x)*side)
	check((last.x-pt.x)*side>20, "folded elbow stuck")
	body.finish()


func inverted() -> void:
	for angle in [PI,PI*0.5,-PI*0.5]:
		body.reset_pose()
		body._step_time = 1.0/60.0
		body.chest.rotation = angle
		body.neck.rotation = 0.0
		body._limbs(1.0)
		var pt := body.controls[Body.HEAD]
		var dir := Vector2.RIGHT if angle == PI else Vector2.DOWN
		body.begin(Body.HEAD,pt)
		body.drag(pt + dir*24)
		for j in 4: body._limbs(1.0)
		print("Probe head ",angle," ",body.controls[Body.HEAD]-pt)
		check((body.controls[Body.HEAD]-pt).dot(dir)>12, "head turned away from drag")
		body.finish()


func fling() -> void:
	body.reset_pose()
	await wait(3)
	var anchors := body.feet.duplicate()
	var start := body.controls[Body.CHEST]
	var peaks := [0.0,0.0,0.0]
	for i in 2:
		body.begin(i,body.controls[i])
		body.finish()
	stage.pointer.press(-1,start)
	stage.pointer.move(-1,start+Vector2(66,26))
	for frame in 24:
		await physics_frame
		for i in 2:
			var palm := body.chest.to_local(body.to_global(body.controls[i])) - body.arms[i].position
			peaks[i] = maxf(peaks[i],palm.distance_to(body.hands[i]))
			check(body.to_local(body.legs[i].tip.global_position).distance_to(anchors[i])<1,"planted leg drift")
		peaks[2] = maxf(peaks[2],absf(body.neck.rotation+0.09*body.chest.rotation))
	stage.pointer.release(-1,start+Vector2(66,26))
	print("Probe torso arm peaks px/head rad ",peaks)
	check(peaks[0]>9 and peaks[1]>9 and peaks[2]>0.08,"passive body stayed rigid")
	await wait(65)
	check(body.sway.offset(0).length()<0.1, "passive motion never settled")


# 相同的移胯轨迹，交换收在腰边和举过头的手，排除左右偏差。
func distance_response(near: int) -> void:
	body.reset_pose()
	for i in 2:
		body.hands[i] = Vector2((2*i-1)*45, 105 if i == near else -105)
		body.begin(i, body.controls[i])
		body.finish()
	await wait(16)
	var start := body.controls[Body.HIP]
	var peaks := [0.0, 0.0]
	var rest := [0, 0]
	var distance := [start.distance_to(body.controls[0]), start.distance_to(body.controls[1])]
	check(distance[near]+80 < distance[1-near], "arm distances too similar")
	body.begin(Body.HIP,start)
	body.aim_drag(start+Vector2(58,32))
	for frame in 70:
		await physics_frame
		if frame == 10: body.finish()
		for i in 2:
			var expected := body._local(body.arms[i]) + body.hands[i].rotated(body.chest.rotation)
			var lag := expected.distance_to(body.controls[i])
			peaks[i] = maxf(peaks[i],lag)
			if lag > 1.0: rest[i] = frame
	print("Distance ",distance," peak px ",peaks," last moving frame ",rest)
	check(peaks[1-near] > peaks[near]*1.4 and peaks[near]>1.0,"far hand did not swing more")
	check(rest[1-near] > rest[near] and rest[1-near] < 69,"hands did not settle in distance order")


func free_leg() -> void:
	body.reset_pose()
	body.begin(Body.FOOT, body.controls[Body.FOOT])
	body.drag(body.controls[Body.FOOT] + Vector2(-10,-90))
	await wait(8)
	body.finish()
	var anchor := body.feet[1]
	var start := body.controls[Body.HIP]
	body.begin(Body.HIP,start)
	body.aim_drag(start+Vector2(42,34))
	var peak := 0.0
	for frame in 15:
		await physics_frame
		peak = maxf(peak, body._local(body.legs[0].tip).distance_to(body.feet[0]))
		check(body._local(body.legs[1].tip).distance_to(anchor)<1.0,"supporting foot slid")
	print("Probe free leg ",peak)
	check(peak > 4.0, "free leg stayed rigid")
	body.finish()


func release_hand() -> void:
	body.reset_pose()
	stage.assistance = 0
	body.begin(Body.FOOT,body.controls[Body.FOOT])
	body.drag(body.controls[Body.FOOT]+Vector2(-35,-120))
	await wait(10)
	body.finish()
	await wait(340)
	check(body.on_floor() and body._upper_support(),"fall not caught by arm")
	body.begin(Body.HAND,body.controls[Body.HAND])
	body.drag(body.controls[Body.HAND]+Vector2(0,-115))
	await wait(5)
	body.finish()
	await wait(2)
	var start := body.controls[Body.CHEST]
	body.begin(Body.CHEST,start)
	body.aim_drag(start + Vector2(0,-55))
	await wait(8)
	print("Probe released hand ",body.controls[Body.CHEST]-start)
	check(body.held == Body.CHEST and body.controls[Body.CHEST].y < start.y-12, "chest locked after releasing hand")
	body.finish()


func take_over() -> void:
	var original := body.terrain
	body.terrain = func(_x: float) -> float: return 550.0
	body.reset_pose(1000)
	body._collapse(-1.0)
	await wait(72)
	body.terrain = original
	await wait(2)
	check(not body.on_floor(), "fixture still supported")
	var start := body.controls[Body.CHEST]
	body.begin(Body.CHEST,start)
	check(body.held == Body.CHEST, "could not catch sinking chest")
	body.drag(start+Vector2(0,-55))
	await wait(3)
	print("Probe catch ",body.chest.rotation," ",body.controls[Body.CHEST]-start)
	check(body._free_pose and absf(body.chest.rotation)<1.4,"chest ignored takeover")
	body.finish()
	await wait(80)
	print("Probe final ",body.fallen," ",body.rig.position," ",body.contacts," ",body._floor_gap)
	check(body.on_floor() or not body.contacts.is_empty(),"takeover left actor floating")
