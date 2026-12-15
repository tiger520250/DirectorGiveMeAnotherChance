extends SceneTree
## 摔倒后撤掉所有手脚支点，再斜拉胸部或提胯，不应让演员停在空中。
const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		errors += 1


func wait(ticks: int) -> void:
	for n in ticks: await physics_frame


func pull(part: int, offset: Vector2) -> void:
	var p := body.controls[part]
	stage.pointer.press(-1, p)
	check(stage.pointer.selected == part, "wrong control %d" % part)
	for n in 15:
		stage.pointer.move(-1, p + offset * (n+1)/15.0)
		await physics_frame
	stage.pointer.release(-1, p + offset)
	await wait(14)


func check_drag(part: int) -> void:
	body.reset_pose(1000)
	body._collapse(-1.0)
	await wait(72)
	for limb in [Body.FOOT, Body.FOOT+1, Body.HAND+1, Body.HAND]:
		await pull(limb,Vector2(0,-115))
	check(body.contacts.is_empty() and body.on_floor(), "expected hips to support raised limbs")
	await pull(part, Vector2(-190,-295))
	await wait(90)
	check(body.on_floor() and body._free_pose, "drag did not end in a grounded free pose")
	check(not body.contacts.is_empty() or body.rig.position.y >= 628 or body.controls[Body.HEAD].y >= 632, "suspended after drag")
	var rest := body.rig.position
	await wait(48)
	check(body.rig.position.distance_to(rest) < 1, "unsupported pose drifted after settling")
	check(not stage.buttons().has("stand"), "unexpected stand button")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	body = stage.body
	await wait(4)
	await check_drag(Body.CHEST)
	await check_drag(Body.HIP)
	# 用整块可撤的高台排除台阶和家具侧面的干扰。
	var original := body.terrain
	body.terrain = func(_x: float) -> float: return 550.0
	body.reset_pose(1000)
	body._collapse(-1.0)
	await wait(72)
	var before := body.rig.position.y
	body.terrain = original
	await wait(4)
	check(not body.on_floor() and not stage.buttons().has("stand"), "unsupported pose showed stand button")
	check(body.rig.position.y > before and body.rig.position.y < before + 40, "expected gradual descent")
	await wait(70)
	var on_stage := body.rig.position.y >= 628
	for p in body.contacts.values(): on_stage = on_stage or absf(p.y - 688) < 0.5
	check(body.on_floor() and on_stage and not stage.buttons().has("stand"), "did not settle on lower floor")
	print("Air check: %d failures" % errors)
	quit(errors)
