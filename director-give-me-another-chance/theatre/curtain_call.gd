extends RefCounted
## 只接管终场姿势。脚下的地面、手持物、角色表情和横向站位沿用本场。
var solo := false
var ensemble := false
var released := false
var players := []
var elapsed := 0.0
const Rise = preload("res://theatre/rise_motion.gd")

func _init(stage, single := false, cast: Array = []) -> void:
	solo = single
	ensemble = not cast.is_empty()
	var actors := cast if ensemble else ([stage.body] if solo else [stage.body,stage.partner.body])
	for actor in actors:
		actor.set_physics_process(false)
		var low: bool = actor.fallen or actor.kneeling>=0 or actor.rig.position.y>540 or actor.pinned.has(true)
		players.append({"actor":actor,"rise":Rise.new(actor) if low else null,"time":0.0,"origin":actor.rig.position,"angle":actor.chest.rotation,"hands":actor.controls.slice(0,2),"feet":[actor.feet[0]+Vector2.DOWN*actor.shoe_depth(0),actor.feet[1]+Vector2.DOWN*actor.shoe_depth(1)]})

func advance(stage, dt: float) -> void:
	elapsed += dt
	_pose(stage,dt)
	# 工坊只替换结算单，不改变鞠躬结束时交还操控的时机。
	if ensemble: return
	var run = stage.show_run
	var report = run.reception
	report.age += dt
	report.elapsed += dt
	if not solo and elapsed>=3.4 and elapsed-dt<3.4:
		stage.say(report.audience,3.2)
		stage.audience_speaking = true
	if elapsed>=5.8:
		report.crowd = "watch"
		report.director = "watch"

func _pose(stage, dt: float) -> void:
	for player in players:
		var actor = player.actor
		if not solo and actor==stage.body:
			if released: continue
			if player.time>=2.8:
				released = true
				actor.set_physics_process(true)
				continue
		if player.rise:
			if player.rise.advance(actor,dt):
				player.rise = null
				player.origin = actor.rig.position
				player.angle = actor.chest.rotation
				player.hands = actor.controls.slice(0,2)
				for i in 2: player.feet[i] = actor.feet[i]+Vector2.DOWN*actor.shoe_depth(i)
			continue
		player.time += dt
		var t: float = player.time
		var x: float = player.origin.x
		var y: float = actor.surface_y(x)
		var u := smoothstep(0.0,0.68,t)
		var bow := smoothstep(0.72,1.5,t)*(1.0-smoothstep(1.86,2.68,t))
		var tilt := lerpf(player.angle,(-0.96 if solo or ensemble else -0.51)*bow+0.014*sin(t*2),u)
		var hips: Vector2 = player.origin.lerp(Vector2(x,y-227+bow*18+1.8*sin(2.4*t)),u)
		var soles: Array[Vector2] = []
		var palms: Array[Vector2] = []
		for i in 2:
			var side := 2*i-1
			var fx := x+side*53
			soles.append(player.feet[i].lerp(Vector2(fx,actor.surface_y(fx)),u))
			var arm := Vector2(side*55,153)
			if i==1: arm = arm.lerp(Vector2(-64,51),bow)
			var goal: Vector2 = hips+(actor.arms[i].position+arm).rotated(tilt)
			palms.append(player.hands[i].lerp(goal,u))
		actor.drive_recovery(dt,hips,tilt,soles,palms,5.0,actor==stage.body and t>=2.8 and (not solo or not stage.farewell))
