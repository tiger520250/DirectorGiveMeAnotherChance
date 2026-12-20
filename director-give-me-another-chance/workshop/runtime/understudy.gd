extends RefCounted
## 从运行中的条件读取目标，只驱动演员；是否达标仍由 Scorer 和 Runner 处理。
const Catalog=preload("res://workshop/assets/catalog.gd")
const Bridge=preload("res://workshop/runtime/pose_bridge.gd")
const Casting=preload("res://workshop/core/casting.gd")
const Body=preload("res://theatre/body.gd")
var props:=preload("res://workshop/runtime/understudy_items.gd").new()
var carry:=preload("res://workshop/runtime/understudy_carry.gd").new()
var reader:=preload("res://workshop/runtime/understudy_reader.gd").new()
var voice:=preload("res://workshop/runtime/understudy_voice.gd").new()
const LetterProp=preload("res://props/letter.gd")
const Pocket=preload("res://workshop/runtime/understudy_bag.gd")
var pockets:={}
const DoorTask=preload("res://workshop/runtime/understudy_door.gd")
var doors:={}

var interactions := {}

func _stop_interaction(play, key: String, cancelled := true) -> void:
	if not interactions.has(key): return
	var state: Dictionary = interactions[key]
	interactions.erase(key)
	state.view.cancel()
	state.view.queue_free()
	if cancelled:
		play.moments.append({"kind":"detail","role":key,"ref":state.id,"status":"cancelled","act_epoch":state.epoch})

func _interact(play, key: String, directions: Dictionary, dt: float) -> bool:
	var id: String = directions.get("detail",{}).get("id","")
	var item = props.copies.get(key,{}).get(id,null if play.personal.has(id) else play.items.get(id))
	var choice: String = directions.get("detail",{}).get("game","")
	if interactions.has(key) and (interactions[key].id!=id or interactions[key].game!=choice or not item or (not item.fixed and play.ensemble.owner(item)!=key)):
		_stop_interaction(play,key)
	if not item or item is LetterProp or not item.closeup_scene: return false
	if not item.fixed and play.ensemble.owner(item)!=key:
		props.advance(play,key,{"hold_prop":{"id":id}},dt)
		return true
	if not interactions.has(key):
		var scene: PackedScene = item.definition.scene_for(choice)
		if not scene: return false
		var view = scene.instantiate()
		if not view.has_method("perform_step"):
			view.free()
			return false
		view.hide()
		play.add_child(view)
		view.bind(item,play.stage)
		interactions[key] = {"id":id,"game":choice,"view":view,"epoch":play.runner.act_epoch}
		play.moments.append({"kind":"detail","role":key,"ref":id,"status":"opened","act_epoch":play.runner.act_epoch})
		return true
	var current = interactions[key].view
	current.perform_step(dt)
	if current.complete():
		play.moments.append({"kind":"detail","role":key,"ref":id,"status":"completed","act_epoch":play.runner.act_epoch})
		_stop_interaction(play,key,false)
	return true

func _stop_door(key:String,cancelled:=true) -> void:
	if doors.has(key):
		doors[key].stop(cancelled)
		doors.erase(key)
		reader.waiting.erase(key)

func _door(play,key:String,directions:Dictionary,dt:float) -> bool:
	var id:String=directions.get("door",{}).get("id","")
	if id=="" or play.entry.spec.get("id")!=id or play.entry.has_pass(key):
		_stop_door(key)
		return false
	if not doors.has(key):
		stop_pocket(key)
		reader.leave(key)
		doors[key]=DoorTask.new()
		doors[key].start(play,key)
	if not doors[key].advance(dt): _stop_door(key)
	else: reader.waiting[key]=doors[key].waiting
	return true
var steps:={}

func stop_pocket(key:String,cancelled:=true) -> void:
	if pockets.has(key):
		pockets[key].stop(cancelled)
		pockets.erase(key)
		reader.waiting.erase(key)

func reset_interactions() -> void:
	for key in interactions.keys(): _stop_interaction(null,key,false)
	for actor in doors.keys(): _stop_door(actor,false)
	for actor in pockets.keys(): stop_pocket(actor,false)

func _pocket(play,key:String,directions:Dictionary,dt:float) -> bool:
	var target:=""
	for kind in ["bag","detail","read","take_prop","hold_prop","lift_prop"]:
		var id:String=directions.get(kind,{}).get("id","")
		if id=="" or not play.items.has(id): continue
		if play.satchel.packed.get(id)==key or (kind in ["read","detail"] and play.ensemble.owner(play.items[id])==key and play.items[id] is LetterProp):
			target=id
			break
	if pockets.has(key) and pockets[key].id!=target: stop_pocket(key)
	if target=="": return false
	if not pockets.has(key):
		reader.leave(key)
		pockets[key]=Pocket.new()
		pockets[key].start(play,key,target)
	if not pockets[key].advance(dt):
		stop_pocket(key)
		return true
	reader.waiting[key]=pockets[key].waiting
	return true
var walks:={}
var slots:=[]
var tracks:={}
var assets:={}

func reset(play) -> void:
	reset_interactions()
	carry.reset()
	reader.reset()
	voice.reset(play.opening.stage)
	slots=Casting.vacant(play.book,play.role,play.remote_role,play.preview)
	tracks.clear()
	steps.clear()
	walks.clear()
	assets.clear()
	for asset in play.book.assets:
		if asset.kind=="action": assets[asset.id]=Bridge.playback_pose(Catalog.expand(asset))
		elif asset.kind=="face": assets[asset.id]=Catalog.expand(asset)

func yield_control(play,key:String) -> void:
	if key not in slots: return
	_stop_interaction(play,key)
	_stop_door(key)
	stop_pocket(key)
	props.leave(play,key)
	carry.leave(play,key,true)
	reader.leave(key)
	voice.stop(key,play.ensemble.actors[key])
	steps.erase(key)
	walks.erase(key)
	tracks.erase(key)

func tick(play,dt:float) -> void:
	var cast=play.ensemble
	for key in slots:
		if not cast.drivers.has(key) or cast.puppets.has(key) or cast.manual==key:
			_stop_interaction(play,key)
			_stop_door(key)
			stop_pocket(key)
			continue
		var body=cast.actors[key]
		if cast.jobs.has(key) or cast.performances.has(key) or cast.recovering.has(key) or body.fallen or body.held>=0:
			_stop_interaction(play,key)
			_stop_door(key)
			stop_pocket(key)
			props.leave(play,key)
			carry.leave(play,key)
			reader.leave(key)
			voice.stop(key,body,not cast.performances.has(key))
			steps.erase(key)
			walks.erase(key)
			tracks.erase(key)
			continue
		var directions:Dictionary=play.runner.directions(key)
		var handling:=_door(play,key,directions,dt) or _pocket(play,key,directions,dt)
		if handling: _stop_interaction(play,key)
		else: handling = _interact(play,key,directions,dt)
		if handling:
			# 手正在操作特写，不能同时摆姿或走位；表情与说话仍然独立。
			steps.erase(key)
			walks.erase(key)
			if not directions.has("detail") or interactions.has(key):
				cast.posed.erase(key)
				props.leave(play,key)
			carry.leave(play,key)
			directions=directions.duplicate()
			directions.erase("action")
		else:
			if _approach_area(play,key,body,directions.get("area",{}),dt): continue
			reader.advance(play,key,directions.get("read",{}),dt/play.stage.stage_rate if play.stage.stage_rate>0 else 0.0)
		if directions.has("action"):
			props.leave(play,key)
			carry.leave(play,key)
		if directions.has("action") and _level_step(cast,key,body,directions.action,dt): continue
		if not tracks.has(key): tracks[key]={}
		var active:Dictionary=tracks[key]
		for kind in ["action","face"]:
			if not directions.has(kind):
				if active.erase(kind) and kind=="action": cast.posed.erase(key)
				continue
			var cue:Dictionary=directions[kind]
			if not assets.has(cue.id): continue
			if active.get(kind,{}).get("cue")!=cue:
				active[kind]={"cue":cue,"start":Catalog.capture(kind,body),"x":body.controls[10].x,"elapsed":0.0}
			var trace:Dictionary=active[kind]
			var duration:=0.58 if kind=="action" else 0.36
			var target:Dictionary=assets[cue.id]
			var raising:bool=kind=="action" and _hands_only(target)
			if trace.elapsed>=duration and not raising: continue
			trace.elapsed+=dt
			var t:=smoothstep(0.0,duration,trace.elapsed)
			if kind=="face":
				var face:Dictionary=trace.start.face.duplicate(true)
				for field in ["brows","pupils","mouth","lids"]:
					face[field]=_mix(face[field],target.face[field],t)
				face.jaw=lerpf(face.jaw,target.face.get("jaw",0.0),t)
				play._restore_face(face,body)
			else:
				cast.posed[key]=true
				# 仅约束手掌相对位置的动作：沿用当前支撑，不照搬整张参考板。
				if raising:
					for relation in target.relations:
						var hand:int=int(relation.a)
						if target.mirror and body.controls[10].x<play.stage.body.controls[10].x: hand=1-hand
						var goal:Vector2=body.controls[int(relation.b)]
						var shoulder:Vector2=body._local(body.arms[hand])
						goal.x=shoulder.x+(2*hand-1)*15
						goal.y-=float(relation.get("gap",0.0))+28.0
						var start:Vector2=Vector2(trace.start.points[hand][0]+trace.x,trace.start.points[hand][1])
						body.pinned[hand]=false
						body.hands[hand]=(start.lerp(goal,t)-shoulder).rotated(-body.chest.rotation).limit_length(178)
					continue
				var pose:Dictionary=trace.start.duplicate(true)
				pose.points=_mix(trace.start.points,target.points,t)
				if target.has("training") and target.required.size()==1 and int(target.required[0]) in [Body.FOOT,Body.FOOT+1]:
					var planted:=int(target.required[0])
					var raised:=Body.FOOT+1-(planted-Body.FOOT)
					var start_pts:=Catalog.unpack(trace.start.points)
					var end_pts:=Catalog.unpack(target.points)
					var pts:=Catalog.unpack(pose.points)
					pts[planted]=start_pts[planted].lerp(end_pts[planted],smoothstep(0.0,0.48,t))
					pts[raised]=start_pts[raised].lerp(end_pts[raised],smoothstep(0.48,1.0,t))
					pose.points=Catalog.pack(pts)
				var ends:Array=target.get("ends",[0,0,0,0])
				for i in 4: pose.ends[i]=lerp_angle(pose.ends[i],ends[i],t)
				if t>0.7: pose.kneeling=target.get("kneeling",-1)
				Bridge.apply(body,pose,trace.x)
				if t>=0.48: Bridge.center_support(body,target)
		if doors.has(key): cast.posed[key]=true
		if not handling and not directions.has("action"):
			carry.advance(play,key,directions,dt)
			props.advance(play,key,directions,dt)
		voice.advance(play,key,body,directions.get("voice",{}),dt)

# 用既有迈步控制器走到区域内，是否达标仍由各关节实际位置决定。
func _approach_area(play,key:String,body:Body,cue:Dictionary,dt:float) -> bool:
	var cast=play.ensemble
	var npc=cast.drivers[key]
	if walks.has(key) and walks[key]!=cue:
		walks.erase(key)
		cast.posed.erase(key)
	if cue.is_empty(): return false
	var area=preload("res://workshop/core/schema.gd").find(play.act.opening.get("areas",[]),cue.id)
	if area.is_empty() or body.pinned[0] or body.pinned[1]: return false
	if play.entry.blocked(key):
		var edge:float=play.entry.spec.x+play.stage.get_node("Door").CENTER_OFFSET
		if (area.x>edge)!=play.entry.inside.get(key,false): return true
	if not walks.has(key):
		if preload("res://workshop/core/areas.gd").contains(area,body): return false
		var target:float=area.x
		if area.part in ["foot","hand"]:
			var first:=Body.FOOT if area.part=="foot" else 0
			var nearest:int=first if absf(area.x-body.controls[first].x)<absf(area.x-body.controls[first+1].x) else first+1
			target-=body.controls[nearest].x-body.controls[Body.HIP].x
		npc.target_x=clampf(target,body.limit_left+55,body.limit_right-55)
		if absf(npc.target_x-body.controls[Body.HIP].x)<5: return false
		walks[key]=cue
		tracks.erase(key)
	if npc._swing<0 and absf(body.feet[0].x-npc.target_x+55)<1 and absf(body.feet[1].x-npc.target_x-55)<1:
		walks.erase(key)
		cast.posed.erase(key)
		return false
	cast.posed[key]=true
	npc.action="walk"
	npc._stride(dt)
	return true

func _level_step(cast,key:String,body:Body,cue:Dictionary,dt:float) -> bool:
	var npc=cast.drivers[key]
	if not steps.has(key) or steps[key].cue!=cue:
		steps[key]={"cue":cue,"walk":false}
		if body.carrying[0] or body.carrying[1] or body.pinned[0] or body.pinned[1]: return false
		if body.surface_y(body.feet[0].x)==body.surface_y(body.feet[1].x): return false
		var center:=body.rig.position.x
		for i in range(1,35):
			for sign_x in [1,-1]:
				var x:=center+float(sign_x)*i*8.0
				if x<Body.LIMIT_L+55 or x>Body.LIMIT_R-55: continue
				if body.surface_y(x-70)!=body.surface_y(x+70) or body.surface_y(x)!=688.0: continue
				steps[key].walk=true
				npc.target_x=x
				break
			if steps[key].walk: break
	if not steps[key].walk: return false
	if npc._swing<0 and absf(body.feet[0].x-npc.target_x+55)<1 and absf(body.feet[1].x-npc.target_x-55)<1:
		steps[key].walk=false
		return false
	cast.posed[key]=true
	npc.action="walk"
	npc._stride(dt)
	return true

func _hands_only(target:Dictionary) -> bool:
	if target.relations.is_empty() or not target.required.is_empty(): return false
	for weight in target.weights:
		if weight>0: return false
	for r in target.relations:
		if int(r.a) not in [0,1] or int(r.b)>10 or r.op!="above": return false
	return true

func _mix(a:Array,b:Array,t:float) -> Array:
	var points:=Catalog.unpack(a)
	var finish:=Catalog.unpack(b)
	for i in points.size(): points[i]=points[i].lerp(finish[i],t)
	return Catalog.pack(points)
