extends Node2D
## 门轴阻挡、提示、动画共用同一门实例。按角色维护进度，只由房主授予通行。
const Spec=preload("res://workshop/core/challenge_gates.gd")
const Catalog=preload("res://workshop/assets/catalog.gd")
const Schema=preload("res://workshop/core/schema.gd")
const Drawing=preload("res://theatre/race_stage.gd")
const Door=preload("res://theatre/door.gd")
var play
var received_face:=""
var _face_cache:={}
var gates:={}
var clock:=0.0

func reset(driver) -> void:
	play=driver
	if not is_inside_tree():
		name="WorkshopGates"
		play.stage.add_child(self)
		play.stage.move_child(self,play.stage.props.get_index())
	for old in get_children():
		remove_child(old)
		old.queue_free()
	gates.clear()
	_face_cache.clear()
	received_face=""
	clock=0.0
	position.x=-play.stage.scroll
	for row in play.opening.stage.get("gates",[]):
		var goals:=Spec.refs(row)
		var steps:=[]
		for id in goals:
			var asset:=Schema.find(play.book.assets,id)
			var step:={"asset":asset,"row":row,"number":steps.size()+1,"total":goals.size(),"seconds":0.0,"rule":null}
			if asset.kind!="line":
				step.data=Catalog.expand(asset)
				step.seconds=step.data.seconds
				if asset.kind=="face":
					step.rule=Catalog.face_rule(step.data.face)
					step.rule.threshold=step.data.threshold
					step.flipped=Catalog.face_rule(step.data.face,true)
					step.flipped.threshold=step.data.threshold
			steps.append(step)
		var g:={"row":row,"steps":steps,"progress":{},"release":{},"inside":{},"held":{},"passed":{},"amount":{}}
		for actor in play.opening.stage.actors:
			g.progress[actor.role]=0
			g.inside[actor.role]=actor.x>row.x
			g.amount[actor.role]=0.0
		g.main=_make(g)
		if row.personal and play.remote_role!="":
			g.shadow=_make(g)
			g.shadow.modulate=Drawing.GHOST
			g.shadow.show_behind_parent=true
			g.shadow.hide()
		gates[row.id]=g
	visible=not gates.is_empty()

func _make(g:Dictionary):
	var gate:=Drawing.Barrier.new()
	gate.position.x=g.row.x-Door.KNOCKER.x
	_paint_target(gate,g.steps[0])
	add_child(gate)
	return gate

func _paint_target(gate, g:Dictionary) -> void:
	if gate.get_meta(&"target_id","")==g.asset.id: return
	gate.set_meta(&"target_id",g.asset.id)
	match g.asset.kind:
		"action":
			gate.kind="pose"
			gate.points=Catalog.unpack(g.data.points)
		"face":
			gate.kind="face"
			gate.skin=play.stage.body.rig.skin
			gate.target_face=g.rule.target()
		"line":
			gate.kind="voice"
			gate.words=PackedStringArray(g.asset.data.words)
			gate.typeface=play.stage.hud.heavy
	gate.queue_redraw()

func nearest(role:String,hip:float,other_x:=INF) -> Dictionary:
	var best:={}
	var distance:=absf(hip-other_x)
	for g in gates.values():
		if not g.inside.has(role) or g.amount[role]>=0.7: continue
		var gap:=absf(hip-g.row.x)
		if gap>=distance: continue
		distance=gap
		best=g
	return best

func target() -> Dictionary:
	if gates.is_empty() or not play.stage.body.visible or play.runner.finished: return {}
	var hip:float=play.stage.body.controls[play.stage.body.HIP].x
	return nearby_step(play.role,hip)

func nearby_step(role:String,hip:float) -> Dictionary:
	var g:=nearest(role,hip)
	if g.is_empty() or g.passed.has(role) or absf(hip-g.row.x)>Spec.RADIUS: return {}
	return g.steps[g.progress[role]]

# 房主按角色下发当前有效的表情，客机不自行推演剧情分支。
func face_for(role:String) -> String:
	if not play or not play.runner or play.runner.finished: return ""
	return play.runner.directions(role,true).get("face",{}).get("id","")

# 近处的表情门优先；演出单和镜子都从当前角色的同一份素材取目标。
func face_goal() -> Dictionary:
	if not play or not play.runner or play.runner.finished: return {}
	var g:=target()
	if g.is_empty() or g.asset.kind!="face":
		var id:String=received_face if play.replica else face_for(play.role)
		if id=="": return {}
		if _face_cache.get("id")!=id:
			var asset:Dictionary=play._checks.get(id,{})
			if asset.get("kind")!="face": return {}
			var d:=Catalog.expand(asset)
			_face_cache={"id":id,"asset":asset,"data":d}
			if not d.has("mood"):
				_face_cache.rule=Catalog.face_rule(d.face)
				_face_cache.flipped=Catalog.face_rule(d.face,true)
				_face_cache.rule.threshold=d.threshold
				_face_cache.flipped.threshold=d.threshold
		g=_face_cache
	return g

func face_label(g:Dictionary) -> String:
	return "" if g.is_empty() else g.data.get("mood",g.asset.name)

func guide(g:Dictionary=face_goal()) -> Dictionary:
	if g.is_empty() or g.data.has("mood"): return {}
	var value:Dictionary=play.Scorer.evaluate(g.asset,play.stage.body)
	var data:Dictionary=g.data
	var rule=g.flipped if value.flip else g.rule
	var errors:Dictionary=rule.evaluate(play.stage.body.rig.expression).errors
	for part in errors.keys():
		var index:int=Catalog.FACE_PAIRS[part] if value.flip else int(part)
		if index not in data.parts: errors.erase(part)
	value.errors=errors
	value.rule=rule
	return value

# 共享门也按演员分别累计，避免两人各做半套就通关。只有最终开门是共享的。
func advance_step(id:String,role:String,index:int) -> void:
	var g:Dictionary=gates.get(id,{})
	if g.is_empty() or not g.progress.has(role) or g.passed.has(role): return
	if index!=g.progress[role]+1 or index>=g.steps.size(): return
	g.held.erase(role)
	g.progress[role]=index
	var step:Dictionary=g.steps[index]
	if not play.replica and step.asset.kind!="line" and step.asset.id==g.steps[index-1].asset.id:
		g.release[role]=true
	if not play.replica and play.entry.session: play.entry.session._send("challenge_step",[id,role,index])

func grant(id:String,role:String) -> void:
	var g:Dictionary=gates.get(id,{})
	if g.is_empty() or not g.inside.has(role) or g.passed.has(role): return
	if g.row.personal: g.passed[role]=true
	else:
		for actor in g.inside: g.passed[actor]=true
	if role==play.role or not g.row.personal: play.stage.sound.cue("hoist")
	if not play.replica and play.entry.session: play.entry.session._send("challenge_pass",[id,role])

func evaluate(facts:Array,dt:float) -> void:
	if gates.is_empty() or play.replica: return
	for key in play.ensemble.actors:
		var body=play.ensemble.actors[key]
		var hip:float=body.controls[body.HIP].x
		var closest:=nearest(key,hip)
		for g in gates.values():
			if g.passed.has(key): continue
			if (key==play.remote_role and not play.peer_fresh) or closest.is_empty() or g.row.id!=closest.row.id or absf(hip-g.row.x)>Spec.RADIUS:
				g.held.erase(key)
				continue
			var step:Dictionary=g.steps[g.progress[key]]
			var match_kind:String="voice" if step.asset.kind=="line" else step.asset.kind
			var matched:=false
			for fact in facts:
				if fact.kind!=match_kind or fact.get("role")!=key or fact.get("ref")!=step.asset.id: continue
				if match_kind=="voice" and (not fact.get("spoken",false) or fact.get("act_epoch")!=play.runner.act_epoch): continue
				matched=true
				break
			if not matched:
				g.release.erase(key)
				g.held.erase(key)
				continue
			if g.release.has(key): continue
			g.held[key]=g.held.get(key,0.0)+dt
			if g.held[key]>=step.seconds:
				g.held.erase(key)
				if step.number==step.total: grant(g.row.id,key)
				else: advance_step(g.row.id,key,step.number)

func tick(dt:float) -> void:
	if gates.is_empty(): return
	clock+=dt
	position.x=-play.stage.scroll
	for g in gates.values():
		for key in g.passed: g.amount[key]=move_toward(g.amount[key],1.0,dt/0.62)
		var perspective:String=play.race_view.perspective()
		_paint_target(g.main,g.steps[g.progress.get(perspective,0)])
		g.main.amount=g.amount.get(perspective,0.0)
		g.main.clock=clock
		if g.main.kind=="face": g.main.skin=play.stage.body.rig.skin
		g.main.queue_redraw()
		if g.has("shadow"):
			_paint_target(g.shadow,g.steps[g.progress.get(play.remote_role,0)])
			g.shadow.amount=g.amount.get(play.remote_role,0.0)
			g.shadow.visible=not play.race_view.watching and g.shadow.amount>g.main.amount+0.001
			g.shadow.clock=clock
			if g.shadow.visible: g.shadow.queue_redraw()
