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
	var id=play.items.find_key(item)
	if id==null:
		for inventory in play.understudy.props.copies.values():
			id=inventory.find_key(item)
			if id!=null: break
	return "" if id==null else id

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

func buttons(targets:Dictionary) -> void:
	var stage=play.stage
	var hands:=held()
	var i:=0
	var seen:={}
	for item in hands.values():
		if seen.has(item): continue
		seen[item]=true
		targets["drop_"+str(item.name)]=Rect2(230+i*245,55,190,62)
		if item.closeup_scene: targets["inspect_"+str(item.name)]=Rect2(33,214+i*145,162,132)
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
	for item in held().values():
		if key=="inspect_"+str(item.name) and item.closeup_scene:
			stage.detail.open(item)
			break
		if key=="drop_"+str(item.name):
			if play.lift.groups.has(item): play.lift.drop(item)
			else: play.ensemble.release(item)
			break
	return true
