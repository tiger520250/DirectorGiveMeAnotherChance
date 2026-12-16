extends RefCounted
## 房主推进自由排练；可靠消息分配道具，姿态帧仅更新已授权的物体。
const Remote = preload("res://lan/remote_actor.gd")
var room
var stage
var npc
var leases := {}
var pending := {}
var sequence := 0
var previous := PackedFloat32Array()
var target := PackedFloat32Array()
var pose := PackedFloat32Array()
var blend := 0.0
var head := Vector2.ZERO
var suppress := false

func _init(session) -> void:
	room=session
	stage=room.stage
	npc=stage.partner

func clear() -> void:
	if room.coop:
		room.coop.end(false)
		room.coop.watching=false
		if stage.detail.item: stage.detail.close()
		room.coop.last_read=[]
	previous=PackedFloat32Array()
	target=PackedFloat32Array()
	pose=PackedFloat32Array()
	suppress=true
	for item in stage.props.items:
		if item.net_taken:
			item.net_taken=false
			item.resting=false
			item.z_index=0
		if room.guest and not item.grips.is_empty(): stage.props.drop(item)
	leases.clear()
	pending.clear()
	suppress=false

func _state(item) -> Array:
	var data := [item.position,item.rotation,item.velocity,item.sideways,item.resting,item.floor_angle]
	if item.name==&"Letter": data.append_array([item.tear,item.pull,item.unfold])
	return data

func _apply(item, data: Variant) -> bool:
	if not data is Array or data.size()!=(9 if item.name==&"Letter" else 6): return false
	if not data[0] is Vector2 or not data[0].is_finite() or not data[2] is Vector2 or not data[2].is_finite(): return false
	if not data[3] is bool or not data[4] is bool: return false
	for i in [1,5,6,7,8]:
		if i<data.size() and (typeof(data[i]) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(data[i])): return false
	item.position=data[0].clamp(Vector2(-9400,-1000),Vector2(3300,780))
	item.rotation=wrapf(data[1],-PI,PI)
	item.velocity=data[2].limit_length(2000)
	item.sideways=data[3]
	item.resting=data[4]
	item.floor_angle=clampf(data[5],-PI,PI)
	if data.size()==9:
		item.tear=maxf(item.tear,clampf(data[6],0,1))
		item.pull=maxf(item.pull,clampf(data[7],0,1))
		item.unfold=maxf(item.unfold,clampf(data[8],0,1))
		item.queue_redraw()
	return true

func capture() -> Array:
	var objects := []
	for item in stage.props.items:
		if item.fixed: continue
		var key:=str(item.name)
		if room.guest:
			if leases.has(key) and not item.grips.is_empty(): objects.append([key,leases[key],_state(item)])
		else:
			objects.append([key,leases.get(key,0),_state(item),item.net_taken or not item.grips.is_empty(),item.guest_hand,item.occupied,item.z_index])
	if room.guest: return [objects]
	return [objects,Remote.capture(npc.body.rig,Vector2.ZERO),npc.action,npc.reply,npc.reveal.count,npc.body.fallen,npc.body.controls[npc.body.HEAD]]

func _find(key):
	if key is String:
		for item in stage.props.items:
			if str(item.name)==key and not item.fixed: return item
	return null

func receive(data: Variant) -> void:
	if not data is Array or data.size()!=(7 if room.guest else 1) or not data[0] is Array: return
	for row in data[0]:
		if not row is Array or row.size()!=(7 if room.guest else 3) or not row[1] is int: continue
		var item=_find(row[0])
		if not item or item==room.coop.held: continue
		if not room.guest:
			if leases.get(row[0],0)==row[1] and row[1]>0: _apply(item,row[2])
			continue
		if pending.has(row[0]) or leases.has(row[0]) or row[1]!=0: continue
		if not row[3] is bool or not row[4] is int or not row[5] is bool or not row[6] is int: continue
		if not _apply(item,row[2]): continue
		item.net_taken=row[3]
		item.guest_hand=clampi(row[4],-1,1)
		item.occupied=row[5]
		item.z_index=clampi(row[6],-2,2)
	if not room.guest: return
	if not data[1] is PackedFloat32Array or not data[2] is String or not data[3] is String or not data[4] is int or not data[5] is bool or not data[6] is Vector2: return
	if not data[6].is_finite() or not Remote.valid_pose(data[1]): return
	# 网络只写目标，渲染帧补间。姿态跨场切换时直接就位，避免穿越舞台。
	target=data[1]
	if pose.is_empty() or absf(pose[0]-target[0])>320:
		pose=target.duplicate()
		head=data[6]
	previous=pose.duplicate()
	blend=0.0
	npc.action=data[2].left(32)
	npc.reply=data[3].left(160)
	npc.reveal.text=npc.reply
	npc.reveal.count=clampi(data[4],0,npc.reply.length())
	npc.body.fallen=data[5]
	head=data[6]
	npc.modulate.a=lerpf(0.36,1.0,smoothstep(50,190,absf(stage.body.rig.position.x-npc.body.rig.position.x)))
	npc.queue_redraw()

func advance(dt:float) -> void:
	if target.is_empty(): return
	blend=minf(1.0,blend+dt/0.042)
	for i in pose.size():
		if i<48 and i%3==2: pose[i]=lerp_angle(previous[i],target[i],blend)
		else: pose[i]=lerpf(previous[i],target[i],blend)
	Remote.apply_pose(npc.body.rig,pose)
	npc.body.controls[npc.body.HEAD]=Vector2(pose[0]-target[0],pose[1]-target[1])+head
	npc.queue_redraw()

func grab(item,part:int,transfer:=false) -> void:
	if not room.guest or suppress or not item.grips.is_empty() or pending.has(str(item.name)): return
	sequence+=1
	var key:=str(item.name)
	pending[key]=[sequence,part,transfer]
	room._send(["handoff" if transfer else "grab",room.epoch,key,sequence,stage.body.controls[part],part])

func take_from_player(item,part:int) -> void:
	var key:=str(item.name)
	if not item.net_taken or part not in [0,1] or part in stage.props.bindings: return
	if item.distance(stage.body.controls[part])>32: return
	if room.guest:
		grab(item,part,true)
		return
	else:
		if not leases.has(key): return
		room._send(["revoke",room.epoch,key,leases[key],_state(item)])
		leases.erase(key)
	item.net_taken=false
	stage.props._attach(item,part)

func release(item) -> void:
	if not room.guest or suppress: return
	var key:=str(item.name)
	var token:int=leases.get(key,0)
	if pending.has(key): token=pending[key][0]
	if token: room._send(["release",room.epoch,key,token,_state(item)])
	leases.erase(key)
	pending.erase(key)

func push(item,speed:float) -> void:
	room._send(["push",room.epoch,str(item.name),speed,stage.body.controls[stage.body.held]])

func message(p:Array) -> void:
	if p.size()!=(6 if p[0] in ["handoff","grab"] else 5) or p[1]!=room.epoch or stage.menu: return
	var item=_find(p[2])
	if not item or item==room.coop.held: return
	var key:String=p[2]
	if p[0]=="push":
		if not room.guest and p[3] is float and is_finite(p[3]) and p[4] is Vector2 and item.distance(p[4])<36 and stage.props.available(item):
			item.velocity.x=clampf(p[3],-250,250)
		return
	if not p[3] is int or p[3]<=0: return
	if room.guest:
		if p[0]=="revoke" and leases.get(key,0)==p[3]:
			leases.erase(key)
			stage.props.drop(item)
			_apply(item,p[4])
			item.net_taken=true
			return
		var ask=pending.get(key,[])
		if p[0]!="grant" or ask.size()!=3 or ask[0]!=p[3] or not p[4] is bool: return
		pending.erase(key)
		if p[4]:
			leases[key]=p[3]
			if ask[2]:
				if ask[1] in stage.props.bindings or item.distance(stage.body.controls[ask[1]])>40:
					release(item)
					return
				item.net_taken=false
				suppress=true
				stage.props._attach(item,ask[1])
				suppress=false
		else:
			stage.props.drop(item)
			stage.props.clear_offer()
		return
	if p[0]=="handoff":
		var valid:bool=p[4] is Vector2 and p[4].is_finite() and p[5] is int and p[5] in [0,1] and item.distance(p[4])<=32 and not item.grips.is_empty() and not item.occupied and item.guest_hand<0 and not leases.has(key)
		if valid:
			stage.props.drop(item)
			leases[key]=p[3]
			item.net_taken=true
			item.z_index=1
		room._send(["grant",room.epoch,key,p[3],valid])
	elif p[0]=="grab":
		var ok:bool=p[4] is Vector2 and p[4].is_finite() and p[5] is int and p[5] in range(stage.body.controls.size()) and (item.required_hands==1 or p[5]<2) and item.distance(p[4])<=50 and item.grips.is_empty() and not item.net_taken and item.guest_hand<0 and not item.occupied and not stage.props._bearing(item,-1)
		if ok:
			leases[key]=p[3]
			item.net_taken=true
			item.z_index=1
			if stage.props.candidate==item: stage.props.clear_offer()
		room._send(["grant",room.epoch,key,p[3],ok])
	elif p[0]=="release" and leases.get(key,0)==p[3]:
		_apply(item,p[4])
		leases.erase(key)
		item.net_taken=false
		item.resting=false
		item.z_index=0
