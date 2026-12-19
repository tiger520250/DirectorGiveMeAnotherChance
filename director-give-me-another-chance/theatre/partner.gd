extends Node2D
## 自主输入控制器。与 Pointer 一样只提交目标，骨长、贴地和失衡归 Performer。
const Body = preload("res://theatre/body.gd")
const Take = preload("res://plays/take.gd")
const Book = preload("res://plays/scene_book.gd")
const COSTUME = preload("res://actors/skins/print/iris.tres")
const Rise = preload("res://theatre/rise_motion.gd")
var _rise: Rise
const Activities = preload("res://theatre/partner_props.gd")
var activities: Activities
const HOME := 993.0
const STRIDE := 48.0
const STEP_TIME := 0.36
const PRACTICE := ["stretch", "bow", "look", "walk", "rest", "curtsy", "warmup"]
@onready var body: Body = $PartnerBody
@onready var stage = get_parent()
@onready var player: Body = $"../Performer"
var take := Take.new()
var action := "rest"
var reply := ""
var reveal := preload("res://theatre/line_reveal.gd").new()
var remaining := 0.0
var elapsed := 0.0
var target_x := HOME
var _swing := -1
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _step := 0.0
var _next_foot := 0
var _offer := -1
var _offered := false
var _bowed := false
var _raised := false
var _fallen := false
var _mail := false
var _blink := 0.0
var _heard := ""
var _quiet := 0.0
var _routine := RandomNumberGenerator.new()


func _ready() -> void:
	body.rig.skin = COSTUME
	_routine.randomize()
	activities = Activities.new(self,$"../Props")
	body.terrain = activities.floor_for_actor
	body.stumbled.connect(activities.stop)


func reset(active: bool) -> void:
	visible = active
	body.set_physics_process(active)
	_rise = null
	body.reset_pose(HOME)
	_swing = -1
	_next_foot = 0
	_blink = 1.8
	modulate.a = 1.0
	free_rehearsal()


func free_rehearsal() -> void:
	take.end()
	_clear_role()
	_start("stretch",2.25)


func cast_in(book: Book, assignments: Dictionary) -> bool:
	if not body in assignments.values() or not take.begin(book,assignments): return false
	_clear_role()
	_start("rest",1.0)
	return true


func _clear_role() -> void:
	activities.reset()
	_offer = -1
	_offered = false
	_bowed = false
	_raised = false
	_fallen = false
	_mail = false
	_heard = ""
	_quiet = 0
	body.reading_memory.clear()
	target_x = body.rig.position.x


func _start(kind: String, duration: float, words := "") -> void:
	action = kind
	remaining = duration
	elapsed = 0
	reply = words
	reveal.start(words,duration)
	queue_redraw()


func _react(event: String, value: String, fallback: String) -> Dictionary:
	var cue := take.observe(body,event,value)
	if not cue.is_empty():
		_start(cue.get("action","listen"),cue.get("duration",3.5),cue.get("say",""))
	elif take.book==null:
		_start(fallback,2.2)
	return cue


func hear(words: String) -> void:
	if not visible or body.fallen or absf(player.rig.position.x-body.rig.position.x)>650: return
	_heard = words
	_quiet = 0.4


# 玩家主动把空掌送到搭档可及的高度，才尝试击掌。
func _offered_hand() -> int:
	var side := signf(player.rig.position.x-body.rig.position.x)
	var shoulder := body.to_local(body.arms[0 if side<0 else 1].global_position)
	for i in 2:
		var palm := player.controls[i]
		if player.carrying[i] or player.pinned[i]: continue
		if (palm.x-player.rig.position.x)*side > -91: continue
		if palm.y > shoulder.y+5 or palm.y < shoulder.y-139: continue
		if palm.distance_to(shoulder)<172: return i
	return -1


func _notice(dt: float) -> void:
	var near := absf(player.rig.position.x-body.rig.position.x)<535
	var down := near and player.fallen
	var raised := near and not down and minf(player.controls[0].y,player.controls[1].y)<player.controls[Body.HEAD].y+12
	var carrying: bool = near and stage.props.get_node("Letter").lifted()
	var offered := _offered_hand() if near and not down and take.book==null else -1
	var bowed := near and not down and absf(player.chest.rotation)>0.52 and player.planted(0) and player.planted(1)
	if down and not _fallen:
		_react("fall","","concern")
	elif carrying and not _mail:
		_react("letter","","look")
	elif offered>=0 and not _offered:
		_offer = offered
		_start("highfive",1.35)
	elif action=="highfive":
		var palm := body.controls[0 if player.rig.position.x<body.rig.position.x else 1]
		if offered!=_offer: _start("look",0.8)
		elif palm.distance_to(player.controls[_offer])<31: _start("clap",1.15)
	elif bowed and not _bowed and take.book==null:
		_start("curtsy",2.2)
	elif raised and not _raised:
		_react("wave","","wave")
	_offered = offered>=0
	_bowed = bowed
	_raised = raised
	_fallen = down
	_mail = carrying
	if _quiet>0:
		_quiet -= dt
		if _quiet<=0:
			_react("heard",_heard,"listen")
			_heard = ""


func _choose() -> void:
	if take.book:
		_start("rest",1.0)
		return
	var options := PRACTICE.duplicate()
	options.erase(action)
	var next: String = options[_routine.randi_range(0,options.size()-1)]
	if action=="stretch" or absf(player.rig.position.x-body.rig.position.x)<180: next = "walk"
	_start(next,_routine.randf_range(1.7,3.2))
	if next=="walk":
		var x := body.rig.position.x
		var left := 655.0
		var right := 1033.0
		if stage.props.room:
			left = 1600
			right = 2330
		var px := player.rig.position.x
		if px<x: left = minf(right, maxf(left,px+238))
		else: right = maxf(left, minf(right,px-238))
		target_x = left if x-left>right-x else right
		remaining = 6.0


func _stride(dt: float) -> void:
	# 走动时每次只移动一只脚；中途被叫住也要先让悬脚落地。
	if _swing<0:
		if action!="walk": return
		# 两脚着地后再转移支撑，长距离走动也遵循同一套失衡规则。
		if body.danger>0.02 and body.planted(0) and body.planted(1): return
		var px := player.rig.position.x
		var x := body.rig.position.x
		if activities.task.is_empty() and absf(px-x)<230 and (px-x)*(target_x-x)>0:
			_start("look",1.5)
			return
		for j in 2:
			var i := (_next_foot+j)%2
			var goal := target_x+55.0*(2*i-1)
			var ankle := body.feet[i]
			if absf(ankle.x-goal)<1: continue
			# 换向或被打断后先收回落后的脚，避免脚距逐步拉大。
			var other_x := body.feet[1-i].x
			var sign_x := 2*i-1
			var step_x := move_toward(ankle.x,goal,STRIDE)
			step_x = other_x+sign_x*clampf(sign_x*(step_x-other_x),62,158)
			if absf(step_x-ankle.x)<0.5: continue
			_from = ankle
			_to = Vector2(step_x,body.ground_at(step_x)-Body.SOLE)
			_swing = i
			_next_foot = 1-i
			_step = 0
			break
		if _swing<0:
			if activities.task.is_empty(): _start("rest",1.4)
			return
	var duration := STEP_TIME if activities.task.is_empty() else 0.21
	_step = minf(1,_step+dt/duration)
	body.feet[_swing] = _from.lerp(_to,smoothstep(0,1,_step))+Vector2.UP*29*sin(PI*_step)
	if _step>=1: _swing = -1


func _pose(dt: float, focus: Body=null, stagger:float=-1.0) -> void:
	var partner:Body=focus if focus!=null else player
	var side := signf(partner.rig.position.x-body.rig.position.x)
	var close_arm := 0 if side<0 else 1
	var weight := 1.0-exp(-dt*6.5)
	var gaze := Vector2.ZERO
	var tilt := 0.0
	var bend := 0.0
	var smile := 0.12
	var raise := 0.0
	var jaw := 0.0
	var crouch := 0.0
	var arms := [Vector2(-54,151),Vector2(35,151)]
	if action in ["look","wave","listen","concern","cheer","sad"]:
		gaze = body.controls[Body.HEAD].direction_to(partner.controls[Body.HEAD])*0.92
		tilt = 0.14*side
	match action:
		"highfive":
			var hand := player.controls[_offer]
			var shoulder := body.to_local(body.arms[close_arm].global_position)
			arms[close_arm] = (hand-shoulder).rotated(-body.chest.rotation).limit_length(171)
			gaze = body.controls[Body.HEAD].direction_to(hand)
			smile = 0.74
		"clap":
			var reach := 88.0+26.0*sin(9*elapsed)
			arms = [Vector2(-reach,-120),Vector2(reach,-120)]
			smile = 0.95
			jaw = 0.32
			raise = 0.7
		"dust":
			gaze = Vector2.DOWN
			tilt = 0.15*sin(5*elapsed)
			var brush := sin(11*elapsed)
			arms = [Vector2(-34,113+36*brush),Vector2(34,113-36*brush)]
			smile = -0.28
		"curtsy":
			var dip := sin(PI*clampf(elapsed/1.85,0,1))
			crouch = 49*dip
			bend = side*0.25*dip
			tilt = side*0.18*dip
			arms = [Vector2(-109,96),Vector2(109,96)]
			gaze = Vector2.DOWN*dip
			smile = 0.65
		"warmup":
			var sway := sin(3.1*elapsed)
			bend = 0.17*sway
			tilt = 0.24*sway
			arms = [Vector2(-117,-102*sway),Vector2(117,102*sway)]
			gaze = Vector2(sway,0)
		"stretch":
			arms = [Vector2(-74,-152),Vector2(53,-159)]
			smile = 0.65
			tilt = 0.19*sin(elapsed*2.8)
		"bow":
			bend = 0.43*side*sin(PI*clampf(elapsed/1.8,0,1))
			arms[close_arm] = Vector2(76*side,52)
			gaze = Vector2.DOWN
		"wave", "cheer":
			arms[close_arm] = Vector2(side*(104+42*sin(elapsed*10)),-105)
			if action=="cheer": arms[1-close_arm]=Vector2(-58*side,-152)
			smile = 0.88
			raise = 0.45
		"concern":
			bend = 0.39*side
			tilt = 0.32*side
			arms[close_arm] = Vector2(96*side,112)
			gaze = Vector2(side,1).normalized()
			raise = 0.88
			smile = -0.55
			jaw = 0.56
		"sad":
			smile = -0.9
			gaze = Vector2.DOWN
			raise = 0.45
		"listen":
			arms[close_arm] = Vector2(65*side,-22)
			tilt = 0.27*side
			raise = 0.7
		"walk":
			gaze = Vector2(signf(target_x-body.rig.position.x),0)
			var swing := 30*sin(elapsed*PI/STEP_TIME)
			arms[0].x += swing
			arms[1].x -= swing*0.45
	if focus==null and activities.phase!="walk" and not activities.task.is_empty():
		crouch = activities.dip
		tilt = activities.tilt
		gaze = activities.gaze
		if activities.task=="sit":
			arms = [Vector2(-46,94),Vector2(46,94)]
			smile = 0.54
		else:
			arms[activities.side] = activities.reach
			if activities.phase=="sip": jaw = 0.22
	elif activities.task=="return": arms[activities.side] = activities.reach
	if stagger>=0 or (focus==null and (stage.show_run.state=="swoon" or stage.show_run.caught)):
		var weakness := stagger if stagger>=0 else (0.8 if stage.show_run.caught else smoothstep(0,4.5,4.5-stage.show_run.left))
		bend = side*0.38*weakness
		crouch = 74*weakness
		tilt = 0.28
		smile = -0.88
		arms[close_arm] = Vector2(144*side,12)
	var face := body.rig.expression
	body.drop = lerpf(body.drop,crouch,weight)
	body.nod = lerpf(body.nod,tilt,weight)
	body.lean = lerpf(body.lean,bend,weight)
	_blink -= dt
	if _blink<0: _blink = _routine.randf_range(2.4,5.3)
	for i in 2:
		if focus==null or (not body.carrying[i] and not body.pinned[i]):
			body.hands[i] = body.hands[i].lerp(arms[i],weight)
		face.gaze[i] = face.gaze[i].lerp(gaze,weight)
		face.corners[i].y = lerpf(face.corners[i].y,-smile,weight)
		face.brows[i].y = lerpf(face.brows[i].y,-raise,weight)
		face.upper[i] = 0.1 + 0.8*sin(PI*_blink/0.17) if _blink<0.17 else 0.1
	if not reply.is_empty() and elapsed<1.6: jaw = 0.25+0.24*sin(elapsed*19)
	face.jaw = lerpf(face.jaw,jaw,weight)
	face.notify_animated()


func _physics_process(delta: float) -> void:
	if stage.room and stage.room.guest and stage.room.admitted:
		body.set_physics_process(false)
		return
	if not visible: return
	var live: bool = stage.can_perform()
	body.set_physics_process(live and _rise==null)
	if not live: return
	body.stage_rate = stage.stage_rate
	var dt := delta*body.stage_rate
	var distance := absf(player.rig.position.x-body.rig.position.x)
	modulate.a = lerpf(0.36,1.0,smoothstep(50,190,distance))
	if body.fallen:
		_swing = -1
		if _rise==null:
			if body.fall<1.0 or not body.on_floor(): return
			_quiet = 0
			_heard = ""
			_rise = Rise.new(body)
			body.set_physics_process(false)
			_start("recover",Rise.DURATION)
		var face := body.rig.expression
		face.gaze.fill(Vector2.DOWN)
		face.jaw = 0.32*(1-smoothstep(0.1,1.3,_rise.time))
		face.corners.fill(Vector2(0,0.35))
		face.notify_animated()
		if _rise.advance(body,dt):
			_rise = null
			body.set_physics_process(true)
			target_x = body.rig.position.x
			_start("dust",1.55)
		return
	elapsed += dt
	reveal.advance(dt)
	remaining -= dt
	if not activities.tick(dt):
		if not stage.show_run.live(): _notice(dt)
		if remaining<=0: _choose()
	_stride(dt)
	_pose(dt)
	if not reply.is_empty(): queue_redraw()


func _draw() -> void:
	if reply.is_empty() or not visible or stage.detail.visible: return
	preload("res://theatre/speech_cards.gd").paint(self,stage.hud.heavy,reveal.partial(),body.controls[Body.HEAD],[])
