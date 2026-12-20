extends RefCounted
## Per-show cast. Reuse the rehearsal partner's foot placement and recovery,
## but let cue ownership, rather than a free rehearsal routine, drive intent.
const Partner = preload("res://theatre/partner.gd")
const ActorScene = preload("res://theatre/performer.tscn")
const Body = preload("res://theatre/body.gd")
const Rise = preload("res://theatre/rise_motion.gd")
const Prop = preload("res://props/prop.gd")
const Scorer = preload("res://workshop/assets/scorer.gd")
const Replay=preload("res://workshop/runtime/playback.gd")
const Tape=preload("res://workshop/core/recording.gd")
var performances:={}
var deviations:={}
var actors := {}
var posed := {}
var drivers := {}
var jobs := {}
var recovering := {}
var holders := {}
var requests := {}
var room
var player := ""
var puppets := {}
var manual := ""

# Only the selected performer hands control to the rehearsal pointer. Shared
# props, scores, role assignments and the cue stack keep their identities.
func direct(key:String) -> void:
	manual=key
	if key=="":
		# The lead has no NPC driver, but can still be leased to a recording.
		if performances.has(player): stop_clip(player,"interrupted")
		return
	if performances.has(key): stop_clip(key,"interrupted")
	if jobs.has(key): _finish(key,"interrupted")
	if recovering.has(key):
		recovering.erase(key)
		actors[key].set_physics_process(true)
	posed.erase(key)
	if drivers.has(key):
		drivers[key]._swing=-1
		drivers[key].modulate.a=1.0

var unavailable_peer := ""
var time := 0.0
var notices := []
var last_status := {}
var speaking_until := {}
var partners := {}

func clear() -> void:
	manual=""
	for key in performances.keys(): stop_clip(key,"")
	deviations.clear()
	if room:
		room.guest_actors.clear()
		room.offered_items.clear()
	for npc in drivers.values():
		npc.get_parent().remove_child(npc)
		npc.queue_free()
	drivers.clear()
	actors.clear()
	posed.clear()
	holders.clear()
	jobs.clear()
	requests.clear()
	recovering.clear()
	notices.clear()
	last_status.clear()
	speaking_until.clear()
	partners.clear()
	time=0

func populate(stage, local: String, entries: Array) -> void:
	room=stage.props
	player=local
	for entry in entries:
		var key: String=entry.role
		if key==player:
			actors[key]=stage.body
			continue
		var npc:=Partner.new()
		var body: Body=ActorScene.instantiate()
		body.name="PartnerBody"
		npc.add_child(body)
		stage.add_child(npc)
		stage.move_child(npc,stage.partner.get_index())
		npc.position.x=stage.body.position.x
		npc.set_physics_process(false)
		npc.activities.task="workshop"
		if stage.get("workshop_run") and stage.workshop_run.long_stage:
			body.extension_left=stage.body.extension_left
			body.extension_right=stage.body.extension_right
		body.base_terrain=room.base_height
		body.reset_pose(entry.x)
		actors[key]=body
		drivers[key]=npc
		Scorer.watch(body)
		body.stumbled.connect(_stumbled.bind(key))

func _stumbled(key: String) -> void:
	posed.erase(key)
	notices.append({"kind":"fall","role":key})
	if jobs.has(key) and jobs[key].effect.value!="follow": _finish(key,"interrupted")
	for item in holders.keys():
		if holders[item]==key: release(item)

func release(item: Prop) -> void:
	if not holders.has(item): return
	var who: String=holders[item]
	room.offered_items.erase(item)
	room.guest_actors.erase(item)
	room.guest_release(item,actors[who])
	holders.erase(item)

func hold(item: Prop, key: String, hand: int, opening := false) -> bool:
	if not drivers.has(key) or hand not in [0,1] or item.required_hands!=1 or item.fixed: return false
	var actor: Body=actors[key]
	if actor.fallen or actor.carrying[hand] or actor.pinned[hand]: return false
	if opening: item.position=actor.controls[hand]
	if not item.touches(actor.controls[hand],12): return false
	if holders.has(item): release(item)
	elif not item.grips.is_empty(): room.drop(item)
	bind_guest(item,key,hand)
	return true

func bind_guest(item: Prop, key: String, hand: int) -> void:
	var actor: Body = actors[key]
	item.bind_guest(actor,hand)
	holders[item] = key
	room.guest_actors[item] = actor

func owner(item: Prop) -> String:
	if item.lifted() and not item.grips.is_empty(): return player
	return holders.get(item,"")

func _report(effect: Dictionary, status: String) -> void:
	last_status[effect.role]=status
	notices.append({"kind":"result","request_id":effect.request_id,"act_epoch":effect.act_epoch,
		"status":status,"role":effect.role,"ref":effect.get("ref","")})

func command(effect: Dictionary, items: Dictionary) -> void:
	var key: String=effect.get("role","")
	if effect.kind=="cancel":
		if performances.has(key) and performances[key].request.request_id==effect.request_id: stop_clip(key,"")
		if jobs.has(key) and jobs[key].effect.request_id==effect.request_id: _finish(key,"")
		return
	var target: String=effect.get("target_role","")
	var verb: String=effect.get("value","")
	var item: Prop=null if verb not in ["give","receive"] else items.get(effect.get("ref",""))
	if not drivers.has(key) or not actors.has(target) or key==target or not preload("res://workshop/core/gestures.gd").supported(verb):
		_report(effect,"unavailable")
		return
	if manual==key or jobs.has(key) or performances.has(key) or (item and requests.has(item)):
		_report(effect,"busy")
		return
	if actors[key].fallen and verb!="follow":
		_report(effect,"interrupted")
		return
	var source:=target if verb=="receive" else key
	if verb in ["give","receive"] and (not item or owner(item)!=source or item.required_hands!=1 or item.fixed):
		_report(effect,"unavailable")
		return
	posed.erase(key)
	if item: requests[item]=key
	if verb=="follow": partners[key]=target
	jobs[key]={"effect":effect,"target":target,"item":item,"state":"walk","age":0.0}

func _finish(key: String, status: String) -> void:
	var job: Dictionary=jobs[key]
	if job.item:
		room.offered_items.erase(job.item)
		requests.erase(job.item)
	if status!="": _report(job.effect,status)
	jobs.erase(key)

func _hand(body: Body, point: Vector2) -> int:
	var chosen: int=-1
	for hand in 2:
		if body.carrying[hand] or body.pinned[hand]: continue
		if chosen<0 or body.controls[hand].distance_squared_to(point)<body.controls[chosen].distance_squared_to(point): chosen=hand
	return chosen

func _aim(body: Body, side: int, point: Vector2, dt: float) -> void:
	var shoulder:=body.to_local(body.arms[side].global_position)
	var desired:=(point-shoulder).rotated(-body.chest.rotation).limit_length(176)
	body.hands[side]=body.hands[side].lerp(desired,1.0-exp(-dt*10.0))

# 交接两边共用同一件实体。接收方必须真正够到物品；抬得太高时留在身边等。
func _receive(key:String, job:Dictionary, npc:Partner, donor:Body, dt:float) -> void:
	var item:Prop=job.item
	var body:Body=npc.body
	if owner(item)!=job.target:
		_finish(key,"interrupted")
		return
	var x:=body.rig.position.x
	var side:=1.0 if x>=donor.rig.position.x else -1.0
	var reach:=item.position.x+side*124.0
	var separation:=side*(reach-donor.rig.position.x)
	npc.target_x=clampf(donor.rig.position.x+side*clampf(separation,110,285),body.limit_left+55,body.limit_right-55)
	if absf(npc.target_x-x)>23 or npc._swing>=0:
		npc.action="walk"
		job.state="walk"
		return
	var hand:=_hand(body,item.position)
	if donor.fallen or hand<0 or item.occupied or (job.target==player and room.stage.detail.visible):
		job.state="waiting"
		return
	job.state="reach"
	job.hand=hand
	_aim(body,hand,item.position,dt)
	if hold(item,key,hand):
		notices.append({"kind":"take_prop","role":key,"ref":job.effect.ref})
		_finish(key,"success")

func _pursue(key: String, dt: float) -> void:
	var job: Dictionary=jobs[key]
	var npc: Partner=drivers[key]
	var body: Body=npc.body
	var target: Body=actors[job.target]
	var item: Prop=job.item
	var verb:String=job.effect.value
	job.age+=dt
	if preload("res://workshop/core/gestures.gd").LABELS.has(verb):
		job.state="acting"
		if verb=="collapse":
			_finish(key,"success")
			body._collapse(1 if body.rig.position.x>=target.rig.position.x else -1)
			return
		npc.action=verb
		npc.elapsed=job.age
		npc._pose(dt,target,smoothstep(0,4.5,job.age) if verb=="stagger" else -1.0)
		if job.age>=(4.5 if verb=="stagger" else 1.85): _finish(key,"success")
		return
	if job.target==unavailable_peer or (is_finite(body.wall.x) and body.wall.from_right!=target.wall.from_right):
		if item: room.offered_items.erase(item)
		job.state="waiting"
		npc.target_x=body.rig.position.x
		return
	if job.effect.value=="receive":
		_receive(key,job,npc,target,dt)
		return
	var x:=body.rig.position.x
	var other:=target.rig.position.x
	var dir:=1.0 if x<=other else -1.0
	var hand:=_hand(target,body.rig.position)
	var destination:=other-dir*245.0
	if item:
		if owner(item)==job.target:
			_finish(key,"success")
			return
		if owner(item)!=key:
			_finish(key,"interrupted")
			return
		room.offered_items.erase(item)
		if hand>=0:
			var relative:=clampf(dir*(other-target.controls[hand].x),-38,145)
			destination=other-dir*clampf(relative+128.0,175,268)
	# 大舞台每幕屏数不同，使用演员当前的边界。跟随保持到事件退出，不抢其他任务。
	npc.target_x=clampf(destination,body.limit_left+55,body.limit_right-55)
	if verb=="follow":
		var moving := absf(npc.target_x-x)>(30 if job.state=="walk" else 78) or npc._swing>=0
		job.state="walk" if moving else "watch"
		npc.action="walk" if moving else ("concern" if target.fallen else "look")
		npc.elapsed=job.age
		npc._pose(dt,target)
		return
	if absf(npc.target_x-x)>24 or npc._swing>=0:
		npc.action="walk"
		job.state="walk"
		return
	if not item:
		_finish(key,"success")
		return
	if target.fallen or hand<0 or room.stage.detail.visible:
		job.state="waiting"
		return
	job.state="offer"
	var goal:=target.controls[hand]
	_aim(body,item.guest_hand,goal-item.anchor.origin,dt)
	if job.target==player or puppets.has(job.target):
		room.offered_items[item]=true
	elif not jobs.has(job.target):
		_aim(target,hand,item.position,dt)
		if hold(item,job.target,hand):
			notices.append({"kind":"take_prop","role":job.target,"ref":job.effect.ref})
			_finish(key,"success")

func support_contacts(facts:Array,key:String) -> void:
	var body:Body=actors[key]
	var hand:=body.held
	if body.fallen: return
	var active:bool=hand in [0,1] and not body.carrying[hand] and not body.pinned[hand]
	if key==player and (room.bindings.has(hand) or room.stage.detail.visible): active=false
	for other in actors:
		if key==other or other==unavailable_peer: continue
		var partner:Body=actors[other]
		if is_finite(body.wall.x) and body.wall.from_right!=partner.wall.from_right: continue
		if absf(body.rig.position.x-partner.rig.position.x)<410:
			facts.append({"kind":"close_to","role":key,"target_role":other})
		if not active: continue
		var side:=0 if body.rig.position.x<partner.rig.position.x else 1
		var shoulder:=partner.to_local(partner.arms[side].global_position)
		if body.controls[hand].distance_to(shoulder)<73:
			facts.append({"kind":"support","role":key,"target_role":other})

func play_clip(effect: Dictionary, data: Dictionary) -> void:
	var key: String=effect.get("role","")
	if not actors.has(key) or Tape.validate(data)!="":
		_report(effect,"unavailable")
		return
	if manual==key or jobs.has(key) or performances.has(key) or recovering.has(key) or actors[key].held>=0:
		_report(effect,"busy")
		return
	if key==player and manual=="": room.stage.pointer.cancel()
	var replay:=Replay.new()
	replay.begin(actors[key],data,effect)
	performances[key]=replay
	deviations.erase(key)
	posed.erase(key)

func stop_clip(key: String, result: String) -> void:
	var replay: Replay=performances[key]
	replay.stop()
	performances.erase(key)
	if result!="": _report(replay.request,result)

func tick(dt: float) -> void:
	time+=dt
	for key in performances.keys():
		var replay: Replay=performances[key]
		var result:=replay.advance(dt)
		if replay.first_offset>=0: deviations[key]={"time":replay.first_offset,"part":replay.part}
		if result!="": stop_clip(key,result)
	for key in drivers:
		var npc: Partner=drivers[key]
		var body: Body=npc.body
		npc.position.x=room.body.position.x
		if puppets.has(key) or performances.has(key) or manual==key: continue
		body.stage_rate=room.stage.stage_rate
		if body.fallen or recovering.has(key):
			npc._swing=-1
			if not recovering.has(key):
				if body.fall<1.0 or not body.on_floor(): continue
				recovering[key]=Rise.new(body)
				body.set_physics_process(false)
			if recovering[key].advance(body,dt):
				recovering.erase(key)
				body.set_physics_process(true)
			continue
		npc.action="rest"
		if posed.has(key): continue
		for i in 2:
			if body.pinned[i]: continue
			if jobs.has(key) and jobs[key].state=="reach" and jobs[key].hand==i: continue
			if jobs.has(key) and jobs[key].state=="offer" and jobs[key].item and jobs[key].item.guest_hand==i: continue
			var target:=Vector2(2*i-1,0)*65+Vector2(0,96 if body.carrying[i] else 150)
			target.x+=sin(time*2.0+float(i))*4
			body.hands[i]=body.hands[i].lerp(target,1.0-exp(-dt*3.2))
		if jobs.has(key):
			_pursue(key,dt)
		elif partners.has(key):
			# 停步后仍留意搭档和跌倒状态；手动接管、录制和指定动作优先。
			var target: Body = actors[partners[key]]
			npc.action="concern" if target.fallen else "look"
			npc._pose(dt,target)
		if speaking_until.has(key):
			var face := body.rig.expression
			if time>=speaking_until[key]:
				speaking_until.erase(key)
				face.jaw = 0
			else:
				face.jaw = 0.35+0.27*sin(time*19)
			face.notify_animated()
		npc._stride(dt)
		npc.modulate.a=lerpf(0.38,1.0,smoothstep(45,175,absf(room.body.rig.position.x-body.rig.position.x)))
