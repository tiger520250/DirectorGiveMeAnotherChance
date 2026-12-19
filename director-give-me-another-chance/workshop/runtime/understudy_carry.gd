extends RefCounted
## 只控制替演的步态与手臂。握点、承重、脱手和离地判定由实体道具处理。
var tasks:={}
var notes:={}
var retry:={}

func reset() -> void:
	tasks.clear()
	notes.clear()
	retry.clear()

func leave(play,key:String,keep_grip:=false) -> void:
	notes.erase(key)
	if not tasks.has(key): return
	var task:Dictionary=tasks[key]
	tasks.erase(key)
	play.ensemble.posed.erase(key)
	if not keep_grip and task.bound and _slot(play.lift.groups.get(task.item,[]),key)>=0:
		play.lift.drop(task.item)

func _slot(group:Array,key:String) -> int:
	for point in group:
		if point.role==key: return int(point.hand)
	return -1

func advance(play,key:String,directions:Dictionary,dt:float) -> void:
	var cue:Dictionary=directions.get("lift_prop",directions.get("hold_prop",directions.get("take_prop",{})))
	var item=play.items.get(cue.get("id",""))
	# 已合抬的实体在台词、转场等没有新搬运要求时继续握持，单手预留则取消。
	if tasks.has(key) and cue.is_empty() and tasks[key].bound and tasks[key].item.shared:
		item=tasks[key].item
	if tasks.has(key) and tasks[key].item!=item: leave(play,key)
	if not play.lift.groups.has(item): return
	var cast=play.ensemble
	var body=cast.actors[key]
	var group:Array=play.lift.groups[item]
	var hand:=_slot(group,key)
	if tasks.has(key) and tasks[key].bound and hand<0:
		leave(play,key)
		retry[key]=cast.time+0.65
	if cast.time<retry.get(key,0.0): return
	if not tasks.has(key):
		if hand<0:
			if group.size()>=2 or not item.resting: return
			hand=1 if body.rig.position.x<item.position.x else 0
			if body.carrying[hand] or body.pinned[hand]: hand=1-hand
			if body.carrying[hand] or body.pinned[hand]:
				notes[key]="没有空手可搭上箱沿"
				return
		tasks[key]={"item":item,"hand":hand,"bound":_slot(group,key)>=0,"side":-1 if body.rig.position.x<item.position.x else 1}
	var state:Dictionary=tasks[key]
	hand=state.hand
	cast.posed[key]=true
	if not state.bound:
		var half:Vector2=item.extent()
		var goal:Vector2=item.position+Vector2(state.side*(half.x-14.0),-half.y)
		var npc=cast.drivers[key]
		if absf(goal.x-body.rig.position.x)>102.0: state.walk=true
		var stop_x:float=goal.x+state.side*88.0
		if state.get("walk",false) and npc._swing<0 and absf(body.feet[0].x-stop_x+55)<1 and absf(body.feet[1].x-stop_x-55)<1:
			state.walk=false
		if state.get("walk",false) or npc._swing>=0:
			npc.target_x=stop_x
			npc.action="walk"
			npc._stride(dt)
			notes[key]="走近箱沿"
			return
		cast._aim(body,hand,goal,dt)
		notes[key]="伸手够箱沿"
		if absf(body.controls[hand].x-goal.x)>minf(16.0,half.x*0.3): return
		state.bound=play.lift.claim(item,key,hand)
		if not state.bound: return
	if group.size()<2:
		notes[key]="等另一边握住"
		return
	var partner:Dictionary=group[1] if group[0].role==key else group[0]
	if partner.role==key: return
	var peer:Vector2=cast.actors[partner.role].controls[int(partner.hand)]
	if not state.has("base"):
		state.base=peer
		state.start=body.controls[hand]
	var delta:Vector2=peer-state.base
	cast._aim(body,hand,state.start+delta,dt)
	notes[key]="跟随同伴抬起" if delta.y < -8 else "等同伴起抬"
