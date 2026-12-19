extends Node2D
const InkStamp = preload("res://actors/ink.gd")
## 台口内的身体求解。坐标均为舞台像素，角度均相对朝下的骨骼零位。

signal landed(side: int, from: Vector2, to: Vector2)
signal pose_reset
# Optional observer for the workshop; the solver still owns all motion.
signal gesture(op: int, slot: int, data: Vector2)
signal stumbled
signal hit_floor
signal obstacle

const Rig = preload("res://actors/actor_rig.gd")
const Part = preload("res://actors/body_part.gd")
const Limb = preload("res://actors/limb.gd")
const ContactSolver = preload("res://theatre/contact_solver.gd")
const Motion = preload("res://theatre/fall_motion.gd")
const HAND := 0
const FOOT := 2
const KNEE := 4
const ELBOW := 6
const HEAD := 8
const CHEST := 9
const HIP := 10
const BODY := CHEST
# 各触点的有效承重半宽。支撑区取所有接触面的水平投影包络。
const SUPPORT_WIDTH := {HAND: 30.0, FOOT: 42.0, KNEE: 24.0, ELBOW: 18.0, HIP: 36.0}
const SOLE := Motion.SOLE
const PALM := Rig.PALM
const KNEE_RADIUS := 23.0
const ELBOW_RADIUS := Motion.ELBOW_RADIUS
const HAND_RADIUS := Motion.HAND_RADIUS
const HIP_DEPTH := 45.0
const SEAT_LIP := 6.0
const CROUCH_LIMIT := 154.0
const CHEST_HEIGHT := 64.0
const BALANCE_RADIUS := 12.0
const KNEEL_SPAN := 145.0
const REACH := Rig.THIGH + Rig.SHIN
const WALLS := [365.0, 459.0, 553.0]
const LIMIT_L := 254.0
var extension_left := 0.0:
	set(value):
		extension_left = value
		if _motion: _motion.extension_left = value
var extension_right := Motion.EXTENSION:
	set(value):
		extension_right = value
		if _motion: _motion.extension_right = value
var limit_right: float:
	get: return 1328.0 + extension_right
var limit_left: float:
	get: return LIMIT_L + extension_left
const LIMIT_R := 1328.0 + Motion.EXTENSION
const NAMES := ["右手", "左手", "右脚", "左脚", "右膝", "左膝", "右肘", "左肘", "头部", "胸部", "胯部"]

## 膝盖迈步和下阶时的落脚容差（像素）。
@export_range(5, 85) var snap_height := 46.0
## 膝盖下压的行程倍率，缩短触屏上从站立到触地的拖动距离。
@export_range(1.0, 2.0) var kneel_gain := 1.5
## 姿势刚度。越高越跟手，空闲手臂和头部的惯性越小。0 保留原有手感。
@export_range(0.0, 1.0, 0.05) var pose_stiffness := 0.8
## 重心移动的响应速度，越高越紧跟支撑脚。
@export_range(5, 35) var balance_speed := 16.0
## 极限姿势失衡前的补救时间（秒）。
@export_range(0.25, 3) var grace := 1.05
## 单脚站立偏离平衡区时的耐力（秒）。
@export_range(2, 12) var single_leg_time := 5.0
## 躯干弯腰上限（度）。
@export_range(45, 80) var bend_limit := 64.0
## 稳定姿势下的呼吸幅度（像素）。
@export_range(0, 4) var breathing := 1.6
## 关节每秒旋转的基础弧度上限，抑制目标穿过肩、髋时的跳变。
@export_range(6, 30) var joint_speed := 15.0

@onready var rig: ActorRig = $Actor
@onready var chest: Part = rig.chest
@onready var neck: Part = rig.neck
@onready var arms: Array[Limb] = rig.arms
@onready var legs: Array[Limb] = rig.legs
var handles: Array[Part] = []
var feet: Array[Vector2] = [] # 踝点；鞋底在下方 SOLE 处
var hands: Array[Vector2] = [] # 胸部局部空间，肩到掌心
var elbow_sign := [1.0, -1.0]
var pinned := [false, false]
var braces := [Vector2.ZERO, Vector2.ZERO]
var controls: Array[Vector2] = []
var held := -1
var motor := preload("res://theatre/drag_motor.gd").new()
var sway := preload("res://theatre/pose_sway.gd").new()
var drop := 0.0
var lean := 0.0
var nod := 0.0
var kneeling := -1
var danger := 0.0
# 当前骨骼在台面上的触点。只有求解后确实接触的部位才参与承重。
var contacts: Dictionary[int, Vector2] = {}
var support_side := -1
var balance_offset := 0.0
var _height_only := false
var terrain: Callable:
	set(value):
		terrain = value
		_height_only = value.is_valid() and value.get_argument_count() == 1
var foot_barrier: Callable
var wall:=preload("res://theatre/wall_contact.gd").new()
var shared_grip := false
var carrying := [false, false]
var load_weight := 0.0
var load_moment := Vector2.ZERO
var mass_center := Vector2.ZERO
var support_span := Vector2.ZERO
var base_terrain:Callable
var _contact_solver := ContactSolver.new(surface_y, ground_at)
var _free_pose := false
var _pose_hips := Vector2.ZERO
var _pose_angle := 0.0
var _tip_speed := 0.0
var _floor_gap := 0.0
var _descent_speed := 0.0
var _motion: Motion
var fall: float:
	get: return _motion.fall
var fallen: bool:
	get: return _motion.phase == Motion.Phase.FALLING or _motion.grounded()
var clock := 0.0
var stage_rate := 1.0
var reading_memory := {}
var _drag: Part.Pose
var _saved: Dictionary

var _wall := false
var _roll := 0.0
var _hip_shift := 0.0
var _lifting := -1
var _stepping := -1
var _pressing_knee := false
var _knee_goal := Vector2.ZERO
var _knee_side := [1.0, -1.0]
var _step_time := 0.0
var _shoe_roll := [0.0, 0.0]
var _adjusting := false
var _foot_blocked := false
var _strain := 0.0
var _buckle := 0.0
var _drift := 0.0
var _sway := 0.0
var _hip_velocity := Vector2.ZERO


func _ready() -> void:
	# 与 HAND、FOOT、KNEE、ELBOW、HEAD、CHEST、HIP 的编号对应。
	handles = [arms[0].tip, arms[1].tip, legs[0].tip, legs[1].tip,
		legs[0].middle, legs[1].middle, arms[0].middle, arms[1].middle, neck, chest, rig.pelvis]
	controls.resize(handles.size())
	reset_pose()


# 只接受从上方靠近的道具台面。舞台和楼梯始终是实体地面。
# 不包括桌椅等可移动支撑物的台面高度；没指定时沿用排练室。
func ground_at(x:float) -> float:
	return base_terrain.call(x) if base_terrain.is_valid() else level(x)


func surface_y(x: float, previous_bottom := -INF) -> float:
	if not terrain.is_valid(): return ground_at(x)
	if _height_only: return terrain.call(x)
	return terrain.call(x, previous_bottom)


static func level(x: float) -> float:
	if x < 100: x = 200-x
	for j in WALLS.size():
		if x < WALLS[j]:
			return 592.0 + j * 32.0
	return 688.0


func attachment(part: int) -> Transform2D:
	# 与实际显示的掌、足、肘等关节共用一个坐标系，排除摄像机和窗口缩放。
	return Transform2D(handles[part].global_rotation - global_rotation, controls[part])


func translate_pose(dx: float) -> void:
	# 路牌快移只平移轮廓与支点，不重置动作。
	rig.position.x += dx
	_pose_hips.x += dx
	for i in 2:
		feet[i].x += dx
		if pinned[i]: braces[i].x += dx
	if fallen: _motion.shift_x(dx)
	_limbs(1.0)


func _release_poses() -> void:
	sway.reset()
	motor.stop()
	held = -1
	_drag = null
	rig.release_poses()


func reset_pose(center_x := 752.0) -> void:
	pose_reset.emit()
	rig.expression.reset()
	for arm in arms: arm.set_end_angle(0.0)
	_adjusting = false
	_free_pose = false
	_release_poses()
	feet = [Vector2(center_x - 55, 655), Vector2(center_x + 55, 655)]
	hands = [Vector2(-61, 153), Vector2(61, 153)]
	elbow_sign = [1.0, -1.0]
	pinned = [false, false]
	drop = 0
	lean = 0
	nod = 0
	_hip_shift = 0
	_roll = 0
	kneeling = -1
	_motion = Motion.new(surface_y, [legs[0].position, legs[1].position])
	_motion.extension_left = extension_left
	_motion.extension_right = extension_right
	_lifting = -1
	_stepping = -1
	_knee_side = [1.0, -1.0]
	_step_time = 0.0
	_shoe_roll = [0.0, 0.0]
	_reset_balance()
	danger = 0
	clock = 0
	rig.position = Vector2(center_x, 461)
	_solve(1.0, _pelvis_target())


func _reset_balance() -> void:
	_descent_speed = 0.0
	_tip_speed = 0
	support_side = -1
	balance_offset = 0
	_strain = 0
	_buckle = 0
	_drift = 0
	_sway = 0
	_hip_velocity = Vector2.ZERO


func _local(joint: Node2D) -> Vector2:
	return to_local(joint.global_position)


func chain_for(part: int) -> Limb:
	if part < 0 or part >= HEAD: return null
	return arms[part%2] if part < FOOT or part >= ELBOW else legs[part%2]


func over_art(part: Part, point: Vector2) -> bool:
	var sprite: Sprite2D = part.get_node("Art")
	return sprite.is_pixel_opaque(sprite.to_local(to_global(point)))


func shoe_depth(i: int) -> float:
	return Motion.shoe_depth(_shoe_roll[i], i*2-1)


func planted(i: int) -> bool:
	if fallen or _lifting == i or _stepping == i or held == FOOT + i: return false
	var sole := feet[i].y + shoe_depth(i)
	return absf(sole - surface_y(feet[i].x, sole)) < 1.5


func _contact(part: int, point: Vector2, depth: float) -> void:
	var surface := surface_y(point.x, point.y + depth)
	var gap := surface - point.y - depth
	_floor_gap = minf(_floor_gap, gap)
	if absf(gap) <= 0.5:
		contacts[part] = Vector2(point.x, surface)


func _read_contacts() -> void:
	contacts.clear()
	# 躯干着地也能托住全身，不要求抬起的手脚重新落地。
	var hip_depth := lerpf(36.0, 59.0, absf(sin(chest.rotation))) if fallen else 36.0
	var bottom := rig.position.y + hip_depth
	_floor_gap = surface_y(rig.position.x, bottom) - bottom
	if fallen:
		for part in [CHEST, HEAD]:
			var p := controls[part]
			bottom = p.y + (55 if part == HEAD else 43)
			_floor_gap = minf(_floor_gap, surface_y(p.x, bottom) - bottom)
	if surface_y(rig.position.x, rig.position.y + HIP_DEPTH) < ground_at(rig.position.x):
		_contact(HIP, rig.position, HIP_DEPTH)
	for i in 2:
		_contact(FOOT+i, _local(legs[i].tip), shoe_depth(i))
		if not carrying[i]: _contact(HAND+i, controls[HAND+i], HAND_RADIUS)
		_contact(KNEE+i, controls[KNEE+i], KNEE_RADIUS)
		_contact(ELBOW+i, controls[ELBOW+i], ELBOW_RADIUS)


func _has_brace(except := -1) -> bool:
	for part in contacts:
		if part != except and part != FOOT and part != FOOT+1: return true
	return false


func on_floor() -> bool:
	return _motion.grounded() and (_floor_gap <= 0.5 or (_motion.active() and not _free_pose))


func can_grip_fallen_core() -> bool:
	return _motion.grounded()


func grip_point(part: int, _pointer: Vector2) -> Vector2:
	return controls[part]


func begin(which: int, pointer: Vector2) -> void:
	if held >= 0: return
	# 着地后短暂失去支点仍可接管；真正的空中摔倒仍由落地动画负责。
	if fallen and not on_floor() and not (can_grip_fallen_core() and which in [CHEST, HIP]): return
	held = which
	gesture.emit(0,which,pointer)
	_pressing_knee = false
	_foot_blocked = false
	_drag = handles[which].pose
	_drag.begin(controls[which], pointer)
	_wall = false
	var i := which % 2
	_saved = {"lean": lean, "nod": nod, "drop": drop, "shift": _hip_shift,
		"free": _free_pose, "rotation": chest.rotation, "head_angle": chest.rotation + neck.rotation, "feet": feet.duplicate(),
		"fixed": [contacts.has(FOOT), contacts.has(FOOT+1)], "soles": feet.duplicate(), "pins": pinned.duplicate(),
		"anchors": braces.duplicate(), "pelvis": rig.position, "foot": feet[i], "hand": hands[i], "kneel": kneeling,
		"foot_down": contacts.has(FOOT+i), "braced": _has_brace(which),
		# 坐稳后由胯部承重，碰到椅面的膝盖可随脚抬起。跪姿仍绕支撑膝转动。
		"seated": contacts.has(HIP), "pivot": contacts.has(KNEE+i) and not contacts.has(HIP),
		"joint": controls[KNEE+i],
		"arm_axis": controls[i] - _local(arms[i]), "upper_arm": controls[ELBOW+i] - _local(arms[i]),
		"wrist_angle": arms[i].end_angle, "shoe_angle": _shoe_roll[i],
		"forearm": arms[i].rotation + arms[i].middle.rotation, "wrist": chest.to_local(arms[i].tip.global_position),
		"other_hand": hands[1-i], "elbow": elbow_sign[i], "knee": _knee_side[i], "risk": danger}


# 次级手柄只改变选中关节的角度，沿用同一套撤销、地面和支点约束。
func adjust(turn: float, dx: float) -> void:
	if held < 0 or held >= HEAD: return
	gesture.emit(2,held,Vector2(turn,dx))
	_adjusting = true
	var i := held % 2
	if held >= ELBOW:
		_bend_elbow(i, dx)
	elif held >= KNEE:
		_bend_knee(i, dx)
	elif held >= FOOT:
		_shoe_roll[i] = clampf(_saved.shoe_angle + turn, -1.25, 1.25)
		var previous_depth := Motion.shoe_depth(_saved.shoe_angle, 2*i-1)
		var ground := surface_y(_saved.foot.x, _saved.foot.y + previous_depth) - shoe_depth(i)
		feet[i].y = ground if _saved.foot_down else minf(ground, _saved.foot.y)
	else:
		var arm := arms[i]
		var angle := clampf(_saved.wrist_angle + turn, -1.45, 1.45)
		var previous := arm.end_angle
		arm.set_end_angle(angle)
		if pinned[i]:
			if not _contact_solver.reachable(_local(arm), braces[i], Rig.UPPER_ARM, arm.reach, ELBOW_RADIUS, elbow_sign[i]):
				arm.set_end_angle(previous)
			return
		hands[i] = _saved.wrist - arm.position + Vector2.DOWN.rotated(_saved.forearm + angle) * PALM


# 横拉取按下时关节所在的半圆，不能绕过屏幕最左/最右端再折回。
func _horizontal_bend(axis: Vector2, upper: Vector2, length: float, dx: float, limit: float) -> float:
	var bend := axis.angle_to(upper)
	var x := clampf(upper.x + dx, -length, length)
	var half := -1.0 if upper.y < 0 else 1.0
	var desired := Vector2(x, half * sqrt(maxf(0, length*length-x*x)))
	return clampf(bend + upper.angle_to(desired), minf(-limit,bend), maxf(limit,bend))


func _bend_elbow(i: int, dx: float) -> void:
	# 肩和支撑掌同时固定时，两段骨骼不能无损平移。保留支撑，不拔手。
	if pinned[i] or shared_grip: return
	var axis: Vector2 = _saved.arm_axis
	if axis.length_squared() < 1: return
	var upper: Vector2 = _saved.upper_arm
	var a := float(Rig.UPPER_ARM)
	var b := arms[i].reach
	# 用有符号的屈伸角连续经过伸直点，深屈肘时也不会跳到另一个解。
	var shortest := maxf(absf(a-b)+0.1,34.0)
	var limit := acos(clampf((shortest*shortest+a*a-b*b)/(2*a*shortest),-1,1))
	var bend := _horizontal_bend(axis, upper, a, dx, limit)
	var along := a*cos(bend)
	var cross := a*sin(bend)
	var reach := along + sqrt(maxf(0,b*b-cross*cross))
	var offset := axis.normalized()*reach
	var pole := signf(bend) if absf(bend)>0.0001 else float(_saved.elbow)
	var shoulder := _local(arms[i])
	var palm := shoulder+offset
	if palm.y+HAND_RADIUS > surface_y(palm.x)+0.5: return
	if not _contact_solver.reachable(shoulder,palm,a,b,ELBOW_RADIUS,pole): return
	elbow_sign[i] = pole
	hands[i] = offset.rotated(-chest.rotation)


func _bend_knee(i: int, dx: float) -> void:
	var hip: Vector2 = _saved.pelvis + legs[i].position
	var axis: Vector2 = (_saved.foot - hip).normalized()
	var normal := Vector2(-axis.y, axis.x)
	var amount: float
	if not _saved.foot_down:
		var limit := asin(91.0 / Rig.THIGH)
		amount = Rig.THIGH * sin(_horizontal_bend(axis, _saved.joint - hip, Rig.THIGH, dx, limit))
	else:
		# 已承重时髋点也会移动，保持原有双脚约束解。
		amount = clampf(normal.dot(_saved.joint - hip) + (dx if axis.y < 0 else -dx), -91, 91)
	var reach := sqrt(Rig.THIGH ** 2 - amount ** 2) + sqrt(Rig.SHIN ** 2 - amount ** 2)
	var pole: float = signf(amount) if absf(amount) > 0.01 else _knee_side[i]
	if not _saved.fixed.has(false) and not _free_pose and not fallen:
		# 双脚着地时先伸直再反向屈膝，另一脚仍在原位。
		var base: Vector2 = _saved.foot - legs[i].position
		var other: Vector2 = feet[1-i] - legs[1-i].position
		var x := clampf(_saved.pelvis.x, base.x-reach+1, base.x+reach-1)
		var y := base.y - sqrt(maxf(0, reach*reach - (x-base.x)**2))
		# 用另一条腿原有的伸展长度求髋点，避免降低骨盆把两膝同时挤向外。
		var other_length := minf(REACH, other.distance_to(_saved.pelvis))
		var span := other - base
		if absf(span.x) > 1.0 and absf(other_length-reach) <= span.length() and span.length() <= other_length + reach:
			var edge := ContactSolver.joint(base, other, reach, other_length, -signf(span.x))
			if edge.is_finite() and edge.y <= minf(base.y,other.y):
				x = clampf(edge.x, _saved.pelvis.x-68.0, _saved.pelvis.x+68.0)
				y = base.y - sqrt(maxf(0, reach*reach - (x-base.x)**2))
		var center := (feet[0]+feet[1])*0.5
		_hip_shift = x - center.x
		drop = y - center.y + 194
		kneeling = -1
	else:
		# 悬空时保持髋点，允许脚随膝收放。接地一侧不切断原有支撑。
		var goal := hip + axis * reach
		if _saved.foot_down:
			var height: float = _saved.foot.y - hip.y
			var sign_x := signf(axis.x) if absf(axis.x) > 0.001 else float(2*i-1)
			goal = Vector2(hip.x + sign_x * sqrt(maxf(0,reach*reach - height*height)), _saved.foot.y)
		goal.y = minf(goal.y, surface_y(goal.x) - shoe_depth(i))
		feet[i] = goal
	_knee_side[i] = pole


# 掌心沿原肘画弧时，让前臂从伸直或折叠点连续转过；拉远则照常双段求解。
func _swing_palm(i: int, offset: Vector2) -> Vector2:
	var arm := arms[i]
	var upper: Vector2 = _saved.upper_arm.rotated(-_saved.rotation)
	var radial := offset - upper
	var error := absf(radial.length() - arm.reach)
	if shared_grip or error >= 8.0:
		return arm.constrain(offset, 34, 0.2)
	var swing := radial.normalized() * arm.reach
	var side := swing.cross(upper)
	var pivot := upper + swing
	var base := _local(arm)
	var elbow := base + upper.rotated(chest.rotation)
	var palm := base + pivot.rotated(chest.rotation)
	if palm.y > surface_y(palm.x) - HAND_RADIUS or elbow.y > surface_y(elbow.x) - ELBOW_RADIUS:
		return arm.constrain(offset, 34, 0.2)
	if is_finite(wall.x) and wall.slide(palm,controls[i],HAND_RADIUS) != palm:
		return arm.constrain(offset, 34, 0.2)
	# 仅在肘点仍贴近轴心时切换弯向，防止直线伸手时意外翻肘。
	if absf(side) > 0.01 and controls[ELBOW+i].distance_to(elbow) < 18.0:
		elbow_sign[i] = signf(side)
	var weight := 1.0 - smoothstep(1.0, 8.0, error)
	return arm.constrain(offset.lerp(pivot, weight), 34.0 * (1.0-weight), 0.2 * (1.0-weight))


# Player input has a target; animation, NPC and scripted poses still use drag directly.
func aim_drag(pointer: Vector2) -> void:
	if held < 0: return
	gesture.emit(1,held,pointer)
	if not motor.active:
		motor.start(held, _drag.start)
		# Head pitch is a requested angle, already filtered by _limbs.
		if held == HEAD and pointer.distance_to(_drag.start) <= 26.0:
			motor.point = pointer
			drag(pointer)
	motor.target = pointer


func complete_sample() -> void:
	var last := motor.target
	motor.stop()
	drag(last)


func _advance_drag(dt: float) -> void:
	if held < 0 or not motor.moving() or dt <= 0: return
	drag(motor.advance(dt))


func drag(pointer: Vector2) -> void:
	if held < 0:
		return
	var motion := _drag.displacement(pointer)
	var goal := _drag.origin + motion
	if is_finite(wall.x) and (is_inf(wall.bottom) or held<HEAD):
		var stop:=wall.slide(goal,controls[held],wall.RADII[held])
		_drag.absorb_limit(motor.block(goal-stop))
		motion-=goal-stop
		goal=stop
	var i := held % 2
	match held:
		HAND, HAND + 1:
			if pinned[i] and goal.y >= braces[i].y - 7: return
			pinned[i] = false
			var raw := goal
			goal.x = clampf(goal.x, 176 + extension_left, 1420 + extension_right)
			goal.y = clampf(goal.y, 92, surface_y(goal.x, controls[i].y + HAND_RADIUS) - HAND_RADIUS)
			var offset := (goal - _local(arms[i])).rotated(-chest.rotation)
			hands[i] = _swing_palm(i, offset)
			if shared_grip:
				# 双手同持时取两臂都能够到的位移。
				var shift: Vector2 = hands[i] - _saved.hand
				var other: Vector2 = _saved.other_hand
				hands[1-i] = arms[1-i].constrain(other + shift, 34, 0.2)
				hands[i] = arms[i].constrain(_saved.hand + hands[1-i] - other, 34, 0.2)
			# 仅吸收外边界。掌心经过肩膀时仍允许从另一侧穿出。
			if offset.length() >= 34 and (shared_grip or offset.length() >= Rig.UPPER_ARM + arms[i].reach or raw != goal):
				_drag.absorb_limit(motor.block(raw - _local(arms[i]) - hands[i].rotated(chest.rotation)))
		FOOT, FOOT + 1:
			_move_foot(i, motion)
			var requested: Vector2 = _saved.foot + motion
			if on_floor() or planted(1-i) or _saved.braced or not _saved.foot_down:
				var excess := requested - feet[i]
				# 障碍边缘也吸收横向超量，回拉时无需先跨过整段空行程。
				_drag.absorb_limit(motor.block(excess))
		KNEE, KNEE + 1:
			if _free_pose or on_floor() or _saved.seated:
				if _saved.seated: _lifting = i
				var origin := _local(legs[i])
				var previous: Vector2 = _saved.joint - origin
				var turn := previous.angle_to(goal - origin)
				var end: Vector2 = origin + (_saved.foot - origin).rotated(turn)
				end.y = minf(end.y, surface_y(end.x, feet[i].y + shoe_depth(i)) - shoe_depth(i))
				feet[i] = end
			else:
				_drag_knee(i, motion, goal)
		ELBOW, ELBOW + 1:
			if pinned[i]:
				_drag_core(_saved.pelvis + motion, _saved.rotation)
				return
			# 拖肘转动整条手臂，掌心跟随；只有直接拖手或弯曲手柄才重新决定屈伸。
			var direction := goal - _local(arms[i])
			if direction.length_squared() < 12.0 * 12.0: return
			var upper: Vector2 = _saved.upper_arm
			var axis: Vector2 = _saved.arm_axis
			var turn := upper.angle_to(direction)
			var lower := (axis - upper).rotated(turn)
			var swing := 0.0
			if not carrying[i] and not shared_grip and not contacts.has(ELBOW+i):
				swing = motor.trail(lower, _step_time)
			var moved := upper.rotated(turn)
			var bend := moved.angle_to(lower)
			# Do not let passive inertia alone reverse a nearly straight arm.
			var margin := minf(absf(bend), PI - absf(bend)) * 0.85
			swing = clampf(swing, -margin, margin)
			hands[i] = (moved + lower.rotated(swing)).rotated(-chest.rotation)
		HEAD:
			# 以按下时屏幕上的颈部切线为准，侧躺时上下拖、倒立时水平拖。
			var tangent := Vector2.RIGHT.rotated(_saved.head_angle)
			nod = clampf(_saved.nod + motion.dot(tangent) / 62.0, -0.91, 0.91)
		CHEST, HIP:
			if _free_pose or pinned.has(true) or _motion.grounded():
				_drag_trunk(motion)
				return
			kneeling = -1
			var limit := sin(deg_to_rad(bend_limit))
			var turn := 0.63 if held == CHEST else 0.0
			var lean_x := sin(_saved.lean) + motion.x * turn / CHEST_HEIGHT
			lean = asin(clampf(lean_x, -limit, limit))
			drop = clampf(_saved.drop + motion.y, 0, maxf(CROUCH_LIMIT, _saved.drop))
			# 跪姿的侧移随起身解除，保留玩家站立时主动挪出的重心。
			var base_shift: float = _saved.shift
			if _saved.kneel >= 0:
				base_shift *= clampf(drop / maxf(1, _saved.drop), 0, 1)
			var shift := base_shift + motion.x * (1.0 - turn)
			# 支点切换后基准可能超出普通站姿行程，重新抓住时不能把胯拉回限位。
			_hip_shift = clampf(shift, minf(-74, _saved.shift), maxf(74, _saved.shift))
			# 胸口能继续转动时，移髋先到极限也不应吞掉剩余输入。
			var excess_x := (shift - _hip_shift) / (1.0 - turn)
			if turn > 0.001:
				var excess_turn := (lean_x - sin(lean)) * CHEST_HEIGHT / turn
				if absf(excess_turn) < absf(excess_x): excess_x = excess_turn
			_drag.absorb_limit(motor.block(Vector2(excess_x, _saved.drop + motion.y - drop)))


# 胸部绕胯旋转，提胯时绕肩带翻转。躯干长度不变，越过水平后可继续转到倒立。
func _drag_trunk(motion: Vector2) -> void:
	var start: Vector2 = _saved.pelvis
	var angle: float = _saved.rotation
	var up := Vector2.UP.rotated(angle)
	var center := start + up * CHEST_HEIGHT
	var goal := start + motion
	if fallen and held == HIP and _saved.fixed.has(true):
		# 脚已踩住时移胯不翻转胸腔，胸口仍可单独拖动。
		_drag_core(goal, angle)
		return
	if not _saved.free and absf(angle) < 1.2 and _saved.fixed.has(true) and not _motion.grounded():
		# 蹲下途中刚接触的掌心立即固定，沿用这次手势原有的转动比例。
		var turn := 0.63 if held == CHEST else 0.0
		var limit := sin(deg_to_rad(bend_limit))
		angle = asin(clampf(sin(angle) + motion.x * turn / CHEST_HEIGHT, -limit, limit))
		goal.x -= motion.x * turn
		goal.y = minf(goal.y, surface_y(goal.x) - SOLE - 194 + CROUCH_LIMIT)
	elif held == CHEST:
		var target := up * CHEST_HEIGHT + motion
		if target.length() > 12:
			angle = Vector2.UP.angle_to(target)
		goal = center + motion - Vector2.UP.rotated(angle) * CHEST_HEIGHT
	else:
		var shoulders := start + up * 114.0
		var reach := shoulders - goal
		var axis := Vector2.UP.angle_to(reach)
		# 双脚离地后直上提胯也能连续翻身。沿肩侧的圆弧过渡，避免越过肩心时瞬间反转。
		if pinned.has(true) and not _saved.fixed.has(true) and absf(angle) < 0.6 and absf(motion.x) < 42 and motion.y < 0:
			var side := -1 if motion.x < -6 or (absf(motion.x) <= 6 and angle < -0.01) else 1
			var swing := smoothstep(15, 230, -motion.y)
			angle = lerpf(angle, side * PI, swing)
			goal.x -= side * 90 * sin(swing * PI)
		elif reach.length() > 18:
			angle = axis
	_drag_core(goal, angle)


func _core_fits(point: Vector2, angle: float, fixed: Array, ends: Array) -> bool:
	if point.y > surface_y(point.x) - 36 or point.y < 128 or point.x < limit_left or point.x > limit_right: return false
	var head := point + Vector2.UP.rotated(angle) * 131 + Vector2.UP.rotated(angle + neck.rotation) * 62
	if head.y > surface_y(head.x) - 55: return false
	for i in 2:
		if pinned[i]:
			var shoulder := point + arms[i].position.rotated(angle)
			if not _contact_solver.reachable(shoulder, braces[i], Rig.UPPER_ARM, arms[i].reach, ELBOW_RADIUS, elbow_sign[i]): return false
	return _legs_fit(point, fixed, ends)


func _legs_fit(point: Vector2, fixed: Array, ends: Array) -> bool:
	for i in 2:
		if fixed[i]:
			var hip := point + legs[i].position
			if not _contact_solver.reachable(hip, ends[i], Rig.THIGH, Rig.SHIN, KNEE_RADIUS, _knee_side[i], controls[KNEE+i].y + KNEE_RADIUS): return false
	return true


func _drag_core(goal: Vector2, angle: float) -> void:
	_project_core(goal, angle, _saved.fixed, _saved.soles)
	_free_pose = true
	kneeling = -1
	for i in 2:
		if _saved.fixed[i]:
			feet[i] = _saved.soles[i]
			continue
		var offset: Vector2 = _saved.feet[i] - _saved.pelvis - legs[i].position
		feet[i] = _pose_hips + legs[i].position + offset.rotated(_pose_angle - _saved.rotation)
		feet[i].y = minf(feet[i].y, surface_y(feet[i].x) - shoe_depth(i))


func _project_core(goal: Vector2, angle: float, fixed: Array, ends: Array) -> void:
	var current := rig.position
	var turn := chest.rotation
	var desired := goal
	# 将目标胯部投影到所有已固定末端的可达范围，优先保持转动自由度。
	for pass_index in 6:
		for i in 2:
			if fixed[i]:
				var anchor: Vector2 = ends[i] - legs[i].position
				goal = anchor + (goal - anchor).limit_length(REACH - 0.1)
			if pinned[i]:
				var center: Vector2 = braces[i] - arms[i].position.rotated(angle)
				goal = center + (goal - center).limit_length(Rig.UPPER_ARM + arms[i].reach - 0.1)
		var head := Vector2.UP.rotated(angle) * 131 + Vector2.UP.rotated(angle + neck.rotation) * 62
		goal.y = minf(goal.y, surface_y(goal.x + head.x) - 55 - head.y)
		goal.y = minf(goal.y, surface_y(goal.x) - 36)
	# 对称受力时保持横向位置，避免逐个投影引入横向漂移。
	if _core_fits(Vector2(desired.x, goal.y), angle, fixed, ends): goal.x = desired.x
	if not _core_fits(goal, angle, fixed, ends):
		var low := 0.0
		var high := 1.0
		for n in 11:
			var fraction := (low + high) * 0.5
			if _core_fits(current.lerp(goal, fraction), lerp_angle(turn, angle, fraction), fixed, ends):
				low = fraction
			else:
				high = fraction
		goal = current.lerp(goal, low)
		angle = lerp_angle(turn, angle, low)
	_pose_hips = goal
	_pose_angle = angle


func _drag_knee(i: int, motion: Vector2, goal: Vector2) -> void:
	var lateral := absf(motion.x)
	var initial: Vector2 = _saved.foot
	var floor_y := surface_y(initial.x, initial.y + shoe_depth(i)) - shoe_depth(i)
	var airborne := initial.y < floor_y - 2
	# 双脚着地时向内推膝是收膝；跨步后的后腿仍能跟步。回到起点可重新起步。
	var inward := motion.x * (1 - 2*i)
	var width: float = absf(_saved.feet[0].x - _saved.feet[1].x)
	var standing: bool = not airborne and _saved.fixed[1-i] and not _saved.braced and _saved.kneel < 0
	if _adjusting and motion.y > 5.0 and motion.y > absf(motion.x) * 1.25 and absf(motion.x) < 20.0:
		_adjusting = false
		_knee_side[i] = _saved.knee
	if _adjusting or (standing and inward >= 4.0 and absf(motion.y) < inward * 0.65 and width < 150.0 and _stepping < 0 and _lifting < 0 and not _pressing_knee):
		_adjusting = true
		_bend_knee(i, motion.x)
		if motion.length() < 4.0: _adjusting = false
		return

	# 起手后保持迈步或下压意图。回到起点附近可重新选方向，不在对角线上反复切换。
	if lateral < 8.0: _stepping = -1
	if motion.y < 4.0: _pressing_knee = false
	var pressing := _pressing_knee or (_stepping != i and motion.y >= 5 and motion.y >= lateral * 0.85)
	if _saved.kneel == i:
		var rise := clampf(-motion.y * kneel_gain / (Rig.SHIN + shoe_depth(i) - KNEE_RADIUS), 0, 1)
		kneeling = i if is_zero_approx(rise) else -1
		drop = _saved.drop * (1.0 - rise)
		_hip_shift = _saved.shift * (1.0 - rise)
		return
	if not planted(1-i) and not _saved.braced: return
	if pressing and (not airborne or goal.y >= floor_y - Rig.SHIN):
		_lifting = -1
		_stepping = -1
		_wall = false
		feet[i] = Vector2(initial.x, floor_y)
		_pressing_knee = true
		_press_knee(i, goal.y)
		return
	if _saved.kneel >= 0 and _saved.braced:
		_lifting = i
		_knee_goal = goal
		_lift_knee(i)
		return
	# 拖回起点或改为提膝时撤掉这次下压，避免遗留蹲深和髋部偏移。
	kneeling = -1
	drop = _saved.drop
	_hip_shift = _saved.shift
	var sideways := lateral >= clampf(-motion.y * 0.7, 12, 38) and lateral > motion.y
	if _stepping == i or sideways:
		_step_knee(i, motion)
		return
	if motion.y < -4 or airborne or _lifting == i:
		_lifting = i
		_knee_goal = goal
		_lift_knee(i)


func _press_knee(i: int, pointer_y: float) -> void:
	# 先让选中的膝盖绕踝点转，再沿大腿反求骨盆。另一条腿由原支撑脚求解。
	var ankle := feet[i]
	var bend: float = -_saved.knee
	_knee_side[i] = _saved.knee
	var start_y := maxf(_drag.origin.y, ankle.y - Rig.SHIN)
	var support := feet[1-i]
	var span := ankle.x - support.x
	var tucked := ankle.x
	if absf(span) > KNEEL_SPAN and is_equal_approx(ankle.y, support.y):
		tucked = support.x + signf(span) * KNEEL_SPAN
	# 台阶边缘的膝盖和脚掌可能落在两个高度上。
	var contact_y := surface_y(tucked + bend * Rig.SHIN) - KNEE_RADIUS
	var height := minf(contact_y, start_y + (pointer_y - start_y) * kneel_gain)
	var progress := clampf((height - start_y) / maxf(1, contact_y - start_y), 0, 1)
	# 大跨步时只收回下跪侧的脚，不允许自动越过台阶。
	ankle.x = lerpf(ankle.x, tucked, smoothstep(0, 0.85, progress))
	feet[i] = ankle
	# 宽站姿下膝盖可能在脚踝内侧，沿原小腿角度连续转过竖直方向。
	var shin_angle := acos(clampf((ankle.y - height) / Rig.SHIN, -1, 1))
	var start_angle := atan2((_drag.origin.x - _saved.foot.x) * bend, ankle.y - start_y)
	if start_angle < 0:
		shin_angle += 2 * start_angle * (1.0 - smoothstep(0, 0.8, progress))
		height = ankle.y - cos(shin_angle) * Rig.SHIN
	var knee_x := ankle.x + bend * sin(shin_angle) * Rig.SHIN
	var hip_offset := legs[i].position.x
	var end_x := knee_x - bend * 60.0 - hip_offset
	var pelvis_x := lerpf(_saved.pelvis.x, end_x, sqrt(progress))
	var thigh_x := clampf(knee_x - hip_offset - pelvis_x, -Rig.THIGH + 1, Rig.THIGH - 1)
	var pelvis_y := height - sqrt(Rig.THIGH * Rig.THIGH - thigh_x * thigh_x)
	var center := (ankle + support) * 0.5
	_hip_shift = knee_x - thigh_x - hip_offset - center.x
	drop = pelvis_y - (center.y - 194)
	kneeling = i if height >= contact_y - 0.01 else -1


func _step_knee(i: int, motion: Vector2) -> void:
	_stepping = i
	_lifting = -1
	# 膝盖引导一步，抬脚越过平地，较高的台阶仍需主动向上提。
	var initial: Vector2 = _saved.foot
	var travel := absf(motion.x)
	var arc := 15.0 * smoothstep(8, 46, travel) * (1.0 - smoothstep(46, 104, travel))
	var height := surface_y(initial.x) - shoe_depth(i) - initial.y
	var lower := height * smoothstep(0, 85, travel)
	var step_down := maxf(0, surface_y(initial.x + motion.x) - surface_y(initial.x))
	motion.y = minf(motion.y + lower, height + step_down - arc)
	drop = _saved.drop
	_move_foot(i, motion)


func _lift_knee(i: int) -> void:
	var hip := _local(legs[i])
	var side: float = -_knee_side[i]
	var target := _knee_goal - hip
	var initial: Vector2 = _saved.foot
	var from_air := initial.y < surface_y(initial.x) - shoe_depth(i) - 2
	var descent := smoothstep(0, 65, _knee_goal.y - _drag.origin.y) if from_air else 0.0
	# 在大腿圆弧上取与手指高度相符的点。膝盖提起时逐渐卸去脚踝的水平约束。
	var angle := acos(clampf(target.y / Rig.THIGH, -0.75, 1.0))
	var lateral := atan2(target.x * side, maxf(1, target.y))
	angle = clampf(maxf(angle, lateral * (1.0 - descent)), 0, 2.35)
	var knee := hip + Vector2.DOWN.rotated(-side * angle) * Rig.THIGH
	# 重新抓住悬空的膝盖时沿用小腿方向，不把旧脚位当成固定支点。
	var shin_start := initial - (_drag.origin if from_air else knee)
	var free := maxf(descent, smoothstep(0.0, 80.0, _drag.origin.y - _knee_goal.y))
	var shin := shin_start.normalized().lerp(Vector2.DOWN, free).normalized()
	if motor.active and held == KNEE+i and not _saved.braced:
		var swing := motor.trail(shin * Rig.SHIN, _step_time)
		shin = shin.rotated(swing * free * 0.65)
	var foot := knee + shin * Rig.SHIN
	_constrain_foot(i, foot)


func _move_foot(i: int, motion: Vector2) -> void:
	var initial: Vector2 = _saved.foot
	if on_floor() or ((_free_pose or pinned.has(true)) and not _saved.pivot):
		var goal := initial + motion
		goal.x = clampf(goal.x, limit_left, limit_right)
		goal.y = clampf(goal.y, 90, surface_y(goal.x) - shoe_depth(i))
		var hip := _local(legs[i])
		feet[i] = hip + legs[i].constrain(goal - hip, 8, 0.1)
		return
	if _saved.pivot:
		# 跪地时脚可绕固定的膝盖转动，另一条腿和上身不必跟着站起。
		var knee: Vector2 = _saved.joint
		var shin := initial - knee
		var turn := signf(shin.x)
		var thigh := _local(legs[i]) - knee
		var fold := atan2(-thigh.y, thigh.x * turn) - 0.08
		var low := asin(clampf((knee.y + shoe_depth(i) - surface_y(initial.x, initial.y + shoe_depth(i))) / Rig.SHIN, -1, 1))
		var desired := shin + motion
		var angle := clampf(atan2(-desired.y, maxf(1, turn * desired.x)), low, maxf(low, fold))
		var ankle := knee + Vector2(turn * cos(angle), -sin(angle)) * Rig.SHIN
		if ankle.y + shoe_depth(i) <= surface_y(ankle.x, feet[i].y + shoe_depth(i)) + 0.5:
			feet[i] = ankle
		return
	if _saved.braced:
		# 另有支点托住身体时，脚的可达范围取决于本侧髋点，与两脚间距无关。
		var hip: Vector2 = _saved.pelvis + legs[i].position
		var goal := hip + legs[i].constrain(initial + motion - hip, 8, 0.1)
		_constrain_foot(i, goal)
		return
	# 失去所有支点后仍允许把悬空的脚放回台面。
	if not planted(1-i) and _saved.foot_down: return
	if kneeling >= 0:
		_hip_shift = 0
		drop = minf(drop, 52)
	kneeling = -1
	_constrain_foot(i, initial + motion)


func _constrain_foot(i: int, goal: Vector2) -> void:
	var other := 1 - i
	goal.x = clampf(goal.x, limit_left, limit_right)
	var anchor := feet[other]
	if not _saved.braced:
		var spread := goal.x - anchor.x
		goal.x = anchor.x + clampf(spread, -294, 294)
		# 跨腿时两髋的间距也会占用可达范围，限制水平劈叉。
		var hip_delta := legs[i].position.x - legs[other].position.x
		goal.x = clampf(goal.x, anchor.x + hip_delta - 314, anchor.x + hip_delta + 314)
	# 按从右向左的顺序检测跨过的每个立面，即使这一帧拖得很远也不能穿过去。
	var blocked := false
	for j in range(WALLS.size() - 1, -1, -1):
		var edge: float = WALLS[j]
		if feet[i].x >= edge and goal.x < edge and minf(feet[i].y, goal.y) + shoe_depth(i) > surface_y(edge - 1) + 2:
			goal.x = edge + 1
			blocked = true
			break
	for edge in [-353.0,-259.0,-165.0]:
		if feet[i].x <= edge and goal.x > edge and minf(feet[i].y,goal.y)+shoe_depth(i)>surface_y(edge+1)+2:
			goal.x = edge-1
			blocked = true
			break
	if foot_barrier.is_valid():
		var x: float = foot_barrier.call(feet[i], goal, shoe_depth(i))
		if not is_equal_approx(x, goal.x):
			goal.x = x
			blocked = true
	if blocked and not _wall:
		obstacle.emit()
	_wall = blocked
	var floor_y := surface_y(goal.x, feet[i].y + shoe_depth(i)) - shoe_depth(i)
	goal.y = clampf(goal.y, 90 if _saved.braced else minf(anchor.y, floor_y) - 204, floor_y)
	feet[i] = goal


func finish(cancelled := false) -> void:
	if held>=0: gesture.emit(3,int(cancelled),Vector2.ZERO)
	if held < 0:
		return
	# Never teleport to an unconsumed fast target on release. Accept a last tiny correction.
	if motor.active and not cancelled and (motor.ticks == 0 or motor.point.distance_to(motor.target) <= 6.0):
		if motor.ticks == 0:
			drag(motor.advance(1.0/60.0))
		elif motor.point != motor.target:
			drag(motor.target)
	motor.stop()
	var part := held
	var adjusted := _adjusting
	_adjusting = false
	var i := held % 2
	var lifted := _lifting == i
	var stepped := _stepping == i
	_lifting = -1
	_stepping = -1
	held = -1
	_drag.finish(cancelled)
	_drag = null
	if cancelled:
		sway.reset()
		if _free_pose or _saved.free:
			_free_pose = _saved.free
			_pose_hips = _saved.pelvis
			_pose_angle = _saved.rotation
			feet.assign(_saved.feet)
		pinned.assign(_saved.pins)
		braces.assign(_saved.anchors)
		# 只回滚被编辑的链，其他肢体可能仍在完成落地动作。
		if part in [HAND, HAND+1, ELBOW, ELBOW+1]:
			hands[i] = _saved.hand
			arms[i].set_end_angle(_saved.wrist_angle)
			if shared_grip: hands[1-i] = _saved.other_hand
			elbow_sign[i] = _saved.elbow
		elif part in [FOOT, FOOT+1, KNEE, KNEE+1]:
			feet[i] = _saved.foot
			_shoe_roll[i] = _saved.shoe_angle
			_knee_side[i] = _saved.knee
		lean = _saved.lean
		nod = _saved.nod
		kneeling = _saved.kneel
		drop = _saved.drop
		_hip_shift = _saved.shift
		if on_floor() and not _saved.free: _apply_motion(i)
		danger = _saved.risk
		return
	if not fallen and not adjusted:
		var blocked := part == FOOT+i and _foot_blocked
		if blocked:
			feet[i] = _local(legs[i].tip)
		else:
			_resolve_support(part, i, lifted, stepped)
		if not _free_pose and (_saved.braced or blocked) and (part == FOOT+i or lifted or stepped):
			# 将已由手、肘或膝承托的骨盆位置换算到新的脚位基准。
			var anchor: Vector2 = _saved.pelvis if _saved.braced else rig.position
			var shift := anchor - _pelvis_target()
			_hip_shift += shift.x
			drop += shift.y


func _resolve_support(part: int, i: int, lifted: bool, stepped: bool) -> void:
	# 站立时处理落脚吸附和手掌撑地，姿势的保留由所有部件共用。
	if part == FOOT + i or lifted or stepped:
		var floor_y := surface_y(feet[i].x, feet[i].y + shoe_depth(i)) - shoe_depth(i)
		var old: Vector2 = _saved.foot
		# 主动抬起的小幅动作也保留。只在迈步、下阶时扩大落脚容差。
		var descending := floor_y > surface_y(old.x) - shoe_depth(i) and feet[i].y >= old.y - 2
		var snap := snap_height if stepped or (descending and not lifted) else 6.0
		if floor_y - feet[i].y <= snap:
			feet[i].y = floor_y
			if not lifted and absf(feet[i].x - old.x) > 24:
				landed.emit(i, old, feet[i])
	elif part == HAND+i and contacts.has(part) and not pinned[i]:
		var target := _local(arms[i]) + hands[i].rotated(chest.rotation)
		if target.distance_to(controls[i]) < 4:
			pinned[i] = true
			braces[i] = controls[i]


func _collapse(direction: float) -> void:
	_adjusting = false
	for arm in arms: arm.set_end_angle(0.0)
	_free_pose = false
	support_side = -1
	var direction_sign := 1.0 if direction >= 0 else -1.0
	if rig.position.x < 510 + extension_left: direction_sign = 1.0
	if rig.position.x > 1140 + extension_right: direction_sign = -1.0
	_release_poses()
	feet = [_local(legs[0].tip), _local(legs[1].tip)]
	var lead := 1 if direction_sign > 0 else 0
	_motion.collapse(direction_sign, rig.position, chest.rotation, _hip_velocity,
		feet, [controls[0], controls[1]], arms[lead].position, controls[ELBOW+lead])
	pinned = [false, false]
	_lifting = -1
	_stepping = -1
	kneeling = -1
	drop = 0
	nod = 0
	_hip_shift = 0
	stumbled.emit()


# 由主动控制者接管落稳后的支撑动作。沿用现有 IK 和地面约束，不重置角色。
func drive_recovery(dt: float, hips: Vector2, tilt: float, soles: Array[Vector2], palms: Array[Vector2], flatten: float, finish_rise: bool) -> void:
	clock += dt
	_step_time = dt
	_free_pose = false
	_reset_balance()
	danger = 0
	rig.position = hips
	chest.position.y = 0
	_roll = tilt
	chest.rotation = tilt
	for i in 2:
		_shoe_roll[i] = move_toward(_shoe_roll[i],0.0,flatten*dt)
		feet[i] = soles[i] - Vector2.DOWN*shoe_depth(i)
		pinned[i] = false
		hands[i] = (palms[i]-_local(arms[i])).rotated(-tilt)
	_limbs(1.0)
	queue_redraw()
	if finish_rise:
		elbow_sign = [1.0,-1.0]
		lean = tilt
		_motion.resume_balance()


func _advance_motion(dt: float) -> void:
	var was_airborne := _motion.phase == Motion.Phase.FALLING
	_motion.advance(dt)
	rig.position = _motion.hips
	_roll = _motion.roll
	chest.rotation = _roll
	for i in 2:
		_apply_motion(i)
	if was_airborne and on_floor(): hit_floor.emit()


func _apply_motion(i: int) -> void:
	if legs[i].pose.accepts_motion():
		feet[i] = _motion.feet[i]
		_shoe_roll[i] = _motion.shoe_roll[i]
	if arms[i].pose.accepts_motion():
		hands[i] = (_motion.palms[i] - _local(arms[i])).rotated(-chest.rotation)
		elbow_sign[i] = _motion.elbows[i]


func _upper_support() -> bool:
	# 支点要在髋部前方，能托住胸口。髋后的脚掌无法阻止上身继续倒下。
	var distance := absf(sin(chest.rotation)) * CHEST_HEIGHT
	for part in contacts:
		if part in [HAND, HAND+1, ELBOW, ELBOW+1] and (contacts[part].x - rig.position.x) * _motion.fall_dir >= distance:
			return true
	return false


# 支撑掌不松开。失衡后围绕承重手下落，直到脚或膝重新接地。
func _tip_about_hands(dt: float) -> void:
	if danger < 0.75 or held >= 0 or not pinned.has(true) or (mass_center.x >= support_span.x and mass_center.x <= support_span.y):
		_tip_speed = 0
		return
	var side := signf(mass_center.x - (support_span.x + support_span.y) * 0.5)
	var fixed := [contacts.has(FOOT), contacts.has(FOOT+1)]
	var before := rig.position
	var angle := chest.rotation
	_tip_speed = minf(2.1, _tip_speed + 5 * dt)
	var turn := side * _tip_speed * dt
	var pivot: Vector2 = braces[0 if pinned[0] and (side < 0 or not pinned[1]) else 1]
	var goal := pivot + (before - pivot).rotated(turn) + Vector2.DOWN * _tip_speed * dt * 42
	_project_core(goal, angle + turn, fixed, feet)
	for i in 2:
		if fixed[i]: continue
		var origin := before + legs[i].position
		var hip := _pose_hips + legs[i].position
		var next := hip + (feet[i] - origin).rotated(turn)
		next.y = minf(surface_y(next.x) - shoe_depth(i), next.y + _tip_speed * dt * 160)
		feet[i] = hip + legs[i].constrain(next - hip)


func _apply_core() -> void:
	rig.position = _pose_hips
	_roll = _pose_angle
	chest.rotation = _roll
	chest.position.y = 0
	_limbs(_drag_weight())


# 自由摆姿和落地动画结束后共用。沿整副骨架下落，最近的真实支点先接地。
func _settle_body(dt: float, previous_y: float) -> void:
	if _floor_gap <= 0.5:
		_descent_speed = 0.0
		return
	_descent_speed += Motion.GRAVITY * dt
	# 躯干拖动可以改变姿势，但不能在没有支点时提起整个人。
	var lift := maxf(0.0, previous_y - rig.position.y)
	var distance := minf(_floor_gap, lift + _descent_speed * dt)
	rig.position.y += distance
	_pose_hips = rig.position
	for i in 2: feet[i].y += distance
	_limbs(1.0)
	if _floor_gap <= 0.5: _descent_speed = 0.0


func _physics_process(dt: float) -> void:
	dt *= stage_rate
	queue_redraw()
	clock += dt
	_step_time = dt
	sway.sample(self, dt)
	_advance_drag(dt)
	if not _free_pose and pinned.has(true) and not fallen:
		_free_pose = true
		_pose_hips = rig.position
		_pose_angle = chest.rotation
	for i in 2:
		# 原支撑面被移走后，手掌不能锁在旧高度。
		if pinned[i] and surface_y(braces[i].x, braces[i].y + HAND_RADIUS) > braces[i].y + HAND_RADIUS + 1.0:
			pinned[i] = false
	if _free_pose:
		var previous_y := rig.position.y
		# 落地缓冲期间接管躯干后，只推进动画时钟，避免永远停在缓冲状态。
		if _motion.active(): _motion.advance(dt)
		if not fallen: _tip_about_hands(dt)
		_apply_core()
		var tilt := wrapf(_pose_angle, -PI, PI)
		var can_balance := held < 0 and absf(tilt) <= deg_to_rad(bend_limit)
		if fallen:
			_settle_body(dt, previous_y)
			# 同一次抓取途中落脚就能借力，取消时仍可还原原始脚位。
			if held in [CHEST, HIP]:
				for i in 2:
					if not _saved.fixed[i] and contacts.has(FOOT+i):
						_saved.fixed[i] = true
						_saved.soles[i] = _local(legs[i].tip)
			# 手动把身体撑离地面后，交还给普通支撑解算，保留所有支点和姿势。
			var foot_support := contacts.has(FOOT) or contacts.has(FOOT+1)
			var clear := surface_y(rig.position.x) - rig.position.y > 59.5
			if can_balance and foot_support and clear:
				_motion.resume_balance()
				_reset_balance()
				danger = 0
		if not fallen:
			_update_balance(dt)
			if can_balance and not fallen and not pinned.has(true) and planted(0) and planted(1):
				# 双脚重新承重后沿用当前姿势，恢复常规迈步和跪姿求解。
				_free_pose = false
				lean = tilt
				var correction := rig.position - _pelvis_target()
				_hip_shift += correction.x
				drop += correction.y
		return
	if fallen:
		if _motion.active():
			_advance_motion(dt)
		elif held < 0:
			_motion.settle_chest(dt, _upper_support())
			if pinned.has(true):
				_project_core(rig.position, _motion.roll, [false, false], feet)
				_motion.roll = _pose_angle
				rig.position = _pose_hips
			_roll = _motion.roll
			chest.rotation = _roll
		_limbs(1.0 - exp(-balance_speed * dt))
		if _motion.phase == Motion.Phase.RESTING: _settle_body(dt, rig.position.y)
		return
	if _lifting >= 0 and not _saved.seated and not motor.active: _lift_knee(_lifting)
	var target := _pelvis_target()
	_update_balance(dt)
	if fallen: return
	var last_hips := rig.position
	var last_angle := chest.rotation
	# 稳定时快速到位，失衡后逐渐恢复承重动作的节奏。
	var rate := balance_speed * (1.0 + 1.5 * pose_stiffness * (1.0 - danger))
	_solve(1.0 - exp(-rate * dt), target)
	_hip_velocity = _hip_velocity.lerp((rig.position - last_hips) / dt, 1.0 - exp(-20 * dt))


func _draw() -> void:
	if fallen or not is_physics_processing(): return
	# 鞋底贴地时影子收紧，离开台面时影子变浅。
	for i in 2:
		var ankle := feet[i]
		var floor_y := surface_y(ankle.x, ankle.y + shoe_depth(i))
		var lift := smoothstep(0, 160, floor_y - ankle.y - shoe_depth(i))
		draw_set_transform(Vector2(ankle.x, floor_y), 0, Vector2(1, 0.13))
		InkStamp.disc(self, Vector2.ZERO, 51 - 19 * lift, Color(0.18, 0.07, 0.04, 0.37 - 0.27 * lift))
	draw_set_transform(Vector2.ZERO)


# 纸偶质量按 100 份分配。躯干和头占 60，每侧手臂占 5，腿占 15。
func _weigh_pose() -> void:
	var total := 42.0 * controls[CHEST] + 10.0 * rig.position + 8.0 * controls[HEAD]
	for i in 2:
		var knee := controls[KNEE+i]
		var elbow := controls[ELBOW+i]
		total += 9.0 * _local(legs[i]).lerp(knee, 0.46) + 6.0 * knee.lerp(controls[FOOT+i], 0.57)
		total += 3.0 * _local(arms[i]).lerp(elbow, 0.5) + 2.0 * elbow.lerp(controls[HAND+i], 0.62)
	mass_center = (total + load_moment) / (100.0 + load_weight)
	var lo := INF
	var hi := -INF
	for part in contacts:
		var half_width: float = SUPPORT_WIDTH[part - part % 2]
		lo = minf(lo, contacts[part].x - half_width)
		hi = maxf(hi, contacts[part].x + half_width)
	if not contacts.is_empty() and not wall.touching.is_empty():
		if wall.from_right: lo=minf(lo,wall.x)
		else: hi=maxf(hi,wall.x)
	support_span = Vector2(lo, hi) if not contacts.is_empty() else Vector2.ONE * rig.position.x


func _update_balance(dt: float) -> void:
	var single := wall.touching.is_empty() and contacts.size() == 1 and (contacts.has(FOOT) or contacts.has(FOOT+1))
	var support := 1 if contacts.has(FOOT+1) else 0
	support_side = support if single else -1
	var offset := mass_center.x - (support_span.x + support_span.y) * 0.5
	balance_offset = offset if single else 0.0
	var excess := maxf(support_span.x - mass_center.x, mass_center.x - support_span.y)
	var rate := -1.85
	if contacts.is_empty():
		rate = 1.0 / grace
	elif excess > 3:
		rate = lerpf(0.6, 1.1, smoothstep(3, 38, excess)) / grace
	elif single and (absf(offset) > BALANCE_RADIUS or (danger > 0.15 and absf(offset) > 6)):
		rate = (1.0 + 0.46 * smoothstep(20, 76, absf(offset))) / single_leg_time
	danger = clampf(danger + dt * rate, 0, 1)
	var direction := signf(offset) if absf(offset) > 6 else _drift
	if is_zero_approx(direction): direction = 1.0 if support == 0 else -1.0
	if rig.position.x < 510 + extension_left: direction = 1.0
	if rig.position.x > 1140 + extension_right: direction = -1.0
	_drift = lerpf(_drift, signf(direction), 1.0 - exp(-8 * dt)) if danger > 0 else 0.0
	_strain = smoothstep(0.14, 0.91, danger)
	_buckle = pow(maxf(0, (danger - 0.55) / 0.45), 2)
	_sway = _strain * (sin(clock * 5.6) + 0.36 * sin(clock * 10.3))
	if danger >= 1 and not pinned.has(true): _collapse(_drift)


func _pelvis_target() -> Vector2:
	if held >= 0 and _saved.braced and (held in [FOOT, FOOT+1] or _lifting >= 0 or _stepping >= 0):
		return _saved.pelvis
	var pelvis_x := (feet[0].x + feet[1].x) * 0.5
	var reference := (feet[0].y + feet[1].y) * 0.5
	for i in 2:
		# 支撑转移只跟脚的实际高差走。悬脚横过台沿时，下方地面可瞬变，髋部不能跟着跳。
		var lift := feet[1-i].y + shoe_depth(1-i) - feet[i].y - shoe_depth(i)
		if lift > 0:
			var t := clampf(lift / 100, 0, 0.87)
			# 迈步时髋部跟着膝盖向前，单纯提膝时仍把重心移向支撑脚。
			var shift := t
			if _stepping == i:
				var travel := absf(feet[i].x - _saved.foot.x)
				shift *= 1.0 - 0.92 * smoothstep(0, 46, travel)
			pelvis_x = lerpf(pelvis_x, feet[1-i].x, shift)
			reference = lerpf(reference, feet[1-i].y, t)
	# 手动移髋在自动承重修正之后叠加，单脚站时也保留全部行程。
	pelvis_x += _hip_shift
	return Vector2(pelvis_x, reference - 194 + drop)


func _drag_weight() -> float:
	return 1.0 - exp(-lerpf(48, 150, pose_stiffness) * _step_time)


func _joint_rate(limb: Limb) -> float:
	if limb.pose.accepts_motion(): return joint_speed
	return joint_speed * (1.0 + 0.65 * pose_stiffness)


func _breath() -> float:
	return sin(clock * 2.65) * (1.0 - pose_stiffness)


# 蹲下时膝盖先碰地，优先收回横移，保留蹲深。跨台阶时可沿原路退回。
func _limit_crouch(goal: Vector2) -> Vector2:
	var fixed := [planted(0), planted(1)]
	if _legs_fit(goal, fixed, feet): return goal
	# 仅沿上帧到目标的连续路径缩短位移，不跳到双脚中点的另一组解。
	var safe := rig.position
	if not _legs_fit(safe, fixed, feet): return goal
	# 膝盖被台面托住后，仍可沿水平方向挪胯，直到膝盖越过边缘。
	var sideways := Vector2(goal.x, safe.y)
	if sideways.y <= surface_y(sideways.x, safe.y + HIP_DEPTH) - HIP_DEPTH and _legs_fit(sideways, fixed, feet):
		safe = sideways
	for n in 12:
		var point := safe.lerp(goal, 0.5)
		if point.y <= surface_y(point.x, rig.position.y + HIP_DEPTH) - HIP_DEPTH and _legs_fit(point, fixed, feet):
			safe = point
		else:
			goal = point
	return safe


func _solve(weight: float, target: Vector2) -> void:
	var pelvis_x := target.x
	if _adjusting and held in [KNEE, KNEE+1]:
		weight = 1.0
	elif held in [CHEST, HIP]:
		weight = _drag_weight()
	# 先向支撑侧收髋找平衡，膝盖发软后再向失衡侧倒去。
	var knee_down := kneeling >= 0 and contacts.has(KNEE + kneeling)
	if not knee_down: pelvis_x += 7 * _sway + _drift * (41 * _buckle - 6 * _strain)
	pelvis_x = lerpf(rig.position.x, pelvis_x, weight)
	# 两个圆的共同可达区：不管哪条腿支撑，骨长都不随指针拉伸。
	var top := -INF
	var bottom := INF
	for i in 2:
		var center_x := feet[i].x - legs[i].position.x
		# 腿接近水平时沿可达圆收髋，避免横移一点就垂直弹起。
		var delta := Vector2(pelvis_x - center_x, target.y - feet[i].y)
		var lateral := smoothstep(0.5, 0.85, absf(delta.normalized().x))
		pelvis_x = lerpf(pelvis_x, center_x + delta.limit_length(REACH).x, lateral)
		pelvis_x = clampf(pelvis_x, center_x - REACH + 1, center_x + REACH - 1)
	for i in 2:
		var dx: float = feet[i].x - legs[i].position.x - pelvis_x
		var h := sqrt(maxf(0, REACH * REACH - dx * dx))
		top = maxf(top, feet[i].y - h)
		bottom = minf(bottom, feet[i].y + h)
	var y := target.y
	if not knee_down: y += _strain * (16 + 4 * sin(clock * 10.3)) + 44 * _buckle
	# 髋部是有厚度的，靠近台沿时允许擦边坐下，最多抬高 6 像素。
	var floor_cap := surface_y(pelvis_x, rig.position.y + HIP_DEPTH - SEAT_LIP) - HIP_DEPTH
	var pelvis_y := clampf(lerpf(rig.position.y, y, weight), top, minf(bottom, floor_cap))
	# 坐下时消除最后几像素的悬空。把支撑高度写回蹲深，下一次上提直接脱离。
	var lifting_core: bool = held in [HIP, CHEST] and drop < _saved.drop
	if not lifting_core and floor_cap + HIP_DEPTH < ground_at(pelvis_x) and floor_cap - pelvis_y <= 3.0 and top <= floor_cap:
		if held in [HIP, CHEST] or contacts.has(HIP):
			pelvis_y = floor_cap
			if held < 0: drop += floor_cap - target.y
	var goal := Vector2(pelvis_x, pelvis_y)
	rig.position = _limit_crouch(goal)
	# 松手后消除膝盖触地挡住的那段位移，重新抓胯就能立即往回拖。
	if held < 0 and not knee_down and _strain == 0 and rig.position != goal:
		_hip_shift += rig.position.x - goal.x
		drop += rig.position.y - goal.y
	var tilt := lean + 0.13 * _sway + 0.024 * _strain * sin(clock * 26)
	tilt = lerpf(tilt, _drift * 1.21, 0.71 * _buckle)
	_roll = lerp_angle(_roll, tilt, weight)
	# 呼吸只起伏胸腔，避免接近伸直的双膝随呼吸明显摆动。
	chest.position.y = 0.0 if pinned.has(true) else _breath() * breathing
	chest.rotation = _roll
	_limbs(weight)


# 末端和中间关节共用台面约束。保留可达的支点，否则让自由末端沿骨长圆弧让位。
func _floor_chain(limb: Limb, end: Vector2, upper: float, lower: float, radius: float, depth: float, previous_mid: Vector2, previous_tip: Vector2) -> bool:
	var base := _local(limb)
	var mid := _local(limb.middle)
	var tip := mid + Vector2.DOWN.rotated(limb.middle.global_rotation) * lower
	var clipped := mid.y > surface_y(mid.x, previous_mid.y + radius) - radius + 0.01
	if clipped:
		mid = _contact_solver.project(base, mid, upper, radius, previous_mid)
		limb.rotation = Vector2.DOWN.angle_to(mid - base) - limb.get_parent().global_rotation
		tip = mid + (end - mid).normalized() * lower
	if tip.y > surface_y(tip.x, previous_tip.y + depth) - depth + 0.01:
		clipped = true
		tip = _contact_solver.project(mid, tip, lower, depth, previous_tip)
	if is_finite(wall.x):
		var joint:=wall.project(base,mid,upper,radius,surface_y(mid.x)-radius,previous_mid)
		if joint!=mid:
			# 只让关节沿障碍物滑动。翻到另一个解会和下一帧的弯向互相争夺。
			clipped=true
			mid=joint
			limb.rotation=Vector2.DOWN.angle_to(mid-base)-limb.get_parent().global_rotation
			tip=mid+(end-mid).normalized()*lower
			if tip.y>surface_y(tip.x)-depth: tip=_contact_solver.project(mid,tip,lower,depth,previous_tip)
		var edge:=24.0 if radius==ELBOW_RADIUS else 40.0
		var previous_end:=previous_tip
		var foot_offset:=Vector2.ZERO
		if radius!=ELBOW_RADIUS:
			var slot:=int(limb==legs[1])
			foot_offset=Vector2(12*(slot*2-1),12).rotated(_shoe_roll[slot])
			previous_end=controls[FOOT+slot]-foot_offset
		var final_point:=wall.project(mid+foot_offset,tip+foot_offset,lower,edge,surface_y(tip.x)-depth+foot_offset.y,previous_end+foot_offset)-foot_offset
		clipped=clipped or tip!=final_point
		tip=final_point
	limb.middle.rotation = (mid - base).angle_to(tip - mid)
	return clipped


# 在肢体解算前处理梁底。头或胸已经进入时，限制向上的运动，绝不横移整个人。
func _under_beam() -> void:
	var rise:=0.0
	for part in [HEAD,CHEST,HIP]:
		var radius:float=wall.RADII[part]
		if not wall.below(controls[part],radius): continue
		var pt:=rig.position
		if part==HEAD: pt=_local(neck)+Vector2.UP.rotated(chest.rotation+neck.rotation)*62
		elif part==CHEST: pt+=Vector2.UP.rotated(chest.rotation)*CHEST_HEIGHT
		if wall.span(pt.x,radius): rise=maxf(rise,wall.bottom+radius+0.2-pt.y)
	if rise<=0: return
	var space:=maxf(0,surface_y(rig.position.x)-HIP_DEPTH-rig.position.y)
	if rise>space:
		# 地板和梁底之间没有继续转身的空间，保留上次的躯干角度。
		chest.rotation=Vector2.UP.angle_to(controls[CHEST]-controls[HIP])
		_roll=chest.rotation
		neck.rotation=Vector2.UP.angle_to(controls[HEAD]-controls[CHEST])-chest.rotation
		rig.position.y=maxf(rig.position.y,controls[HIP].y)
	else: rig.position.y+=rise
	if _free_pose:
		_pose_hips=rig.position
		_pose_angle=chest.rotation

func _limbs(weight: float) -> void:
	var head_weight := _drag_weight() if held == HEAD else weight
	var head_lag := sway.offset(4).dot(Vector2.RIGHT.rotated(chest.rotation + nod)) / 62.0
	neck.rotation = lerp_angle(neck.rotation, nod + head_lag - 0.09 * _roll + _breath() * 0.016, head_weight)
	if is_finite(wall.bottom): _under_beam()
	for i in 2:
		var side := i * 2 - 1
		var leg := legs[i]
		var knee := leg.middle
		var ankle := leg.tip
		var offset := feet[i] - _local(leg) + sway.offset(FOOT+i)
		leg.solve(offset, _knee_side[i], _step_time, _joint_rate(leg), planted(i))
		var clipped := _floor_chain(leg, feet[i], Rig.THIGH, Rig.SHIN, KNEE_RADIUS, shoe_depth(i), controls[KNEE+i], feet[i])
		# 记录碰撞，以便松手时从真实踝点接续，避免脚瞬移到未踩到的地面。
		if held == FOOT+i and not _adjusting:
			_foot_blocked = clipped
		ankle.rotation = _shoe_roll[i] - leg.rotation - knee.rotation
		controls[FOOT+i] = _local(ankle) + Vector2(12 * side, 12).rotated(_shoe_roll[i])
		controls[KNEE+i] = _local(knee)
		var arm := arms[i]
		var elbow := arm.middle
		var wrist := arm.tip
		var base := _local(arm)
		var aim := base + hands[i].rotated(chest.rotation) + sway.offset(i)
		# 空闲手先向外张开，失衡一侧再向下探。保留玩家原姿势以便救回后复原。
		if not carrying[i] and not fallen and not pinned[i] and arm.pose.accepts_motion():
			var reach := Vector2(side * 161, 26 - 42 * side * _drift + side * 32 * _sway)
			reach = reach.lerp(Vector2(side * 118, 124), maxf(0, side * _drift) * _buckle)
			aim = aim.lerp(base + reach, _strain * 0.93)
		# 手未主动摆过时，避免随其它部位的运动擦地。已触地的手始终由支点控制。
		if not carrying[i] and arm.pose.accepts_motion() and not fallen and not pinned[i] and held >= 0:
			aim.y = minf(aim.y, surface_y(aim.x, controls[i].y + HAND_RADIUS) - HAND_RADIUS - 7)
		if pinned[i]:
			aim = braces[i]
		aim.y = minf(aim.y, surface_y(aim.x, controls[i].y + HAND_RADIUS) - HAND_RADIUS)
		aim.x = clampf(aim.x, 176 + extension_left, 1420 + extension_right)
		if is_finite(wall.x): aim=wall.slide(aim,controls[i],HAND_RADIUS)
		elbow.rotation += arm.axis_offset
		arm.solve((aim-base).rotated(-chest.rotation), elbow_sign[i], _step_time, _joint_rate(arm), pinned[i], true)
		_floor_chain(arm, aim, Rig.UPPER_ARM, arms[i].reach, ELBOW_RADIUS, HAND_RADIUS, controls[ELBOW+i], controls[i])
		elbow.rotation -= arm.axis_offset
		wrist.rotation = arm.end_angle
		controls[i] = _local(wrist) + Vector2.DOWN.rotated(chest.rotation + arm.rotation + elbow.rotation + wrist.rotation) * PALM
		controls[ELBOW+i] = _local(elbow)
	controls[HEAD] = _local(neck) + Vector2.UP.rotated(chest.rotation + neck.rotation) * 62
	controls[HIP] = rig.position
	controls[CHEST] = rig.position + Vector2.UP.rotated(chest.rotation) * CHEST_HEIGHT
	wall.sample(controls)
	_read_contacts()
	_weigh_pose()
	if not _motion.active():
		for i in 2:
			if not pinned[i] and held != i and contacts.has(i) and controls[i].y + HAND_RADIUS >= surface_y(controls[i].x) - 0.5:
				pinned[i] = true
				braces[i] = controls[i]
