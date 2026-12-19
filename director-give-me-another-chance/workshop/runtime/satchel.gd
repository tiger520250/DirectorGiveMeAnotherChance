extends RefCounted
## 包内物品保留作品中的 ID；只有取出来才加入舞台拾取列表。
const Ring=preload("res://props/ring.gd")
var play
var packed:={}
var wearers:={}
var key:=""
var letter
var bag_track
var door_track
var session
var selected_hand:=-1
var guest_open:=""
var requested:=false
var tracks:={}

func select_actor(actor:String) -> void:
	if key!="": tracks[key]=bag_track
	key=wearers.get(actor,"")
	letter=play.items.get(key)
	selected_hand=-1
	if tracks.has(key): bag_track=tracks[key]
	else:
		bag_track=preload("res://workshop/runtime/entry.gd").Track.new()
		bag_track.step=2

func reset(driver) -> void:
	play=driver
	tracks.clear()
	packed.clear()
	wearers.clear()
	key=""
	letter=null
	selected_hand=-1
	guest_open=""
	requested=false
	bag_track=preload("res://workshop/runtime/entry.gd").Track.new()
	bag_track.step=2
	for spec in play.opening.stage.props:
		var actor:String=spec.get("bag","")
		if actor=="" or not play.Opening.grips(spec).is_empty(): continue
		packed[spec.id]=actor
		wearers[actor]=spec.id
		var item=play.items[spec.id]
		item.hide()
		play.stage.props.items.erase(item)
		if actor==play.role:
			key=spec.id
			letter=item

func proposal() -> bool:
	return letter is Ring

func free_hand() -> int:
	var body=play.stage.pointer.body
	for i in [selected_hand,0,1]:
		if i in [0,1] and not body.pinned[i] and not body.carrying[i] and (play.ensemble.manual!="" or not play.stage.props.bindings.has(i)): return i
	return -1

func available() -> bool:
	return packed.has(key) and not play.runner.finished and not play.runner.paused and play.stage.show_run.contact_hand("bag")>=0

func buttons(targets:Dictionary) -> void:
	if available(): targets["workshop_bag"]=Rect2(play.stage.hud.bag_clasp()-Vector2(45,45),Vector2(90,90))

func interact() -> void:
	if not available() or play.stage.detail.visible: return
	selected_hand=play.stage.show_run.contact_hand("bag")
	play.stage.detail.open_entry(play.stage.pointer.body)
	if play.stage.detail.visible: notify("opened")

func notify(status:String) -> void:
	if key=="" or play.runner.finished: return
	if play.replica:
		if status!="completed" and is_instance_valid(session): session._send("bag_input",[key,status,selected_hand])
		return
	play.moments.append({"kind":"bag","role":play.input_role(),"ref":key,"status":status,"act_epoch":play.runner.act_epoch})

func reveal(id:String) -> void:
	if not packed.erase(id): return
	var item=play.items[id]
	item.show()
	if item not in play.stage.props.items: play.stage.props.items.append(item)

func advance_entry(track) -> bool:
	if track!=bag_track or not packed.has(key) or track.step not in [2,3,4]: return false
	if track.step==4:
		var hand:=free_hand()
		if hand<0: return false
		if play.replica:
			if not requested and is_instance_valid(session):
				requested=true
				session._send("bag_input",[key,"completed",hand])
			return false
		if play.ensemble.manual!="":
			if not play.ensemble.hold(letter,play.input_role(),hand,true): return false
			play.moments.append({"kind":"take_prop","role":play.input_role(),"ref":key,"act_epoch":play.runner.act_epoch})
		reveal(key)
		if is_instance_valid(session): session._send("unpack",[key,play.role,hand])
		if play.ensemble.manual=="":
			letter.position=play.stage.body.controls[hand]
			play.stage.props._attach(letter,hand)
	play.stage.sound.cue(["latch","paper","chime" if proposal() else "paper"][track.step-2])
	track.step+=1
	track.progress=0.0
	return true

func receive(msg:Array) -> void:
	if msg.size()!=7 or not msg[4] is String or not msg[6] is int or msg[6] not in [0,1] or play.runner.finished: return
	var id:String=msg[4]
	var hand:int=msg[6]
	if not packed.has(id): return
	if play.replica:
		if msg[3]!="unpack": return
		if msg[5]=="":
			if id==key: requested=false
			return
		if msg[5]!=packed[id]: return
		reveal(id)
		if id==key:
			requested=false
			bag_track.step=5
			bag_track.progress=0.0
			letter.position=play.stage.body.controls[hand]
			if not play.stage.props.bindings.has(hand): play.stage.props._attach(letter,hand,true)
		return
	if msg[3]!="bag_input" or packed[id]!=play.remote_role: return
	var actor=play.ensemble.actors.get(play.remote_role)
	if not actor: return
	match msg[5]:
		"opened":
			var clasp:Vector2=play.stage.hud.local_clasp(actor)
			if guest_open!="" or not play.peer_fresh or actor.controls[hand].distance_to(clasp)>70: return
			guest_open=id
		"cancelled":
			if guest_open!=id: return
			guest_open=""
		"completed":
			var item=play.items[id]
			if guest_open!=id or not play.peer_fresh or not play.ensemble.hold(item,play.remote_role,hand,true):
				session._send("unpack",[id,"",hand])
				return
			guest_open=""
			reveal(id)
			session._send("unpack",[id,play.remote_role,hand])
			play.moments.append({"kind":"take_prop","role":play.remote_role,"ref":id,"act_epoch":session.epoch})
		_: return
	play.moments.append({"kind":"bag","role":play.remote_role,"ref":id,"status":msg[5],"act_epoch":session.epoch})
