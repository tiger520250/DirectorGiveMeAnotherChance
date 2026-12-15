extends SceneTree
## 按录像里的椅沿坐姿、横移脚掌逐帧检查，不能只看松手后的最终姿势。
const Stage = preload("res://theatre/theatre.tscn")
const Body = preload("res://theatre/body.gd")
var stage
var body: Body
var errors := 0
var center: float


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		print("FAIL ", message, " hips ", body.rig.position, " feet ", body.feet, " contacts ", body.contacts, " risk ",body.danger)
		errors += 1


func wait(n: int) -> void:
	for j in n: await physics_frame


func pose(hips: Vector2, right: Vector2, left: Vector2) -> void:
	stage.props.reset()
	body.reset_pose(center)
	body.hands = [Vector2(-135,-60), Vector2(135,-60)]
	body.feet = [right + Vector2.RIGHT*center, left + Vector2.RIGHT*center]
	body.rig.position = hips + Vector2.RIGHT*center
	var correction := body.rig.position - body._pelvis_target()
	body._hip_shift = correction.x
	body.drop = correction.y
	body._solve(1, body.rig.position)
	await wait(8)


func sweep(part: int, delta: Vector2, frames: int, with_pointer := false) -> Vector3:
	var start := body.controls[part]
	var peak := Vector3.ZERO
	if with_pointer:
		stage.pointer.press(-1, start)
		check(stage.pointer.selected == part, "wrong pointer selection")
	else:
		body.begin(part, start)
	for j in frames + 12:
		var before := body.controls[part]
		var hip := body.rig.position
		var goal := start + delta * minf(1.0,(j+1.0)/frames)
		if j < frames:
			if with_pointer: stage.pointer.move(-1, goal)
			else: body.drag(goal)
		if j == frames:
			if with_pointer: stage.pointer.release(-1, goal)
			else: body.finish()
		await physics_frame
		peak.x = maxf(peak.x, before.distance_to(body.controls[part]))
		peak.y = maxf(peak.y, hip.distance_to(body.rig.position))
		peak.z = maxf(peak.z, goal.distance_to(body.controls[part]))
	print("part/hip peak, cursor gap ", peak)
	return peak


func side_pressure() -> void:
	await pose(Vector2(-140,461), Vector2(-195,655), Vector2(-85,655))
	var start := body.controls[3]
	stage.pointer.press(-1, start)
	stage.pointer.move(-1, start + Vector2(0,-85))
	await wait(15)
	var blocked := start + Vector2(320,-85)
	stage.pointer.move(-1, blocked)
	await wait(8)
	var edge := body.controls[3]
	check(body.feet[1].x < center-70 and edge.y < start.y-80, "foot went through side")
	stage.pointer.move(-1, blocked + Vector2(-12,0))
	await wait(3)
	check(edge.x - body.controls[3].x > 10, "reverse blocked by accumulated drag")
	stage.pointer.release(-1, blocked + Vector2(-12,0))
	await wait(4)
	check(body.controls[3].y < start.y-80, "side contact dropped foot on release")


func walk_to_seat() -> void:
	stage.props.reset()
	body.reset_pose(center-140)
	body.hands = [Vector2(-135,-60), Vector2(135,-60)]
	await wait(12)
	var anchor := body.controls[2]
	for delta in [Vector2(0,-150),Vector2(175,0),Vector2(0,150)]:
		var peak := await sweep(3, delta, 30, true)
		print("step ", body.rig.position, body.controls[3], body.contacts, " risk ",body.danger)
		check(peak.x < 10 and peak.y < 10, "cross furniture continuously")
		check(anchor.distance_to(body.controls[2]) < 1,"stance foot slipped")
	var seat := Vector2(center-52,508)
	var peak := await sweep(Body.HIP, seat - body.rig.position, 30, true)
	check(peak.y < 8 and body.contacts.has(Body.HIP), "sit after crossing seat")
	peak = await sweep(3, Vector2(6,-108), 30, true)
	check(peak.x < 9 and peak.y < 1 and peak.z < 6, "lift foot after sitting")
	check(stage.props.candidate == null, "offered seated prop")


func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	stage.assistance = 0
	body = stage.body
	center = stage.props.get_node("Chair").position.x
	await wait(6)
	await pose(Vector2(-62,508), Vector2(-215,655), Vector2(83,655))
	check(body.contacts.has(Body.HIP), "seat edge setup")
	var seat := body.rig.position
	var peak := await sweep(3,Vector2(10,-110),35)
	check(peak.x < 8 and peak.y < 1 and peak.z < 5, "lifting foot beside seat")
	check(seat.distance_to(body.rig.position) < 1 and body.contacts.has(Body.HIP), "lost seated support")
	await pose(Vector2(0,508),Vector2(-108,655),Vector2(108,655))
	seat = body.rig.position
	for part in [2,3]:
		peak = await sweep(part, Vector2(0,-85),30)
		check(peak.x < 8 and peak.z < 5, "seated foot tracking")
	await wait(120)
	check(body.contacts.has(Body.HIP) and seat.distance_to(body.rig.position) < 1 and not body.fallen, "sitting with both feet up")
	await pose(Vector2(-155,461),Vector2(-185,655),Vector2(-60,520))
	check(body.planted(1), "seat step setup")
	peak = await sweep(3,Vector2(155,0),62)
	check(peak.x < 9 and peak.y < 9, "slide along seat")
	peak = await sweep(3,Vector2(-155,0),62)
	check(peak.x < 9 and peak.y < 9 and body.planted(1), "return across seat edge")
	await pose(Vector2(62,508), Vector2(-83,655), Vector2(215,655))
	peak = await sweep(2,Vector2(-10,-110),35)
	check(peak.x < 8 and peak.y < 1 and peak.z < 5, "mirrored seat edge")
	await side_pressure()
	await walk_to_seat()
	await wait(50)
	check(body.contacts.has(Body.HIP) and not body.fallen, "seat after settling")
	peak = await sweep(Body.HIP,Vector2(0,-24),12)
	check(peak.y < 5 and not body.contacts.has(Body.HIP) and body.rig.position.y < 505, "hip cannot leave seat")
	print("Seat check: ", errors, " failures")
	quit(errors)
