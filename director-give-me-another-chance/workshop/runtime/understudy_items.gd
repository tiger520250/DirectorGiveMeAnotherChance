extends RefCounted
## 替演私有物件不加入真人可触碰的道具列表。共享物件仍用同一个实体。
const Opening=preload("res://workshop/core/opening.gd")
const GHOST:=Color(0.78,0.9,1,0.36)
var copies:={}
var dimmed:={}

func restore_view() -> void:
	for item in dimmed:
		if is_instance_valid(item): item.modulate=dimmed[item]
	dimmed.clear()

func _apart(a,b) -> bool:
	return not b or a.position.distance_squared_to(b.position)>16 or absf(angle_difference(a.rotation,b.rotation))>0.05

func refresh_view(play) -> void:
	restore_view()
	if copies.is_empty(): return
	var selected:Dictionary=copies.get(play.input_role(),{})
	for id in selected:
		var local=play.items.get(id)
		if local and play.personal.has(id):
			# Keep the original in the physics simulation even at identical positions.
			dimmed[local]=local.modulate
			local.modulate=GHOST if _apart(local,selected[id]) else Color.TRANSPARENT
	for key in copies:
		for id in copies[key]:
			var item=copies[key][id]
			var primary=selected.get(id,play.items.get(id))
			item.modulate=Color.WHITE if item==primary else GHOST
			item.visible=item==primary or _apart(item,primary)
var notes:={}
var owned_pose:={}
var walking:={}

func capture(play) -> Dictionary:
	var result:={}
	for key in copies:
		var held:=[]
		for id in copies[key]:
			var item=copies[key][id]
			if play.ensemble.owner(item)!=key: continue
			var data:=Opening.default_item(play.opening.private_items[key][id].kind,id,item.position.x)
			data.personal=true
			Opening._set_grips(data,[{"role":key,"hand":item.guest_hand}])
			held.append(data)
		result[key]=held
	return result

func plan(part:Dictionary,previous:Dictionary) -> Dictionary:
	var result:={}
	if previous.get("private_items",{}).is_empty() and not part.opening.props.any(func(p):return p.get("personal",false)): return result
	for role in part.opening.actors:
		var key:String=role.role
		var resolved:=Opening.resolve_for(part,previous,key)
		result[key]={}
		for record in resolved.stage.props:
			if not record.get("personal",false) or record.kind=="Crate": continue
			result[key][record.id]=record
	return result

func populate(play) -> void:
	copies.clear()
	notes.clear()
	owned_pose.clear()
	walking.clear()
	if play.replica: return
	for key in play.understudy.slots:
		if not play.ensemble.drivers.has(key): continue
		copies[key]={}
		for id in play.opening.get("private_items",{}).get(key,{}):
			var entry:Dictionary=play.opening.private_items[key][id]
			if not play.personal.has(id) and entry.owner!=key: continue
			var prop=preload("res://props/ring.gd").new() if entry.kind=="Ring" else play.stage.props.get_node(entry.kind).duplicate(Node.DUPLICATE_SCRIPTS)
			prop.name="UnderstudyProp%d"%play._clones.size()
			play.stage.props.add_child(prop)
			play._clones.append(prop)
			prop.reset()
			prop.position=Vector2(entry.x,entry.y)
			prop.modulate=GHOST
			prop.hide()
			copies[key][id]=prop
			if entry.owner==key and not play.ensemble.hold(prop,key,int(entry.hand),true):
				play.opening.warnings.append(entry.name+"：替演开场没有空手")

func leave(play,key:String) -> void:
	if owned_pose.erase(key): play.ensemble.posed.erase(key)
	notes.erase(key)
	walking.erase(key)

func advance(play,key:String,cues:Dictionary,dt:float) -> void:
	var cue:Dictionary=cues.get("lift_prop",cues.get("hold_prop",cues.get("take_prop",{})))
	var id:String=cue.get("id","")
	var item=copies.get(key,{}).get(id,null if play.personal.has(id) else play.items.get(id))
	if not item or play.satchel.packed.has(id) or item.required_hands!=1 or item.fixed:
		leave(play,key)
		return
	var cast=play.ensemble
	var body=cast.actors[key]
	var owner:String=cast.owner(item)
	if owner!="" and owner!=key:
		leave(play,key)
		notes[key]="等待道具空闲"
		return
	var hand:int=item.guest_hand if owner==key else cast._hand(body,item.position)
	if hand<0:
		leave(play,key)
		notes[key]="等待空手"
		return
	owned_pose[key]=true
	cast.posed[key]=true
	if owner==key:
		if cues.has("lift_prop"):
			var shoulder:Vector2=body._local(body.arms[hand])
			cast._aim(body,hand,shoulder+Vector2((hand*2-1)*78,-56),dt)
			notes[key]="抬起道具"
		else: notes[key]="握住道具"
		return
	if item.occupied or not item.resting: return
	var npc=cast.drivers[key]
	if absf(item.position.x-body.rig.position.x)>155 and not walking.has(key):
		walking[key]=item.position.x+signf(body.rig.position.x-item.position.x)*115.0
	if walking.has(key):
		npc.target_x=walking[key]
		if npc._swing>=0 or absf(body.feet[0].x-npc.target_x+55)>1 or absf(body.feet[1].x-npc.target_x-55)>1:
			npc.action="walk"
			npc._stride(dt)
			notes[key]="走近道具"
			return
		walking.erase(key)
	cast._aim(body,hand,item.position,dt)
	notes[key]="伸手拿取"
	if cast.hold(item,key,hand): play.moments.append({"kind":"take_prop","role":key,"ref":id})

func update(play,dt:float,facts:Array) -> void:
	for key in copies:
		var actor=play.ensemble.actors[key]
		for id in copies[key]:
			var item=copies[key][id]
			if play.ensemble.owner(item)==key:
				item.position=actor.controls[item.guest_hand]+item.anchor.origin
				item.rotation=item.anchor.get_rotation()
				var bottom:float=item.position.y+item.extent().y
				var floor_y:float=play.stage.props._bed(item,bottom)
				item.position.y=minf(item.position.y,floor_y-item.extent().y)
				actor.load_weight=item.weight
				actor.load_moment=item.position*item.weight
				play._item_facts(facts,id,key,item)
			else: play.stage.props._fall(item,dt)
	refresh_view(play)
