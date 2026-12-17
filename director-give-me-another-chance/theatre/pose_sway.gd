extends RefCounted
## Secondary motion follows the real skeleton, not the pointer. No offset is written to the saved pose.
const HEAD := 4
var _last := PackedVector2Array()
var _lag := PackedVector2Array()
var _rate := PackedVector2Array()
# 距离基于舞台坐标；松手后保留最后的比例，让余摆连续衰减。
var _reach := PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5])
var _angle := 0.0
var _awake := false
var _seeded := false

func _init() -> void:
	_last.resize(5)
	_lag.resize(5)
	_rate.resize(5)

func reset() -> void:
	_seeded = false
	_awake = false
	_lag.fill(Vector2.ZERO)
	_rate.fill(Vector2.ZERO)

func offset(slot: int) -> Vector2:
	return _lag[slot]

static func reach_ratio(distance: float) -> float:
	return smoothstep(0.0, 320.0, distance)

static func amplitude(ratio: float) -> float:
	return lerpf(0.32, 1.55, ratio)

static func response(ratio: float) -> float:
	return lerpf(1.15, 0.82, ratio)

func sample(body, dt: float) -> void:
	if dt <= 0: return
	var driving: bool = body.motor.active and body.held >= 0 and not body._adjusting
	if not driving and not _awake:
		_seeded = false
		return
	var settings: Dictionary = body.motor.settings
	var turn: float = angle_difference(_angle, body.chest.rotation) if _seeded else 0.0
	_angle = body.chest.rotation
	var gain: float = settings.inertia * settings.coupling
	var grip: Vector2 = body.controls[body.held] if driving else Vector2.ZERO
	var base_omega := 24.0 * sqrt(float(settings.hold) / settings.weight)
	var steps := maxi(1, ceili(dt * 120.0))
	var h := dt / steps
	_awake = false
	for slot in 5:
		var index := slot % 2
		var pivot: Vector2
		var locked: bool
		var radius: Vector2
		if slot == HEAD:
			pivot = body._local(body.neck)
			locked = body.held == body.HEAD or body.controls[body.HEAD].y + 55.0 >= body.surface_y(body.controls[body.HEAD].x) - 0.5
			radius = Vector2.UP.rotated(_angle + body.nod) * 62.0
		elif slot < 2:
			pivot = body._local(body.arms[index])
			locked = body.held in [index, body.ELBOW+index] or body.pinned[index] or body.carrying[index] or body.contacts.has(index) or body.contacts.has(body.ELBOW+index)
			radius = body.hands[index].rotated(_angle)
		else:
			pivot = body._local(body.legs[index])
			locked = body.held in [slot, body.KNEE+index] or body.planted(index) or body.contacts.has(slot) or body.contacts.has(body.KNEE+index)
			radius = body.feet[index] - pivot
		var delta := pivot - _last[slot] if _seeded else Vector2.ZERO
		_last[slot] = pivot
		if locked or gain == 0.0:
			_lag[slot] = Vector2.ZERO
			_rate[slot] = Vector2.ZERO
			continue
		# 用未叠加惯性的目标点测距，防止摆动反过来放大自己。
		if driving:
			_reach[slot] = reach_ratio(grip.distance_to(pivot + radius))
		var scale := amplitude(_reach[slot])
		var omega := base_omega * response(_reach[slot])
		var rotation_step := turn if slot < 2 or slot == HEAD or body._free_pose else 0.0
		var speed := (delta + radius.orthogonal() * -rotation_step) / dt
		var influence := smoothstep(255.0, 780.0, speed.length())
		var cap := minf(28.0, 23.0 * scale) if slot == HEAD else 48.0 * scale
		var goal := (-speed * (0.024 * gain * influence * scale)).limit_length(cap) if driving else Vector2.ZERO
		var value := _lag[slot]
		var velocity := _rate[slot]
		for n in steps:
			velocity += ((goal-value)*omega*omega - velocity*(1.35*settings.damping*omega))*h
			value += velocity*h
		if value.length_squared() < 0.0004 and velocity.length_squared() < 0.04:
			value = Vector2.ZERO
			velocity = Vector2.ZERO
		else:
			_awake = true
		_lag[slot] = value.limit_length(cap)
		_rate[slot] = velocity
	_seeded = true
