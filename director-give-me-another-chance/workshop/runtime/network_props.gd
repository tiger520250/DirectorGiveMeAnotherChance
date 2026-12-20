extends RefCounted
const Letter = preload("res://props/letter.gd")
## One authoritative owner per portable item. Requests are bound to one opening.
var session:Node
var play
var pending:={}
var revision:={}
var owners:={}
var last:={}
var latest:={}
var angles:={}
var next_id:=0
var detail_serial := 0
var last_detail := 0
var open_detail := ""

func reset(show:Node) -> void:
	session=show
	play=show.play
	pending.clear()
	detail_serial = 0
	last_detail = 0
	open_detail = ""
	revision.clear()
	owners.clear()
	last.clear()
	latest.clear()
	angles.clear()
	for id in play.items:
		var prop=play.items[id]
		if prop.fixed or prop.required_hands!=1 or play.personal.has(id): continue
		owners[id]=play.ensemble.owner(prop)
		revision[id]=0
	if show.room.guest: play.stage.props.workshop_grab=request

func request(item,hand:int) -> bool:
	var id=play.items.find_key(item)
	if not owners.has(id): return false
	if hand not in [0,1]: return true
	if pending.has(id) or owners[id]==play.role: return true
	next_id+=1
	pending[id]=next_id
	# 握住时先按顺序送达手的位置，房主仍按实际接触距离和道具归属判定。
	session.send_contact_pose()
	session._send("grasp",[id,hand,revision[id],next_id])
	play.stage.props.clear_offer()
	return true

func _publish(id:String,ack:=0,force:=false) -> void:
	var item=play.items[id]
	var current:String=play.ensemble.owner(item)
	var hand:int=item.guest_hand if current!=play.role else item.grips[0]
	var changed:bool=current!=owners[id]
	if changed:
		revision[id]+=1
		angles.erase(id)
	owners[id]=current
	var offered := _offered_to_guest(item)
	# 交接的开始和撤回决定客机能否接取，不能跟随普通位置快照丢弃。
	var offer_changed: bool = (last[id].back() if last.has(id) else false) != offered
	var refresh_offer: bool = offered and session.seq%10==0
	var state:=[current,hand,item.position,item.rotation,item.resting,offered]
	if not force and not changed and not refresh_offer and last.get(id)==state and session.seq%25!=0: return
	last[id]=state
	session._send("object",[id,revision[id],ack,session.seq]+state,changed or offer_changed or refresh_offer or force)

func _offered_to_guest(item) -> bool:
	if not play.stage.props.offered_items.has(item): return false
	var owner:String=play.ensemble.owner(item)
	return play.ensemble.jobs.get(owner,{}).get("target")==play.remote_role

func tick() -> void:
	for id in owners:
		if play.satchel.packed.has(id): continue
		var item=play.items[id]
		if not session.room.guest:
			if angles.has(id) and play.ensemble.owner(item)==play.remote_role:
				var actor=play.ensemble.actors[play.remote_role]
				var frame:Transform2D=actor.attachment(item.guest_hand)
				var target:Transform2D=frame*angles[id]
				item.anchor=Transform2D(target.get_rotation(),target.origin-frame.origin)
			_publish(id)
		elif owners[id]==play.role and not item.grips.is_empty():
			var hand:int=item.grips[0]
			var wrist:Transform2D=play.stage.body.attachment(hand)
			var relative:Transform2D=wrist.affine_inverse()*item.transform
			var shape:=[relative.get_rotation(),relative.origin]
			if angles.get(id)!=shape or session.seq%10==0:
				angles[id]=shape
				session._send("wrist",[id,revision[id],session.seq]+shape,false)
		elif owners[id]==play.role and item.grips.is_empty() and not pending.has(id):
			next_id+=1
			pending[id]=next_id
			session._send("release",[id,revision[id],next_id])

func receive(msg:Array) -> void:
	if msg.size()<5 or not msg[4] is String or not owners.has(msg[4]): return
	var id:String=msg[4]
	if play.satchel.packed.has(id): return
	var item=play.items[id]
	if session.room.guest:
		if msg[3]=="object": _replicate(id,item,msg)
		return
	if msg[3]=="wrist" and msg.size()==9:
		if not msg[5] is int or msg[5]!=revision[id] or play.ensemble.owner(item)!=play.remote_role: return
		if not msg[6] is int or msg[6]<=latest.get(id,-1): return
		if not msg[7] is float or not is_finite(msg[7]) or absf(msg[7])>PI+0.01: return
		if not msg[8] is Vector2 or not msg[8].is_finite() or msg[8].length()>item.size.length()*0.5+24: return
		latest[id]=msg[6]
		angles[id]=Transform2D(msg[7],msg[8])
	elif msg[3]=="release" and msg.size()==7 and msg[5] is int and msg[6] is int:
		if revision[id]==msg[5] and play.ensemble.owner(item)==play.remote_role:
			play.ensemble.release(item)
			play.stage.props.prepare_landing(item)
		_publish(id,msg[6],true)
	elif msg[3]=="grasp" and msg.size()==8 and msg[5] is int and msg[5] in [0,1] and msg[6] is int and msg[7] is int:
		var hand:int=msg[5]
		var actor=play.ensemble.actors.get(play.remote_role)
		var current:String=play.ensemble.owner(item)
		var allowed:bool=current=="" or _offered_to_guest(item)
		if actor and allowed and not play.stage.props._bearing(item,-1) and play.peer_fresh and revision[id]==msg[6] and not item.occupied and item.touches(actor.controls[hand],9) and play.ensemble.hold(item,play.remote_role,hand):
			play.moments.append({"kind":"take_prop","ref":id,"role":play.remote_role,"act_epoch":session.epoch})
		_publish(id,msg[7],true)

func _replicate(id:String,item,msg:Array) -> void:
	if msg.size()!=14 or not msg[5] is int or not msg[6] is int or not msg[7] is int or not msg[8] is String: return
	if not msg[9] is int or not msg[10] is Vector2 or not msg[10].is_finite() or not msg[11] is float or not is_finite(msg[11]) or not msg[12] is bool or not msg[13] is bool: return
	var holder:String=msg[8]
	var hand:int=msg[9]
	if holder!="" and (not play.ensemble.actors.has(holder) or hand not in range(11)): return
	if pending.get(id)==msg[6]: pending.erase(id)
	if msg[5]<revision[id] or msg[5]==revision[id] and msg[7]<latest.get(id,-1): return
	var changed:bool=msg[5]!=revision[id] or holder!=owners[id]
	var room=play.stage.props
	if holder!=play.role and not item.grips.is_empty(): room.drop(item)
	if play.ensemble.holders.has(item) and (changed or holder==play.role): play.ensemble.release(item)
	revision[id]=msg[5]
	latest[id]=msg[7]
	owners[id]=holder
	if holder==play.role:
		if changed and item.grips.is_empty() and not pending.has(id) and not room.bindings.has(hand):
			item.net_taken=false
			item.position=msg[10]
			item.rotation=msg[11]
			room._attach(item,hand,true)
		return
	item.net_taken=holder!="" and not msg[13]
	item.position=msg[10]
	item.rotation=msg[11]
	item.resting=msg[12]
	if holder=="" and changed:
		room.prepare_landing(item)
		item.velocity=Vector2.ZERO
	item.z_index=0 if holder=="" else 2
	if holder!="" and hand in [0,1]:
		play.ensemble.bind_guest(item,holder,hand)
		item.resting=msg[12]
		if msg[13]: room.offered_items[item]=true
		else: room.offered_items.erase(item)

# 信件有独立的共读协议，其余特写只需要提交本次操作结果。
func send_detail(moment: Dictionary) -> void:
	var item = play.items.get(moment.ref)
	if not item or item is Letter: return
	detail_serial += 1
	session._send("prop_detail",[moment.ref, detail_serial, moment.status])

func receive_detail(msg: Array) -> void:
	if msg.size()!=7 or not msg[4] is String or not msg[5] is int or msg[5]<=last_detail: return
	var id: String = msg[4]
	var item = play.items.get(id)
	if not item or not item.closeup_scene or item is Letter: return
	var status = msg[6]
	if status not in ["opened","completed","cancelled"]: return
	if status!="opened" and open_detail!=id: return
	if status!="cancelled":
		if item.definition.cue_only and not play.directed_props.detail_targets(play.remote_role,play.runner.active_events()).has(id): return
		if play.personal.has(id):
			var sample: Dictionary = play.copies.samples.get(id,{})
			var actor = play.ensemble.actors.get(play.remote_role)
			if not actor or sample.is_empty() or not play.copies._valid_grips(actor,item,sample,{}): return
		elif not item.fixed and play.ensemble.owner(item)!=play.remote_role:
			return
	last_detail = msg[5]
	open_detail = id if status=="opened" else ""
	play.moments.append({"kind":"detail","ref":id,"role":play.remote_role,"status":status,"act_epoch":session.epoch})
