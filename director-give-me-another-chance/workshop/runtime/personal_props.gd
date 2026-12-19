extends RefCounted
## The local physical instance is the only pickable copy. A peer never writes to it.
var session:Node
var play:Node
var shadows:={}
var samples:={}
var previous:={}
# 位移中的中间帧允许丢失，停稳后补发一次可靠位置。
var moving:={}
var serial:={}
var picked:={}
var awaiting:={}

func clear() -> void:
	for shadow in shadows.values():
		if is_instance_valid(shadow): shadow.queue_free()
	shadows.clear()
	samples.clear()
	previous.clear()
	moving.clear()
	serial.clear()
	picked.clear()
	awaiting.clear()

func reset(show:Node) -> void:
	clear()
	session=show
	play=show.play
	for id in play.personal:
		var item=play.items[id]
		var shadow:=Sprite2D.new()
		shadow.texture=item.artwork
		if shadow.texture: shadow.scale=item.size/shadow.texture.get_size()
		shadow.modulate=Color(0.78,0.9,1,0.32)
		shadow.hide()
		shadow.z_index=0
		play.stage.props.add_child(shadow)
		shadows[id]=shadow
		picked[id]=0

func taken(id:String) -> void:
	if picked.has(id): picked[id]+=1

# Only held personal items can cross a curtain. No entry means released.
func final_grips() -> Array:
	var result:=[]
	for id in shadows:
		var item=play.items[id]
		if item.grips.size()!=item.required_hands: continue
		if not item.grips.all(func(i): return i in [0,1]): continue
		result.append([id,item.grips.duplicate(),item.position,item.rotation,picked[id]])
	return result

func receive_final(sequence:int,rows:Array) -> bool:
	if rows.size()>2: return false
	samples.clear()
	var used:={}
	var actor=play.ensemble.actors.get(play.remote_role)
	if not actor: return false
	for row in rows:
		if not row is Array or row.size()!=5 or not row[0] is String: return false
		var id:String=row[0]
		if not shadows.has(id) or samples.has(id): return false
		receive([null,null,null,null,id,sequence,row[1],row[2],row[3],row[4]])
		if not samples.has(id) or not samples[id].grips.all(func(i): return i in [0,1]): return false
		if not _valid_grips(actor,play.items[id],samples[id],used): return false
	return true

func tick() -> void:
	for id in shadows:
		var item=play.items[id]
		var grips:Array=item.grips.duplicate()
		var state:=[grips,item.position,item.rotation,picked[id]]
		var old:Array=previous.get(id,[])
		var important:bool=old.is_empty() or old[0]!=grips or old[3]!=picked[id]
		var changed:bool=state!=old
		if not changed and moving.has(id): important=true
		if changed and not important:
			moving[id]=true
		else:
			moving.erase(id)
		if not important and not changed and session.seq%10!=0: continue
		previous[id]=state
		session._send("personal",[id,session.seq]+state,important)

func receive(msg:Array) -> void:
	if msg.size()!=10 or not msg[4] is String or not shadows.has(msg[4]) or not msg[5] is int: return
	var id:String=msg[4]
	if msg[5]<=serial.get(id,-1) or not msg[6] is Array or not msg[7] is Vector2 or not msg[7].is_finite() or msg[7].length()>16000: return
	if not msg[8] is float or not is_finite(msg[8]) or absf(msg[8])>TAU or not msg[9] is int or msg[9]<0: return
	var item=play.items[id]
	var grips:Array=msg[6]
	if grips.size()>item.required_hands: return
	for i in grips:
		if not i is int or i not in range(11) or grips.count(i)!=1 or (item.required_hands==2 and i>=2): return
	var prior:int=samples.get(id,{}).get("count",0)
	if msg[9]<prior: return
	if msg[9]>prior and not play.replica: awaiting[id]=true
	serial[id]=msg[5]
	samples[id]={"grips":grips,"point":msg[7],"angle":msg[8],"count":msg[9]}
	var ghost:Sprite2D=shadows[id]
	ghost.position=msg[7]
	ghost.rotation=msg[8]
	_refresh(id)

# 远端不动时本地物品也能移开或重合，不能只由收包驱动可见性。
func refresh_shadows() -> void:
	for id in samples:
		if play.items.has(id) and shadows.has(id): _refresh(id)

func _refresh(id:String) -> void:
	var item=play.items[id]
	var ghost:Sprite2D=shadows[id]
	ghost.modulate=Color.WHITE if play.race_view.watching else Color(0.78,0.9,1,0.32)
	ghost.visible=play.race_view.watching or ghost.position.distance_to(item.position)>4 or absf(angle_difference(ghost.rotation,item.rotation))>0.05

# 跨幕只带走经姿势验证的握点。位置由下一幕演员的手决定。
func held_by_peer() -> Array:
	var held:=[]
	if not play or not play.peer_pose_current or not play.peer_fresh: return held
	var actor=play.ensemble.actors.get(play.remote_role)
	if not actor: return held
	var busy:={}
	for id in samples:
		var data:Dictionary=samples[id]
		var item=play.items[id]
		if not _valid_grips(actor,item,data,busy): continue
		var points:=[]
		for hand in data.grips:
			if hand in [0,1]: points.append({"role":play.remote_role,"hand":hand})
		if points.size()!=item.required_hands: continue
		var original:Dictionary=play.opening.stage.props.filter(func(p):return p.id==id).front()
		var record:Dictionary=original.duplicate(true)
		preload("res://workshop/core/opening.gd")._set_grips(record,points)
		held.append(record)
	return held

func _valid_grips(actor,item,data:Dictionary,busy:Dictionary) -> bool:
	if data.grips.size()!=item.required_hands: return false
	for hand in data.grips:
		var offset:Vector2=(actor.controls[hand]-data.point).rotated(-data.angle).abs()-item.size/2
		if busy.has(hand) or offset.max(Vector2.ZERO).length()>40: return false
	for hand in data.grips: busy[hand]=true
	return true

func append_facts(facts:Array) -> void:
	if not play or play.replica or not play.peer_fresh: return
	var actor=play.ensemble.actors.get(play.remote_role)
	if not actor: return
	var busy:={}
	for id in samples:
		var item=play.items[id]
		var data:Dictionary=samples[id]
		var grips:Array=data.grips
		if grips.size()!=item.required_hands:
			awaiting.erase(id)
			continue
		if not _valid_grips(actor,item,data,busy): continue
		var row:={"role":play.remote_role,"ref":id,"act_epoch":session.epoch}
		if awaiting.erase(id): facts.append(row.merged({"kind":"take_prop"}))
		facts.append(row.merged({"kind":"hold_prop"}))
		var half:float=(absf(sin(data.angle))*item.size.x+absf(cos(data.angle))*item.size.y)*0.5
		var floor_y:=688.0
		for other in play.items:
			if other==id: continue
			var base=play.items[other]
			if base.platform<=0: continue
			var pt:Vector2=base.position
			if play.personal.has(other):
				if not samples.has(other) or not samples[other].grips.is_empty(): continue
				pt=samples[other].point
			elif not base.supports(data.point.x): continue
			var top:float=pt.y+base.size.y*0.5-base.platform
			if absf(data.point.x-pt.x)<base.size.x*0.45 and data.point.y+half<=top+4: floor_y=minf(floor_y,top)
		if floor_y-data.point.y-half>=12: facts.append(row.merged({"kind":"lift_prop"}))
