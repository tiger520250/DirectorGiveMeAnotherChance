extends RefCounted
## A grip identifies an actor and a hand, even when two actors use hand 0.
## Physics remains on the authority. The replica never advances the box itself.
var play:Node
var groups:={}
var axes:={}
var anchors:={}
var revisions:={}
var pending:={}
var last_frame:={}
var resting:={}
var session:Node
var releasing:=false

func reset(driver:Node) -> void:
	clear()
	play=driver
	play.stage.props.workshop_lift=self
	for id in play.items:
		var item=play.items[id]
		if item.required_hands!=2 or item.fixed or play.personal.has(id): continue
		groups[item]=item.grip.joint_slots
		revisions[item]=0

func clear() -> void:
	for item in groups.keys():
		if is_instance_valid(item): _free_hands(item)
	groups.clear()
	axes.clear()
	anchors.clear()
	revisions.clear()
	pending.clear()
	last_frame.clear()
	resting.clear()

func _point(slot:Dictionary) -> Vector2:
	return play.ensemble.actors[slot.role].controls[int(slot.hand)]

func _free_hands(item) -> void:
	releasing=true
	item.shared=false
	if not item.grips.is_empty(): play.stage.props.drop(item)
	for slot in groups[item]:
		var actor=play.ensemble.actors.get(slot.role)
		if not is_instance_valid(actor): continue
		actor.carrying[slot.hand]=false
		actor.arms[slot.hand].middle.z_index=0
		actor.shared_grip=false
		if slot.role!=play.role:
			actor.load_weight=0.0
			actor.load_moment=Vector2.ZERO
	item.grip.joint_slots.clear()
	axes.erase(item)
	anchors.erase(item)
	item.resting=false
	item.z_index=0
	item.velocity=item.velocity.limit_length(440)
	play.stage.props.prepare_landing(item)
	releasing=false

func _bind(item,slot:Dictionary) -> void:
	var actor=play.ensemble.actors[slot.role]
	var hand:=int(slot.hand)
	if slot.role==play.role:
		play.stage.props._attach(item,hand,true)
	else:
		actor.carrying[hand]=true
		actor.arms[hand].middle.z_index=1
	groups[item].append({"role":slot.role,"hand":hand})

func _anchor(item,opening:bool) -> void:
	var slots:Array=groups[item]
	var a:=_point(slots[0])
	var b:=_point(slots[1])
	var axis:=b-a
	if opening:
		item.position=(a+b)*0.5
		item.position.y=minf(item.position.y,play.stage.props._bed(item,item.position.y)-item.extent().y)
	axes[item]=axis
	anchors[item]=Transform2D(axis.angle(),(a+b)*0.5).affine_inverse()*item.transform
	item.shared=true
	item.z_index=1
	item.resting=false
	item.lift_start=item.position.y
	for slot in slots: play.ensemble.actors[slot.role].shared_grip=slots[0].role==slots[1].role

func restore(item,slots:Array) -> void:
	if slots.size()!=2: return
	for slot in slots:
		var actor=play.ensemble.actors.get(slot.role)
		if not actor or actor.carrying[int(slot.hand)]: return
	for slot in slots: _bind(item,slot)
	_anchor(item,true)

func owners(item) -> Array:
	var result:=[]
	if groups.get(item,[]).size()==2:
		for slot in groups[item]:
			if slot.role not in result: result.append(slot.role)
	return result

func grab(item,hand:int) -> void:
	if hand not in [0,1] or pending.has(item): return
	if play.replica: _request(item,hand)
	else: _claim(item,play.role,hand)
	play.stage.props.clear_offer()

func claim(item,role:String,hand:int) -> bool:
	if play.replica or hand not in [0,1] or not groups.has(item): return false
	return _claim(item,role,hand)

func _claim(item,role:String,hand:int) -> bool:
	var actor=play.ensemble.actors.get(role)
	var slots:Array=groups[item]
	if not actor or slots.size()>=2 or actor.carrying[hand] or item.occupied: return false
	var point:Vector2=actor.controls[hand]
	var on_top:bool=play.stage.props.palm_on_top(item,actor,hand)
	if not item.touches(point,9) and not on_top: return false
	if not slots.is_empty() and _point(slots[0]).distance_to(point)<16: return false
	if play.stage.props._bearing(item,hand if role==play.role else -1,slots.is_empty()): return false
	_bind(item,{"role":role,"hand":hand})
	revisions[item]+=1
	if slots.size()==2:
		_anchor(item,false)
		for key in owners(item): play.moments.append({"kind":"take_prop","role":key,"ref":play.items.find_key(item)})
	return true

func drop(item) -> void:
	if groups[item].is_empty(): return
	if play.replica:
		if not pending.has(item): _request(item,-1)
		return
	_free_hands(item)
	revisions[item]+=1

func solve(item,dt:float) -> void:
	if play.replica: return
	var slots:Array=groups[item]
	for slot in slots:
		var actor=play.ensemble.actors[slot.role]
		if actor.fallen or (slot.role==play.remote_role and session and session.age>1.5):
			drop(item)
			return
	if slots.size()==1:
		if item.distance(_point(slots[0]))>46: drop(item)
		elif slots[0].role==play.role: play.stage.props._carry(item,dt)
		return
	var a:=_point(slots[0])
	var b:=_point(slots[1])
	var axis:=b-a
	var initial:Vector2=axes[item]
	if axis.length()>initial.length()+135:
		drop(item)
		return
	var turn:=clampf(initial.angle_to(axis),-0.86,0.86)
	var aim:Transform2D=Transform2D(initial.angle()+turn,(a+b)*0.5)*anchors[item]
	var old:Vector2=item.position
	item.rotation=aim.get_rotation()
	var half:Vector2=item.extent()
	item.position.x=clampf(aim.origin.x,162+play.stage.body.extension_left+half.x,1438+play.stage.body.extension_right-half.x)
	item.position.y=clampf(aim.origin.y,100+half.y,play.stage.props._bed(item,old.y+half.y)-half.y)
	item.velocity=(item.position-old)/maxf(0.001,dt)
	for role in owners(item):
		if role==play.role: continue
		var actor=play.ensemble.actors[role]
		actor.load_weight=item.weight*(1 if slots[0].role==slots[1].role else 0.5)
		actor.load_moment=item.position*actor.load_weight

func _request(item,hand:int) -> void:
	if not session: return
	pending[item]=session.seq
	session._send("lift_request",[play.items.find_key(item),revisions[item],hand,session.seq])

func tick() -> void:
	if play.replica: return
	for item in groups: _publish(item,-1)

func _publish(item,reply:int) -> void:
	var changed:bool=last_frame.get(item,-1)!=revisions[item]
	last_frame[item]=revisions[item]
	var landed:bool=item.resting and not resting.get(item,false)
	resting[item]=item.resting
	if not changed and not landed and reply<0 and item.resting and session.seq%25!=0: return
	session._send("lift",[play.items.find_key(item),revisions[item],session.seq,reply,groups[item],item.position,item.rotation,item.resting],changed or landed or reply>=0)

func receive(msg:Array) -> void:
	if msg.size()<8 or not msg[4] is String or not msg[5] is int or not msg[6] is int or not msg[7] is int: return
	var item=play.items.get(msg[4])
	if not groups.has(item): return
	if not play.replica:
		if msg[3]!="lift_request" or msg.size()!=8: return
		if msg[5]==revisions[item]:
			if msg[6]==-1 and groups[item].any(func(s):return s.role==play.remote_role): drop(item)
			elif msg[6] in [0,1] and play.peer_fresh: _claim(item,play.remote_role,msg[6])
		_publish(item,msg[7])
		return
	if msg[3]!="lift" or msg.size()!=12 or not msg[8] is Array or msg[8].size()>2 or not msg[9] is Vector2 or not msg[9].is_finite() or not msg[10] is float or not is_finite(msg[10]) or not msg[11] is bool: return
	if msg[7]==pending.get(item,-2): pending.erase(item)
	if msg[5]<revisions[item] or msg[5]==revisions[item] and msg[6]<last_frame.get(item,-1): return
	var seen:=[]
	for slot in msg[8]:
		if not slot is Dictionary or not slot.get("role") is String or not play.ensemble.actors.has(slot.role) or not slot.get("hand") is int or slot.hand not in [0,1]: return
		var key:String=slot.role+":"+str(slot.hand)
		if key in seen: return
		seen.append(key)
	last_frame[item]=msg[6]
	if msg[5]!=revisions[item] or groups[item]!=msg[8]:
		_free_hands(item)
		for slot in msg[8]: _bind(item,slot)
		if msg[8].size()==2: _anchor(item,false)
		revisions[item]=msg[5]
	item.position=msg[9]
	item.rotation=msg[10]
	item.resting=msg[11]
