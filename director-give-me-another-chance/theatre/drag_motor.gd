extends RefCounted
## One motor per active performer, in stage pixels. No timers or per-event integration.
const Sway := preload("res://theatre/pose_sway.gd")
const MASS := [0.82, 0.82, 1.15, 1.15, 1.26, 1.26, 1.0, 1.0, 0.95, 1.38, 1.5]
const DEFAULTS := {"weight":1.65, "drive":1.65, "brake":1.65, "inertia":1.85, "damping":0.65, "coupling":1.65, "hold":0.75}
var settings := DEFAULTS.duplicate()
var active := false
var target := Vector2.ZERO
var point := Vector2.ZERO
var velocity := Vector2.ZERO
var swing := 0.0
var _swing_speed := 0.0
var _mass := 1.0
var _last_velocity := Vector2.ZERO
var _swing_drive := 0.0
var _acceleration := Vector2.ZERO
var ticks := 0


func start(part: int, origin: Vector2) -> void:
	stop()
	_mass = MASS[part]
	point = origin
	target = origin
	active = true


func stop() -> void:
	active = false
	ticks = 0
	velocity = Vector2.ZERO
	_last_velocity = Vector2.ZERO
	_acceleration = Vector2.ZERO
	_swing_drive = 0.0
	swing = 0.0
	_swing_speed = 0.0


func moving() -> bool:
	return active and (point != target or not velocity.is_zero_approx() or swing != 0.0 or _swing_speed != 0.0)


func advance(dt: float) -> Vector2:
	if dt <= 0: return point
	ticks += 1
	var mass: float = _mass * settings.weight
	var drive: float = 22500.0 * settings.drive / mass
	var brake: float = 31000.0 * settings.brake / mass
	var offset := target - point
	var distance := offset.length()
	var direction := offset.normalized()
	# Discrete braking distance includes this tick. Slow tracking has no smoothing tail.
	var half_tick := 0.5 * brake * dt
	var speed := minf(1580.0 / sqrt(_mass), sqrt(half_tick*half_tick + 2.0*brake*distance) - half_tick)
	var desired := direction * minf(speed, distance / dt)
	var slowing := velocity.dot(desired - velocity) < 0.0
	velocity = velocity.move_toward(desired, (brake if slowing else drive) * dt)
	if velocity.dot(direction) * dt >= distance - 0.001 and velocity.length() <= brake * dt + 0.01:
		point = target
	else:
		point += velocity * dt
	_swing_drive = smoothstep(240.0, 790.0, maxf(velocity.length(), _last_velocity.length()))
	_acceleration = (velocity - _last_velocity) / dt
	_last_velocity = velocity
	return point


# Discard the portion still pushing past a contact. The pose's slip absorbs the same
# excess, so the next reverse movement works even if the pointer is far offstage.
func block(excess: Vector2) -> Vector2:
	if not active or excess.length_squared() < 0.0001: return excess
	var normal := excess.normalized()
	var skip := normal * maxf(0, (target - point).dot(normal))
	point += skip
	velocity -= normal * maxf(0, velocity.dot(normal))
	_last_velocity = velocity
	return excess + skip


# Tangential acceleration of an elbow/knee drives its free lower segment.
# A damped spring returns it to the artist's bend without adding any gravity.
func trail(axis: Vector2, dt: float) -> float:
	if not active or dt <= 0: return 0.0
	var distance := axis.length()
	var ratio := Sway.reach_ratio(distance)
	var omega: float = 23.0 * sqrt(settings.hold) * Sway.response(ratio)
	var torque := -axis.normalized().cross(_acceleration) / maxf(50.0, distance)
	var strength: float = settings.inertia * settings.coupling * _swing_drive * Sway.amplitude(ratio)
	var impulse := clampf(torque, -340.0, 340.0) * strength
	var steps := maxi(1, ceili(dt * 120.0))
	var h := dt / steps
	for j in steps:
		_swing_speed += (impulse - swing * omega * omega - 1.25 * settings.damping * omega * _swing_speed) * h
		swing = clampf(swing + _swing_speed * h, -0.57, 0.57)
	if absf(swing) < 0.0003 and absf(_swing_speed) < 0.01:
		swing = 0.0
		_swing_speed = 0.0
	return swing
