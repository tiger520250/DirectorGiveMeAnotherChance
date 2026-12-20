extends RefCounted
## Local preview controller. Grip ownership stays in Cast / SharedLift; the
## camera seat never acquires a second copy of a borrowed performer's items.
const Nearby=preload("res://theatre/stage_actions.gd")
const Prop=preload("res://props/prop.gd")
var play:Node

func _init(driver:Node) -> void:
	play=driver

func items() -> Dictionary:
	var result:Dictionary=play.items.duplicate()
	for id in play.personal: result.erase(id)
	result.merge(play.understudy.props.copies.get(play.input_role(),{}),true)
	return result

func item_id(item) -> String:
	return item.placement_id

func held() -> Dictionary:
	var hands:={}
	var key:String=play.input_role()
	for item in items().values():
		if play.ensemble.owner(item)==key and item.guest_hand>=0: hands[item.guest_hand]=item
		for slot in play.lift.groups.get(item,[]):
			if slot.role==key: hands[int(slot.hand)]=item
	return hands

func nearby(hand:int):
	var actor=play.stage.pointer.body
	if hand not in [0,1] or actor.fallen or actor.carrying[hand]: return null
	var point:Vector2=actor.controls[hand]
	var best:=INF
	var candidate=null
	for item in items().values():
		if item.fixed or item.occupied or item.net_taken or item.lifted() or item.guest_hand>=0: continue
		if play.satchel.packed.has(item_id(item)): continue
		if item.required_hands>1 and not play.lift.groups.has(item): continue
		if item.required_hands==1 and (actor.pinned[hand] or play.stage.props._bearing(item,-1)): continue
		if not item.touches(point,9) and not play.stage.props.palm_on_top(item,actor,hand): continue
		var d:float=item.distance(point)
		if d<best:
			best=d
			candidate=item
	return candidate

# 把剧本中的「特写」当作机关的出场信号。可选分支也要能点，不只取替演的首选。
func _collect(spec: Dictionary, actor: String, ids: Dictionary) -> void:
	if spec.kind=="detail" and spec.get("role","") in ["",actor]:
		if not ids.has(spec.ref): ids[spec.ref]=spec.get("game","")
	for child in spec.get("children",[]): _collect(child,actor,ids)

var _has_cues := false
var _active: Array = []
var _actor := ""

func reset_cues() -> void:
	_actor = ""
	_active.clear()
	_has_cues = false
	for item in play.items.values():
		if not item.definition.cue_only and item.definition.alternatives.is_empty(): continue
		_has_cues = true
		if item.fixed: item.hide()

func detail_targets(actor: String, events: Array) -> Dictionary:
	var ids := {}
	for key in events:
		for route in play._events.get(key,{}).get("routes",[]):
			_collect(route.when,actor,ids)
	for scope in [play.act,play.book]:
		for rule in scope.get("rules",[]): _collect(rule.when,actor,ids)
	return ids

func cue_details() -> void:
	if not _has_cues: return
	var actor: String = play.input_role()
	var events: Array = play.runner.active_events()
	if _actor==actor and _active==events: return
	_actor = actor
	_active = events
	var ids := detail_targets(actor,events)
	# 限时或并行分支也可能在操作中切换。旧镜头不能替新玩法提交完成。
	var detail = play.stage.detail
	if detail.visible and detail.item and not detail.item.definition.alternatives.is_empty():
		var key: String = detail.item.placement_id
		if detail.item.game!=ids.get(key,""): detail.close()
	for item in play.items.values():
		if not item.definition.cue_only and item.definition.alternatives.is_empty(): continue
		item.cue_game(ids.has(item.placement_id),ids.get(item.placement_id,""))
	for item in play.understudy.props.copies.get(actor,{}).values():
		item.cue_game(ids.has(item.placement_id),ids.get(item.placement_id,""))

func buttons(targets:Dictionary) -> void:
	var stage=play.stage
	var hands:=held()
	var i:=0
	var seen:={}
	for item in hands.values():
		if seen.has(item): continue
		seen[item]=true
		targets["drop_"+str(item.name)]=Rect2(230+i*245,55,190,62)
		if item.closeup_scene and (not item.definition.cue_only or item.detail_cued): targets["inspect_"+str(item.name)]=Rect2(33,214+i*145,162,132)
		i+=1
	var pointer=stage.pointer
	var take:bool=pointer.context_open and nearby(pointer.focused)!=null
	Nearby.layout(stage,targets,hands,take)
	play.entry.buttons(targets)
	play.satchel.buttons(targets)

func command(key:String) -> bool:
	if key!="take" and not key.begins_with("drop_") and not key.begins_with("inspect_"): return false
	var stage=play.stage
	var actor:String=play.input_role()
	var hand:int=stage.pointer.focused
	stage.pointer.context_open=false
	if play.runner.paused or stage.detail.visible: return true
	if key=="take":
		var item=nearby(hand)
		if not item: return true
		if play.lift.groups.has(item):
			if play.lift.claim(item,actor,hand): stage.sound.cue("tick")
		elif play.ensemble.hold(item,actor,hand):
			play.moments.append({"kind":"take_prop","role":actor,"ref":item_id(item),"act_epoch":play.runner.act_epoch})
			stage.sound.cue("tick")
		return true
	if key.begins_with("inspect_"):
		for item in play.items.values():
			if item.fixed and key=="inspect_"+str(item.name):
				stage.detail.open(item)
				return true
	for item in held().values():
		if key=="inspect_"+str(item.name) and item.closeup_scene:
			stage.detail.open(item)
			break
		if key=="drop_"+str(item.name):
			if play.lift.groups.has(item): play.lift.drop(item)
			else: play.ensemble.release(item)
			break
	return true
