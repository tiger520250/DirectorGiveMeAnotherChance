extends RefCounted
## 以排练室的手掌目标驱动开场，玩家按下时保持同一套关节与支撑。
const Body = preload("res://theatre/body.gd")
const Rise = preload("res://theatre/rise_motion.gd")
var custom_face:=false
const REST := 5.0
const HOME := 1110.0
var home_x := HOME
var quiet := REST
var beat := 0.0
var rise: Rise
var manual := false

func start(body: Body) -> void:
	custom_face=false
	quiet = REST
	beat = 0.0
	rise = null
	manual = false
	body.terrain = Callable()
	body.foot_barrier = _edge
	body.reset_pose(home_x)
	body.elbow_sign[0] = -1.0
	body.hands[0] = Vector2(-130,-31)
	body.hands[1] = Vector2(24,113)
	body.set_physics_process(true)

func _edge(_from: Vector2, goal: Vector2, _depth: float) -> float:
	return clampf(goal.x,home_x-166,home_x+150)

func take_over(body: Body) -> void:
	quiet = 0
	manual = true
	rise = null
	body.set_physics_process(true)

func tick(stage, dt: float) -> void:
	var b: Body = stage.body
	if stage.detail.visible: return
	if stage.pointer.selected>=0 or b.held>=0:
		take_over(b)
		return
	quiet += dt
	if quiet < REST: return
	if manual:
		if b.fallen and not b.on_floor(): return
		stage.pointer.reset_selection()
		manual = false
		beat = 0.0
		if b.fallen or b.pinned.has(true) or b.kneeling>=0 or not b.planted(0) or not b.planted(1) or b.rig.position.y>510:
			rise = Rise.new(b)
			rise.center = clampf(b.rig.position.x,home_x-100,home_x+90)
			b.set_physics_process(false)
	if rise:
		if rise.advance(b,dt):
			b.reset_pose(rise.center)
			b.set_physics_process(true)
			rise = null
		return
	beat += dt
	var t := fmod(beat,15.0)
	var wave := 1.0-smoothstep(2.2,3.3,t)+smoothstep(13.6,15,t)
	var bow := smoothstep(4.0,4.9,t)*(1.0-smoothstep(5.4,6.4,t))
	var flourish := smoothstep(7.4,8.3,t)*(1.0-smoothstep(9.5,10.3,t))
	var listen := smoothstep(10.7,11.6,t)*(1.0-smoothstep(12.6,13.4,t))
	# 双人同台看本时，收小自动鞠躬和展臂；手动摆姿不受影响。
	var duet:bool=stage.room and stage.room.dancing() and stage.room.dance.phase=="bill"
	if duet: bow*=0.46
	var swing := sin(beat*TAU/0.75)
	var rate := 1.0-exp(-dt*6.2)
	var left := Vector2(-58,146).lerp(Vector2(-129+25*swing,-43+10*cos(beat*TAU/0.75)),wave)
	left = left.lerp(Vector2(-166,-22),flourish).lerp(Vector2(-84,-69),listen)
	var right := Vector2(22,112).lerp(Vector2(144,-82),flourish).lerp(Vector2(71,145),bow)
	if duet:
		left.x=maxf(left.x,-63.0)
		right.x=minf(right.x,56.0)
		left.y-=wave*35.0
	b.lean = lerpf(b.lean,-0.065*wave-0.59*bow+0.12*flourish-0.18*listen,rate)
	b.drop = lerpf(b.drop,19*bow+4*flourish,rate)
	b.nod = lerpf(b.nod,-0.09*wave-0.36*bow+0.14*flourish+0.29*listen+0.035*sin(beat*2),rate)
	b.elbow_sign[0] = -1.0
	b.elbow_sign[1] = -1.0
	b.hands[0] = b.hands[0].lerp(left,rate)
	b.hands[1] = b.hands[1].lerp(right,rate)
	b.arms[0].set_end_angle(lerp_angle(b.arms[0].end_angle,wave*(0.49-0.34*swing)+0.35*flourish,rate))
	b.arms[1].set_end_angle(lerp_angle(b.arms[1].end_angle,0.54-0.9*flourish,rate))
	if custom_face: return
	var face := b.rig.expression
	var blink := fmod(beat,3.75)
	for i in 2:
		face.upper[i] = 0.08+0.85*(1.0-smoothstep(0,0.12,absf(blink-2.72)))
		face.gaze[i] = Vector2(-0.45*wave+0.6*listen,0.48*bow)
		face.corners[i].y = -0.3-0.35*flourish
		face.brows[i].y = -0.38*listen if i==0 else 0.0
	face.notify_animated()
