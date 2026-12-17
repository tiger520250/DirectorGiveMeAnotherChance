extends "res://checks/control_check.gd"

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	body = stage.body
	await wait(6)
	var panel = stage.drag_tuning
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_F3
	toggle.pressed = true
	panel._input(toggle)
	await wait(2)
	check(panel.visible and panel.sliders.size() == 7, "tuning panel unavailable in rehearsal")
	print("Panel: ", panel.visible, " rect ",panel.get_global_rect())
	var first := []
	for title in ["利落", "均衡", "布偶"]:
		panel.apply(panel.PRESETS[title], title)
		body.reset_pose()
		await wait(3)
		var origin := body.controls[0]
		stage.pointer.press(-1,origin)
		stage.pointer.move(-1,origin + Vector2(-75,-125))
		await physics_frame
		first.append(body.motor.point.distance_to(origin))
		var back := body.motor.point
		await wait(2)
		var forward := body.motor.point
		check(origin.distance_to(back) < back.distance_to(forward), "no acceleration")
		stage.pointer.move(-1,origin)
		await physics_frame
		check(origin.distance_to(body.motor.point) > origin.distance_to(forward), "instant reverse")
		await wait(30)
		print(title, " 1st frame ", first.back(), " reverse drift ", origin.distance_to(body.controls[0]))
		check(origin.distance_to(body.controls[0]) < 2, "failed to brake")
		stage.pointer.release(-1,origin)
		check(not body.motor.active, "motor still live")
	check(first[0] > first[1] and first[1] > first[2], "preset weights ignored")
	panel.apply(panel.PRESETS["均衡"], "均衡")
	panel.hide()
	body.reset_pose()
	await wait(3)
	var elbow := body.controls[Body.ELBOW]
	var joint := body.arms[0].middle.rotation
	var swing := 0.0
	stage.pointer.press(2,elbow)
	stage.pointer.move(2,elbow + Vector2(-95,-92))
	for frame in 20:
		await physics_frame
		swing = maxf(swing, absf(angle_difference(joint,body.arms[0].middle.rotation)))
	print("Quick elbow swing: ",rad_to_deg(swing)," degrees")
	check(swing > 0.02 and swing < 0.65,"passive elbow swing out of range")
	await wait(35)
	check(absf(angle_difference(joint,body.arms[0].middle.rotation)) < 0.01,"forearm did not settle")
	stage.pointer.cancel()
	await wait(15)
	check(body.controls[Body.ELBOW].distance_to(elbow)<2, "cancelled fling drift")
	body.reset_pose()
	await wait(3)
	var palm := body.controls[0]
	stage.pointer.press(-1,palm)
	stage.pointer.move(-1,palm + Vector2(-80,-130))
	await physics_frame
	var release_at := body.controls[0]
	stage.pointer.release(-1,palm + Vector2(-81,-130))
	await wait(12)
	check(release_at.distance_to(body.controls[0]) < 3.0, "one-pixel release jitter teleported the hand")
	stage.queue_free()
	await wait(3)
	print("Dynamics check: %d failures" % errors)
	quit(errors)
