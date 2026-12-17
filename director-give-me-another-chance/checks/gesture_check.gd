extends "res://checks/control_check.gd"
## Replay mirrored slow elbow sweeps and near-diagonal knee gestures.

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	await wait(6)
	for i in 2:
		await elbow_arc(i)
		await palm_circle(i)
		await inward_knee(i)
		await knee_diagonal(i)
	stage.queue_free()
	await wait(3)
	print("Gesture check: %d failures" % errors)
	quit(errors)


func elbow_arc(i: int) -> void:
	body.reset_pose()
	await wait(3)
	var start := body.controls[Body.ELBOW+i]
	var shoulder := body.to_local(body.arms[i].global_position)
	var first := body.controls[i]
	var previous := first
	var peak := 0.0
	var initial_bend := body.arms[i].middle.rotation
	var deviation := 0.0
	var id := -1 if i == 0 else 3
	stage.pointer.press(id, start)
	for frame in range(1, 61):
		var p := shoulder + (start-shoulder).rotated((i*2-1)*frame*0.025)
		stage.pointer.move(id, p)
		await physics_frame
		peak = maxf(peak, previous.distance_to(body.controls[i]))
		previous = body.controls[i]
		deviation = maxf(deviation, absf(body.arms[i].middle.rotation-initial_bend))
	check(body.held == Body.ELBOW+i, "elbow was not selected")
	print("Elbow ",i," bend drift (degrees) ",rad_to_deg(deviation)," palm step ", peak)
	check(deviation < 0.08 and peak < 12, "free elbow changes bend on a slow sweep")
	stage.pointer.cancel()
	await wait(12)
	check(first.distance_to(body.controls[i]) < 1, "elbow cancel lost hand")


func knee_diagonal(i: int) -> void:
	body.reset_pose()
	await wait(3)
	var part := Body.KNEE+i
	var start := body.controls[part]
	var offset := Vector2((2*i-1)*60,50)
	body.begin(part, start)
	for n in range(1, 21):
		body.drag(start + offset * (n/20.0))
		await physics_frame
	await wait(4)
	var before := body.controls[Body.FOOT+i]
	body.drag(start + offset + Vector2(0,2))
	await wait(5)
	var shift := before.distance_to(body.controls[Body.FOOT+i])
	print("Knee ",i," foot shift for 2px correction ",shift)
	check(shift < 6, "diagonal step snapped into kneel")
	body.finish(true)


func palm_circle(i: int) -> void:
	body.reset_pose()
	await wait(3)
	var joint := body.controls[Body.ELBOW+i]
	var start := body.controls[i]
	var id := -1 if i == 0 else 3
	stage.pointer.press(id, start)
	var drift := 0.0
	var peak := 0.0
	var target := start
	for n in range(1,121):
		target = joint + (start-joint).rotated((i*2-1)*n*TAU/120.0)
		stage.pointer.move(id, target)
		await physics_frame
		drift = maxf(drift, body.controls[Body.ELBOW+i].distance_to(joint))
		peak = maxf(peak, body.controls[i].distance_to(target))
	stage.pointer.release(id, target)
	await wait(6)
	print("Circle ",i," elbow drift ",drift," hand error ",peak)
	check(drift < 3 and peak < 8, "forearm blocked or elbow drifted")
	check(start.distance_to(body.controls[i]) < 2, "palm snapped after full circle")


func inward_knee(i: int) -> void:
	body.reset_pose()
	await wait(3)
	var start := body.controls[Body.KNEE+i]
	var other := body.legs[1-i].middle.rotation
	var feet := body.feet.duplicate()
	var side := 2*i-1
	var id := -1 if i == 0 else 3
	stage.pointer.press(id, start)
	for n in range(1,28):
		stage.pointer.move(id, start - Vector2(side*2*n,0))
		await physics_frame
	stage.pointer.release(id, start - Vector2(side*54,0))
	await wait(12)
	print("Inward ",i," travel ",(start.x-body.controls[Body.KNEE+i].x)*side," other bend drift ",absf(other-body.legs[1-i].middle.rotation)," feet ",body.feet)
	check(body.legs[i].middle.rotation*side < -0.35, "direct inward knee failed")
	check(body.feet == feet and absf(other-body.legs[1-i].middle.rotation)<0.08, "other leg buckled")
