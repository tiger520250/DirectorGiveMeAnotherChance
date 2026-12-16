extends RefCounted
## 生成一次摔倒的轨迹。只计算动画样本，不接触节点、输入或玩家摆好的姿势。
const Rig = preload("res://actors/actor_rig.gd")
const EXTENSION := 1200.0
const GRAVITY := 1680.0
const SETTLE := 0.24
const SOLE := 33.0
const HAND_RADIUS := 30.0
const ELBOW_RADIUS := 18.0
const REACH := Rig.THIGH + Rig.SHIN

enum Phase { UPRIGHT, FALLING, SETTLING, RESTING }
var phase := Phase.UPRIGHT
var hips := Vector2.ZERO
var roll := 0.0
var fall := 0.0
var extension_left := 0.0
var extension_right := EXTENSION
var fall_dir := 1.0
var feet: Array[Vector2] = []
var palms := [Vector2.ZERO, Vector2.ZERO]
var elbows := [1.0, -1.0]
var shoe_roll := [0.0, 0.0]
var _level: Callable
var _hip_offsets: Array[Vector2]
var _velocity := Vector2.ZERO
var _start_hips := Vector2.ZERO
var _start_roll := 0.0
var _loose_feet: Array[Vector2] = []
var _loose_hands: Array[Vector2] = []
var _ankle_speed := [0.0, 0.0]
var _fall_seconds := 0.0
var _impact_time := 0.0
var _impact_center := 0.0
var _landing_y := 0.0
var _landing_angle := PI/2
var _landing_hand := Vector2.ZERO
var _elbow_first := false
var _sink_speed := 0.0


func _init(surface: Callable, hip_offsets: Array[Vector2]) -> void:
	_level = surface
	_hip_offsets = hip_offsets


func level(x: float) -> float:
	return _level.call(x)


static func shoe_depth(angle: float, side: int) -> float:
	# 鞋尖比鞋跟长，左右脚镜像后各自计算最低点。
	var toe := sin(angle) * side
	return SOLE * cos(angle) + (50 if toe > 0 else 23) * absf(toe)


func active() -> bool:
	return phase == Phase.FALLING or phase == Phase.SETTLING


func grounded() -> bool:
	return phase == Phase.SETTLING or phase == Phase.RESTING


func collapse(direction: float, pelvis: Vector2, tilt: float, velocity: Vector2,
		ankles: Array[Vector2], hands: Array[Vector2],
		shoulder: Vector2, elbow: Vector2) -> void:
	phase = Phase.FALLING
	fall = 0.0
	fall_dir = direction
	_start_hips = pelvis
	_start_roll = tilt
	_velocity = velocity
	_loose_feet = ankles.duplicate()
	_loose_hands = hands.duplicate()
	feet = ankles.duplicate()
	_ankle_speed = [0.0, 0.0]
	# 保留最后一次屈膝、侧移产生的速度，由剩余高度决定落地时间。
	_fall_seconds = 0
	_velocity.x = clampf(_velocity.x * fall_dir, 0, 180) * fall_dir
	_velocity.y = clampf(_velocity.y, 0, 230)
	_impact_center = clampf(_start_hips.x + fall_dir * 76 + _velocity.x * 0.12, 352 + extension_left, 1240 + extension_right)
	_landing_y = level(_impact_center) - 59
	_plan_brace(shoulder, elbow)
	var distance := maxf(0, _landing_y - _start_hips.y)
	_impact_time = maxf(0.22, (sqrt(_velocity.y ** 2 + 2 * GRAVITY * distance) - _velocity.y) / GRAVITY)


# 只使用迎向地面的手臂。根据摔倒前的伸展方向和落点高度寻找可承重的角度。
func _plan_brace(shoulder: Vector2, elbow: Vector2) -> void:
	var side := 1 if fall_dir > 0 else 0
	var root := _start_hips + shoulder.rotated(_start_roll)
	var reach := _loose_hands[side] - root
	var landing := Vector2(_impact_center, _landing_y)
	_landing_angle = PI/2
	_elbow_first = false
	_sink_speed = 0
	var x := clampf(_impact_center + fall_dir * (202 + reach.x * fall_dir * 0.32), 182 + extension_left, 1418 + extension_right)
	_landing_hand = Vector2(x, level(x) - HAND_RADIUS)
	var palm_down := reach.y > 24 and reach.length() > Rig.UPPER_ARM and reach.x * fall_dir > -95
	if not palm_down and elbow.y < root.y + 12: return
	var angle := clampf(_start_roll * fall_dir + 0.16, 0.64, 1.22)
	while angle < 1.48:
		var base := landing + shoulder.rotated(angle * fall_dir)
		if palm_down and base.distance_to(_landing_hand) < Rig.UPPER_ARM + Rig.FOREARM + Rig.PALM - 10:
			_landing_angle = angle
			return
		# 肘和肩可能分处台阶两侧，按肘点所在的台面验算。
		for surface in [level(base.x), level(base.x + fall_dir * Rig.UPPER_ARM)]:
			var dy: float = surface - ELBOW_RADIUS - base.y
			if dy <= 0 or dy >= Rig.UPPER_ARM - 3: continue
			var dx := sqrt(Rig.UPPER_ARM ** 2 - dy ** 2)
			var joint := base + Vector2(dx * fall_dir, dy)
			var palm := joint + Vector2(fall_dir, -0.64).normalized() * (Rig.FOREARM + Rig.PALM)
			if level(joint.x) == surface and palm.x >= 176 + extension_left and palm.x <= 1420 + extension_right and palm.y <= level(palm.x) - HAND_RADIUS:
				_elbow_first = true
				_landing_angle = angle
				_landing_hand = palm
				return
		angle += 0.025


# 髋已着地。撤掉上身的支点后继续绕髋下沉，重新触地随时能停住。
func settle_chest(dt: float, supported: bool) -> void:
	if supported:
		_sink_speed = 0
		return
	_sink_speed = minf(_sink_speed + dt * 6.0, 2.4)
	roll = move_toward(roll, fall_dir * PI/2, dt * _sink_speed)


# 只结束摔倒状态，骨骼继续采用玩家当前的姿势。
func resume_balance() -> void:
	phase = Phase.UPRIGHT
	fall = 0.0


func advance(dt: float) -> void:
	if not active(): return
	var in_air := _fall_seconds < _impact_time
	_fall_seconds = minf(_fall_seconds + dt, _impact_time + SETTLE)
	fall = _fall_seconds / (_impact_time + SETTLE)
	var time := minf(_fall_seconds, _impact_time)
	var descent := time / _impact_time
	var hit := maxf(0, (_fall_seconds - _impact_time) / SETTLE)
	# 身体先转，髋部加速下坠，触地后沿台面滑出最后一小段。
	var slide := smoothstep(0, _impact_time + 0.14, _fall_seconds)
	hips.x = lerpf(_start_hips.x, _impact_center, slide) + _velocity.x * time * (1.0 - descent)
	var distance := _landing_y - _start_hips.y
	hips.y = _start_hips.y + distance * descent * descent + _velocity.y * time * (1.0 - descent)
	hips.y -= 6 * sin(hit * PI) * (1.0 - hit)
	roll = lerpf(_start_roll, fall_dir * _landing_angle, descent * (0.45 + 0.55 * descent))
	roll -= fall_dir * 0.065 * sin(hit * PI)
	if in_air and _fall_seconds >= _impact_time: phase = Phase.SETTLING
	for i in 2:
		_animate_leg(i, descent, dt)
		_animate_arm(i)
	if fall == 1: phase = Phase.RESTING


func _animate_leg(i: int, descent: float, dt: float) -> void:
	# 两脚向各自身侧滑出，膝盖沿用原弯向。鞋尖只在失重时翘起，落地时收平。
	var side := i * 2 - 1
	var hip := hips + _hip_offsets[i]
	var ankle := feet[i]
	var trailing := side * fall_dir < 0
	var distance := 158.0 if trailing else 83.0
	var x := clampf(_impact_center + side * distance, 176 + extension_left, 1422 + extension_right)
	ankle.x = lerpf(_loose_feet[i].x, x, smoothstep(0.03, 1.0, descent))
	shoe_roll[i] = -side * sin(PI * descent) * (0.88 if trailing else 0.52) if descent < 1.0 else 0.0
	_ankle_speed[i] += dt * GRAVITY
	ankle.y += _ankle_speed[i] * dt
	var ground := level(ankle.x) - shoe_depth(shoe_roll[i], side)
	if ankle.y >= ground or descent >= 1.0:
		ankle.y = ground
		_ankle_speed[i] = 0
	feet[i] = hip + (ankle-hip).limit_length(REACH)


func _animate_arm(i: int) -> void:
	var side := i * 2 - 1
	var catching := side * fall_dir > 0
	var end_x := _impact_center + fall_dir * 16
	var end_hand := _landing_hand if catching else Vector2(end_x, level(end_x) - HAND_RADIUS)
	var timing := smoothstep(0.0, 0.66, fall) if catching else smoothstep(0.12, 0.92, fall)
	palms[i] = _loose_hands[i].lerp(end_hand, timing)
	elbows[i] = -fall_dir if catching and not _elbow_first else fall_dir

# 赛道挡板挡住整个人时，后续摔倒动画也应沿用修正后的落点。
func shift_x(dx:float) -> void:
	hips.x+=dx
	_start_hips.x+=dx
	_impact_center+=dx
	_landing_hand.x+=dx
	for points in [feet,palms,_loose_feet,_loose_hands]:
		for i in points.size(): points[i].x+=dx
