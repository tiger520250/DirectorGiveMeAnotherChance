extends SceneTree
## 全程通过排练场指针摆姿，逐帧检查支点、骨长、地面与平衡。
const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0
var peak_slip := 0.0
var worst_depth := 0.0
var anchors := {}


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL ",msg, " ", body.contacts," ",body.controls)
		errors += 1


func wait(n: int) -> void:
	for j in n:
		await physics_frame
		for i in anchors:
			peak_slip = maxf(peak_slip, body.controls[i].distance_to(anchors[i]))
		for i in 2:
			for part in [i, Body.KNEE+i, Body.ELBOW+i]:
				var pt := body.controls[part]
				var radius := Body.HAND_RADIUS if part == i else (Body.KNEE_RADIUS if part == Body.KNEE+i else Body.ELBOW_RADIUS)
				worst_depth = maxf(worst_depth, pt.y + radius - Body.level(pt.x))
			var foot := body.to_local(body.legs[i].tip.global_position)
			worst_depth = maxf(worst_depth, foot.y + body.shoe_depth(i) - Body.level(foot.x))


func shot(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, key)


func pull(part: int, delta: Vector2, cancel := false) -> void:
	var p := body.controls[part]
	var pointer = stage.pointer
	pointer.press(-1, p)
	if not pointer.choices.is_empty():
		check(pointer.choices.has(part), "missing overlap option")
		p = pointer.marker(pointer.choices.find(part))
		pointer.move(-1, p)
	check(pointer.selected == part, "pick %s" % part)
	for j in 24:
		pointer.move(-1, p + delta * (j+1)/24.0)
		await wait(1)
	pointer.release(-1, p + delta, cancel)
	await wait(10)


func crouch() -> void:
	anchors.clear()
	body.reset_pose()
	await pull(Body.HIP, Vector2(0,158))
	for i in 2:
		await pull(i, Vector2(752 + (2*i-1)*96, 661) - body.controls[i])
		check(body.pinned[i] and body.contacts.has(i),"missing palm anchor")
		anchors[i] = body.controls[i]


func check_floor() -> void:
	for i in 2:
		anchors.clear()
		body.reset_pose()
		var side := i*2-1
		await pull(Body.HIP, Vector2(0,153))
		# 折腿横拖时，原来的 IK 解会把膝盖放到台面下方。
		var start := body.controls[Body.FOOT+i]
		var pointer = stage.pointer
		pointer.press(2,start)
		check(pointer.selected == Body.FOOT+i, "touch shoe pickup")
		var touched := false
		for step in 90:
			pointer.move(2,start+Vector2(-side*step*2, -step*0.33))
			await wait(1)
			touched = touched or body.contacts.has(Body.KNEE+i)
		pointer.release(2, pointer.point)
		check(touched, "crossing foot never stopped on knee")
		await wait(6)
		if i == 1: await shot("acro-knee")


func check_crawl() -> void:
	anchors.clear()
	body.reset_pose()
	await pull(Body.CHEST, Vector2(99,147))
	var origin := body.rig.position.x
	for cycle in 2:
		var x := body.rig.position.x
		for i in [1,0]:
			anchors.erase(i)
			if body.pinned[i]: await pull(i, Vector2(0,-62))
			await pull(i, Vector2(x + 106 + i * 76, 658) - body.controls[i])
			check(body.pinned[i],"crawl grip")
			anchors[i] = body.controls[i]
		await pull(Body.CHEST,Vector2(43,16))
		await pull(Body.HIP,Vector2(38,0))
		for i in 2: await pull(Body.FOOT+i, Vector2(56,0))
		await shot("crawl%d" % cycle)
	print("Crawl advance ",body.rig.position.x - origin)
	check(body.rig.position.x - origin > 75 and body.rig.position.y > 550, "no forward crawl")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	await wait(5)
	await crouch()
	await shot("acro-start")
	# 旋转受力的手掌时掌心不能离开支点。
	var palm := body.controls[0]
	body.begin(0,palm)
	body.adjust(0.32,0)
	await wait(10)
	check(body.pinned[0] and absf(body.arms[0].tip.rotation - 0.32) < 0.001, "pinned wrist angle")
	body.finish(true)
	await wait(8)
	await pull(Body.CHEST, Vector2(0,-240))
	await pull(Body.HIP, Vector2(120,-200), true)
	await pull(Body.KNEE+1,Vector2(60,100), true)
	await pull(Body.ELBOW, Vector2(80,-120), true)
	for i in 2: await pull(Body.FOOT+i, Vector2((2*i-1)*32,-90))
	await pull(Body.HIP,Vector2(0,-275))
	await shot("acro-tuck")
	for i in 2:
		await pull(Body.FOOT+i,Vector2(752+(2*i-1)*46,175)-body.controls[Body.FOOT+i])
	await wait(180)
	await shot("acro-invert")
	check(absf(body.chest.rotation) > 2.8 and body.controls[Body.HEAD].y > body.controls[Body.HIP].y + 150,"inversion")
	check(body.contacts.size() == 2 and body.danger == 0 and not body.fallen, "balanced inversion")
	check(maxf(body.feet[0].y,body.feet[1].y) < body.rig.position.y - 140, "legs not extended")
	# 倒立时头和手肘重叠，按住后在选项上停留，再拖头。
	var pointer = stage.pointer
	var head := body.controls[Body.HEAD]
	var elbow := body.controls[Body.ELBOW] if head.distance_to(body.controls[Body.ELBOW]) < head.distance_to(body.controls[Body.ELBOW+1]) else body.controls[Body.ELBOW+1]
	print("Inverted elbow distance ", head.distance_to(elbow))
	pointer.press(-1,head.lerp(elbow,0.5))
	await wait(25)
	check(pointer.choices.has(Body.HEAD) and (pointer.choices.has(Body.ELBOW) or pointer.choices.has(Body.ELBOW+1)), "inverted options")
	if pointer.choices.has(Body.HEAD):
		var mark: Vector2 = pointer.marker(pointer.choices.find(Body.HEAD))
		pointer.move(-1,mark)
		await wait(9)
		await shot("acro-choice")
		await wait(9)
		pointer.move(-1,mark + Vector2(19,0))
		check(body.held == Body.HEAD and body.nod > 0.1, "inverted head selected elbow")
	pointer.cancel()
	anchors.erase(1)
	await pull(1,Vector2(0,-105))
	await wait(180)
	check(absf(angle_difference(body.chest.rotation, PI)) > 0.4 and body.pinned[0],"lost balance without tipping")
	print("tipped ",body.rig.position," tilt ",body.chest.rotation," risk ",body.danger," contacts ",body.contacts)
	await shot("acro-tip")
	await check_crawl()
	await check_floor()
	print("Peak slip ",peak_slip," worst penetration ",worst_depth)
	check(peak_slip < 1, "anchor moved")
	check(worst_depth < 0.1,"stage penetration")
	stage.queue_free()
	await physics_frame
	print("Acrobatics check: %d failures" % errors)
	quit(errors)
