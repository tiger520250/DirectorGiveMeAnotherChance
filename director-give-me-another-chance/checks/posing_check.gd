extends SceneTree
## 使用排练场的真实指针和每帧骨骼姿态，覆盖重叠选择、独立转动与反向屈膝。
const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
const Pointer = preload("res://theatre/pointer.gd")
var stage
var body: Body
var pointer: Pointer
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		errors += 1
		push_error(reason)


func wait(n: int) -> void:
	for j in n: await physics_frame


func shot(key: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var path := OS.get_cmdline_user_args()[0].path_join(key + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, key)


func select_part(part: int) -> void:
	var p := body.controls[part]
	pointer.press(-1,p)
	pointer.release(-1,p)
	check(pointer.focused == part, "missing persistent focus %d" % part)


func tweak(turn: float, dx := 0.0, cancel := false) -> void:
	var pivot := body.controls[pointer.focused]
	var start := pointer.adjuster()
	pointer.press(3,start)
	check(pointer.adjusting, "missed adjuster")
	var goal := start
	for j in 24:
		var t := (j+1)/24.0
		goal = pivot + (start-pivot).rotated(turn*t) + Vector2(dx*t,0)
		pointer.move(3,goal)
		await physics_frame
	pointer.release(3,goal,cancel)
	await wait(16)


func check_angles(i: int) -> void:
	body.reset_pose()
	var side := 2*i-1
	var wrist := body.arms[i].tip
	var original := wrist.global_position
	select_part(i)
	await tweak(0.87*side)
	check(absf(wrist.rotation-0.87*side) < 0.01 and wrist.global_position.distance_to(original)<1, "wrist changed arm")
	await tweak(-0.6*side,0,true)
	check(absf(wrist.rotation-0.87*side)<0.01, "cancel wrist")
	select_part(Body.FOOT+i)
	await tweak(-0.65*side)
	var shoe := body.legs[i].tip
	check(absf(shoe.global_rotation+0.65*side)<0.01, "shoe angle")
	check(body.contacts.has(Body.FOOT+i) and body.planted(i), "rotated shoe lost contact")
	await tweak(0.8*side,0,true)
	check(absf(shoe.global_rotation+0.65*side)<0.01, "cancel ankle")
	if i: await shot("pose-angles")
	body.reset_pose()
	var anchors := body.feet.duplicate()
	var joint := Body.ELBOW+i
	var before := body.controls[joint]
	var other := body.controls[1-i]
	select_part(joint)
	await tweak(0,-side*88)
	await wait(16)
	check((body.controls[joint].x-before.x)*side < -24,"elbow handle did not move inward")
	check(body.controls[1-i].distance_to(other)<1 and body.feet==anchors,"elbow moved other limbs")
	var inward := body.controls[joint]
	await tweak(0,side*68,true)
	await wait(14)
	check(body.controls[joint].distance_to(inward)<1,"cancel elbow")
	await tweak(0,side*88)
	await wait(16)
	check((body.controls[joint].x-inward.x)*side>24,"elbow did not move outward")
	body.reset_pose()
	select_part(Body.KNEE+i)
	await tweak(0,-side*54)
	check(body.legs[i].middle.rotation*side < -0.35,"knee cannot bend inward")
	var hip := body.controls[Body.HIP]
	body.begin(Body.HIP, hip)
	body.drag(hip + Vector2(0,21))
	body.finish()
	await wait(18)
	check(body.legs[i].middle.rotation*side < -0.35, "hip drag reversed inward knee")
	for j in 2:
		check(body.to_local(body.legs[j].tip.global_position).distance_to(anchors[j]) < 1, "inward knee moved feet")
	if i: await shot("pose-inward")
	await tweak(0,side*102)
	check(body.legs[i].middle.rotation*side > 0.2, "knee cannot bend back out")


func check_choices() -> void:
	body.reset_pose()
	# 让掌心和脸中心重叠，测试离开选项后重新计时。
	var head := body.controls[Body.HEAD]
	body.begin(0,body.controls[0])
	body.drag(head)
	body.finish()
	await wait(18)
	pointer.press(-1,head)
	await wait(12)
	check(pointer.choices.is_empty(), "premature choices")
	await wait(14)
	check(pointer.choices.has(Body.HEAD) and pointer.choices.has(0), "missing options")
	if not pointer.choices.has(Body.HEAD): return
	var option := pointer.marker(pointer.choices.find(Body.HEAD))
	pointer.move(-1,option)
	await wait(9)
	await shot("pose-choices")
	pointer.move(-1,head)
	pointer.move(-1,option)
	await wait(8)
	check(not pointer.choices.is_empty() and body.held < 0,"dwell was not continuous")
	pointer.release(-1,option)
	check(pointer.focused == -1 and body.nod == 0,"release picked unconfirmed option")
	pointer.press(-1,head)
	await wait(26)
	pointer.move(-1,option)
	await wait(17)
	check(pointer.selected == Body.HEAD and pointer.choices.is_empty() and body.held < 0,"wrong option")
	pointer.move(-1,option + Vector2(24,0))
	check(body.held == Body.HEAD and absf(body.nod-24.0/62)<0.02, "selection jumped")
	pointer.release(-1,option + Vector2(24,0))
	check(pointer.focused == Body.HEAD, "lost selected head")
	body.reset_pose()
	check(pointer.focused == -1, "reset kept focus")
	for i in 2:
		body.begin(i,body.controls[i])
		body.drag(body.controls[Body.CHEST] + Vector2(0,28))
		body.finish()
	await wait(20)
	check(body.chain_for(Body.ELBOW) == body.arms[0] and body.chain_for(Body.KNEE+1) == body.legs[1], "wrong limb preview")
	select_part(Body.ELBOW)
	await wait(2)
	await shot("pose-ghost")


func check_props() -> void:
	body.reset_pose(1952)
	stage._scroll_to(1200)
	await wait(12)
	var cup = stage.props.get_node("Cup")
	var crate = stage.props.get_node("Crate")
	var palm := body.controls[1]
	pointer.press(-1,palm)
	for n in 24:
		pointer.move(-1,palm.lerp(Vector2(2106,485),(n+1)/24.0))
		await physics_frame
	pointer.release(-1,Vector2(2106,485))
	await wait(12)
	if stage.buttons().has("take"): stage.activate("take")
	check(cup.lifted(),"cup pickup")
	var before: float = cup.rotation
	var angle := body.attachment(1).get_rotation()
	await tweak(0.6)
	check(absf(angle_difference(before,cup.rotation)) > 0.3 and absf(angle_difference(before,cup.rotation)-angle_difference(angle,body.attachment(1).get_rotation())) < 0.02,"cup did not turn with wrist")
	stage.props.drop_all()
	stage.assistance = 0
	body.reset_pose(1952)
	crate.position = Vector2(1952,610)
	await wait(17)
	check(crate.self_modulate.a < 0.5, "occluding crate opaque")
	await shot("pose-crate")
	crate.position = crate.home
	await wait(14)
	check(is_equal_approx(crate.self_modulate.a,1),"crate remained transparent")


func check_drop() -> void:
	var props = stage.props
	var crate = props.get_node("Crate")
	body.reset_pose(1952)
	# 在身体前方双手握箱后跌倒，确认脱手、落地及遮挡。
	crate.position = Vector2(1952,610)
	await wait(15)
	for i in 2:
		var p := body.controls[i]
		body.begin(i,p)
		body.drag(Vector2(1952 + (2*i-1)*52,537))
		body.finish()
		await wait(12)
		props.hand = i
		props.candidate = props.nearby(i)
		props.take()
	check(crate.lifted(), "could not grasp box before fall")
	var hand := body.controls[0]
	body.begin(0,hand)
	body.drag(hand + Vector2(0,-100))
	body.finish()
	await wait(20)
	check(crate.self_modulate.a < 0.5, "lifted crate hid torso")
	await shot("pose-carry")
	body._collapse(1)
	await wait(75)
	check(crate.resting and crate.grips.is_empty() and body.on_floor(), "drop did not settle")
	check(crate.self_modulate.a < 0.5, "fallen actor hidden")
	await shot("pose-fallen")
	crate.position.x += 445
	await wait(16)
	check(not crate.clearing_actor and not crate.foreground and is_equal_approx(crate.self_modulate.a,1), "fallen prop stayed in foreground")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	pointer = stage.pointer
	await wait(6)
	for i in 2: await check_angles(i)
	await check_choices()
	await check_props()
	await check_drop()
	stage.queue_free()
	await wait(3)
	print("Posing check: %d failures" % errors)
	quit(errors)
