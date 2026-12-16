extends RefCounted
## 从本次落地姿势取样：手掌着地，左右收脚，最后蹬地站起。
const Body = preload("res://theatre/body.gd")
const DURATION := 2.18
var time := 0.0
var origin: Vector2
var angle: float
var side: float
var center: float
var floor_y: float
var soles: Array[Vector2] = []
var palms: Array[Vector2] = []
var support: int


func _init(actor: Body) -> void:
	origin = actor.rig.position
	angle = actor.chest.rotation
	side = signf(angle)
	support = 1 if side>0 else 0
	var left := actor.limit_left+60 if origin.x<0 else Body.WALLS[-1]+61
	center = clampf(origin.x+side*20,left,actor.limit_right-60)
	floor_y = actor.surface_y(center)
	for i in 2:
		soles.append(actor.feet[i]+Vector2.DOWN*actor.shoe_depth(i))
		palms.append(actor.controls[i])


func advance(actor: Body, dt: float) -> bool:
	time += dt
	var tuck := smoothstep(0.31,1.18,time)
	var rise := smoothstep(1.15,DURATION,time)
	var release := smoothstep(1.16,1.84,time)
	var hips := origin.lerp(Vector2(center,floor_y-88),tuck)
	hips.y = lerpf(hips.y,floor_y-Body.SOLE-194,rise)
	var tilt := lerpf(angle,side*0.79,tuck)*(1.0-rise)
	var feet: Array[Vector2] = []
	var hands: Array[Vector2] = []
	for i in 2:
		var s := i*2-1
		var delay := 0.32 if i==support else 0.72
		var step := smoothstep(delay,delay+0.47,time)
		var foot := soles[i].lerp(Vector2(center+s*55,floor_y),step)
		foot.y = minf(foot.y,actor.surface_y(foot.x))-sin(PI*step)*24
		feet.append(foot)
		var shoulder := hips+actor.arms[i].position.rotated(tilt)
		var rest := shoulder+Vector2(s*53,151).rotated(tilt)
		var brace_x := center+side*165
		var brace := Vector2(brace_x,actor.surface_y(brace_x)-Body.HAND_RADIUS)
		var goal := brace.lerp(rest,release) if i==support else shoulder+Vector2(s*112,55).lerp(Vector2(s*53,151),rise)
		hands.append(palms[i].lerp(goal,smoothstep(0.05,0.47,time)))
	actor.drive_recovery(dt,hips,tilt,feet,hands,6.0,time>=DURATION)
	return time>=DURATION
