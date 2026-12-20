extends Node
## 房主独占事件推进；远端只上传自己的骨架与表情，动作由房主重算。
const Remote=preload("res://lan/remote_actor.gd")
const Schema=preload("res://workshop/core/schema.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const FX:=["applause","sigh","say","light","music"]
var room
var house
var play
var run
var token:String
var sent:=0.0
var seq:=0
var age:=0.0
var last:={}
var targets:={}
var epoch:=-1
var last_event:=""
var cue_sequence:=0
var last_cue:=-1
var partner_age:=0.0
var stopped:=false
var rehearsal:RefCounted
var peer_ready:=false
var costume:=0
const RoleLines=preload("res://workshop/runtime/role_lines.gd")
const Package=preload("res://workshop/core/package.gd")
const Transfer=preload("res://workshop/runtime/opening_transfer.gd")
var handoff:=Transfer.new()
var wardrobe:=PackedByteArray()
var expected_bytes:=0
var expected_hash:=""
var waiting_lines:=false
var props:=preload("res://workshop/runtime/network_props.gd").new()

func start(owner_room) -> void:
	room=owner_room
	var deal=room.exchange
	token=deal.token
	costume=room.stage.skin_index
	var slot:=int(room.guest)
	house=House.instantiate()
	get_tree().root.add_child(house)
	var error:String=house.launch(deal.book,false,"","",{"role":deal.cast[slot],"network":deal.cast[1-slot],"replica":room.guest})
	if error!="":
		house.queue_free()
		house=null
		deal.cancel(error)
		return
	house.closed.connect(_left)
	play=house.play
	play.stage.stage_line.connect(_stage_line)
	# The performance owns a deep copy. Keep only public data in the lobby.
	if room.guest: deal.book=preload("res://workshop/core/prompts.gd").public_copy(deal.book)
	run=play.runner
	if deal.is_rehearsal():
		rehearsal=preload("res://workshop/runtime/network_rehearsal.gd").new()
		rehearsal.attach(house,deal.book,not room.guest)
	run.paused=true
	_epoch()
	if not room.guest:
		run.before_transition=_request_final
		run.act_changed.connect(_new_act)
		run.effect_requested.connect(_effect)
		play.word_performed.connect(_word)
	else: _send("loaded",[])
	process_physics_priority=20

func _left() -> void:
	if not stopped: room.exchange.cancel("本次同台试演已结束" if rehearsal else "本次同台演出已结束")

func _process(dt:float) -> void:
	if rehearsal and not stopped and is_instance_valid(house): rehearsal.refresh(house,dt)

func stop() -> void:
	if stopped: return
	stopped=true
	if rehearsal and run and rehearsal.store(run)!=OK:
		room.stage.say.call_deferred("试演结束，但分支记录未能保存。",4.0)
	set_physics_process(false)
	if is_instance_valid(house) and not house.exiting: house.leave()

func _send(verb:String,fields:Array,reliable:=true) -> void:
	var msg:=["workshop_live",token,run.act_epoch,verb]+fields
	if var_to_bytes(msg).size()<=4096: room._send(msg,reliable)

var sealing:=false
var awaiting_open:=false
var seal_age:=0.0

func _seal() -> void:
	sealing=true
	seal_age=0.0
	run.paused=true
	play.stage.process_mode=PROCESS_MODE_DISABLED

func _request_final(destination:Dictionary) -> bool:
	if run.seconds_left()<=0 and run.show_limit>0 or run.patience==0: return false
	if not destination.inherit.any(func(row):return row.field in ["props","action","face","words"]): return false
	_seal()
	_send("seal",[])
	return true

func send_contact_pose() -> void:
	seq+=1
	_send("pose",_sample_pose(play.role))

func _sample_pose(key:String) -> Array:
	var body=play.ensemble.actors[key]
	return [seq,key,Remote.capture(body.rig,Vector2.ZERO),PackedVector2Array(body.controls),body.kneeling,body.drop,body.danger,body.held,body.fallen,play.stage.skin_index if key==play.role else -1]

func _final_frame(msg:Array) -> void:
	if msg.size()!=15 or not msg[4] is int or msg[4]<=last.get(play.remote_role,-1) or not msg[14] is Array: return
	_pose(msg.slice(0,14))
	if last.get(play.remote_role,-1)!=msg[4]: return
	if not play.copies.receive_final(msg[4],msg[14]):
		room.exchange.cancel("换幕时道具与握持位置不符，请重新同台")
		return
	Remote.apply_pose(play.ensemble.actors[play.remote_role].rig,msg[6])
	run.resume_transition()

func _epoch() -> void:
	if sealing:
		sealing=false
		run.paused=false
		play.stage.process_mode=PROCESS_MODE_INHERIT
	epoch=run.act_epoch
	props.reset(self)
	play.lift.session=self
	play.copies.reset(self)
	play.reading.reset(self)
	play.entry.session=self
	play.satchel.session=self
	play.preferred_skin=costume
	play.stage.skin_index=play.Wardrobe.resolve(play.opening.stage.actors,play.role,costume)
	play.stage.body.rig.skin=play.stage.SKINS[play.stage.skin_index]
	play.received_prompt=""
	play.received_progress=Vector2i.ZERO
	last.clear()
	targets.clear()
	play.peer_fresh=false
	last_event=""
	play.pose_card.received=""
	play.entry.challenges.received_face=""
	last_cue=-1
	partner_age=0.0
	age=0

# Do not spend the next scene's clock while either player is still loading.
func _hold_opening() -> void:
	awaiting_open=true
	seal_age=0.0
	run.paused=true
	play.stage.process_mode=PROCESS_MODE_DISABLED

func _start_opening() -> void:
	awaiting_open=false
	age=0.0
	run.paused=false
	play.stage.process_mode=PROCESS_MODE_INHERIT

func _new_act(id:String) -> void:
	_epoch()
	_hold_opening()
	var state:PackedByteArray=play.peer_opening
	play.peer_opening=PackedByteArray()
	if state.is_empty() or state.size()>Package.MAX_BYTES:
		room.exchange.cancel("无法传递本幕开场，请检查接续设置")
		return
	for offset in range(0,state.size(),Transfer.CHUNK):
		_send("opening_part",[offset,state.slice(offset,offset+Transfer.CHUNK)])
	_send("act",[id,run.event_id,state.get_string_from_utf8().sha256_text()])
	var content:=RoleLines.encode(play.book,play.remote_role,id)
	if content.is_empty(): return
	_send("cast_lines",[play.remote_role,content.size(),content.get_string_from_utf8().sha256_text()])
	for offset in range(0,content.size(),3072):
		_send("cast_chunk",[offset,content.slice(offset,offset+3072)])

func _receive_lines(msg:Array) -> void:
	if not room.guest or not waiting_lines: return
	if msg[3]=="cast_lines":
		if expected_bytes!=0 or msg.size()!=7 or msg[4]!=play.role or not msg[5] is int or msg[5]<=0 or msg[5]>Package.MAX_BYTES or not msg[6] is String or msg[6].length()!=64:
			room.exchange.cancel("换角台词资料无效")
			return
		expected_bytes=msg[5]
		expected_hash=msg[6]
		return
	if expected_bytes==0 or msg.size()!=6 or not msg[4] is int or msg[4]!=wardrobe.size() or not msg[5] is PackedByteArray or msg[5].size()!=mini(3072,expected_bytes-wardrobe.size()):
		room.exchange.cancel("换角台词传输中断")
		return
	wardrobe.append_array(msg[5])
	if wardrobe.size()!=expected_bytes: return
	var restored:Dictionary={}
	if wardrobe.get_string_from_utf8().sha256_text()==expected_hash:
		restored=RoleLines.restore(play.book,play.role,wardrobe,room.exchange.digest,run.act_id)
	if restored.is_empty():
		room.exchange.cancel("新角色台词校验失败")
		return
	play.book.assets=restored.assets
	play.refresh_lines()
	waiting_lines=false
	wardrobe.clear()
	_send("act_ready",[])

func _stage_line(text:String,quick:bool) -> void:
	if not stopped and not awaiting_open: _send("stage_line",[text,quick])

func _word(key:String,text:String) -> void:
	_send("cast_word",[key,text])

func _effect(row:Dictionary) -> void:
	if row.kind not in FX: return
	var args := [row.kind,row.get("value","")]
	if row.kind=="say" and row.get("role","")!="": args.append(row.role)
	_send("fx",args)

func _state() -> void:
	var note:String="" if run.finished else play.actor_note(play._events.get(run.event_id,{}),play.remote_role)
	var target:String="" if run.finished else run.directions(play.remote_role).get("action",{}).get("id","")
	# 同一事件也会切换顺序步骤；提示、动作和进度必须按同一序号生效。
	cue_sequence+=1
	var packet:=[run.event_id,run.elapsed,run.active_events(),run.finished,run.result,note,run.personal_progress(play.remote_role),run.winners,cue_sequence,target,play.report_lines,run.patience,run.total_elapsed,run.time_up]
	var face_id:String=play.entry.challenges.face_for(play.remote_role)
	if face_id!="": packet.append(face_id)
	_send("cue",packet)
	last_event=run.event_id+str(run.finished)

func _physics_process(dt:float) -> void:
	if stopped or not is_instance_valid(house) or not run: return
	if sealing or awaiting_open:
		seal_age+=dt
		if seal_age>8: room.exchange.cancel("同伴未能准备好下一幕，请重新同台" if awaiting_open else "换幕时未能收到同伴的状态，请重新同台")
		return
	age+=dt
	if age>12:
		room.exchange.cancel("同伴失去连接，演出已结束")
		return
	if not peer_ready: return
	partner_age+=dt
	if partner_age>0.3:
		play.peer_fresh=false
		play.peer_pose_current=false
	for key in targets:
		var body=play.ensemble.actors.get(key)
		if not body: continue
		var sample:=Remote.capture(body.rig,Vector2.ZERO)
		var goal:PackedFloat32Array=targets[key]
		var k:=1.0-exp(-36.0*dt)
		for i in sample.size():
			sample[i]=lerp_angle(sample[i],goal[i],k) if i<48 and i%3==2 else lerpf(sample[i],goal[i],k)
		Remote.apply_pose(body.rig,sample)
	if not room.guest and last_event!=run.event_id+str(run.finished): _state()
	sent-=dt
	play.race_view.send_camera(self,sent<=0)
	if sent>0: return
	sent=maxf(0.0,sent+0.04)
	seq+=1
	props.tick()
	play.lift.tick()
	play.copies.tick()
	play.reading.tick()
	if seq%5==0:
		if not room.guest: _state()
		else: _send("pulse",[],false)
	for key in play.ensemble.actors:
		if key==play.remote_role or room.guest and key!=play.role: continue
		_send("pose",_sample_pose(key),false)
	if room.guest:
		for moment in play.moments:
			if moment.kind=="aside": _send("utterance",[run.event_id,moment.tokens])
			elif moment.kind=="detail": props.send_detail(moment)
			elif moment.kind=="noise": _send("noise",[run.event_id])
		play.moments.clear()

func receive(msg:Array) -> void:
	if stopped or not run or msg.size()<4 or msg[1]!=token or not msg[2] is int or not msg[3] is String: return
	var kind:String=msg[3]
	if kind=="opening_part" and room.guest and msg[2]==epoch+1:
		if msg.size()!=6 or not handoff.append(msg[4],msg[5]): room.exchange.cancel("开场资料不完整，请重新同台")
		return
	if kind=="act" and room.guest and msg[2]==epoch+1 and msg.size()==7:
		var act:=Schema.find(play.book.acts,msg[4]) if msg[4] is String else {}
		if act.is_empty() or not msg[5] is String or Schema.find(act.events,msg[5]).is_empty(): return
		var role_id:=preload("res://workshop/core/casting.gd").on_stage(act,play.seat)
		var opening:=handoff.take(msg[6],play.book,act,role_id)
		if opening.is_empty():
			room.exchange.cancel("开场资料校验失败，请重新同台")
			return
		run.entering_from_act=run.act_id!=msg[4]
		run.act_id=msg[4]
		run.event_id=msg[5]
		run.act_epoch=msg[2]
		run.remote_events=[msg[5]]
		run.elapsed=0.0
		play._open(msg[4],opening)
		_epoch()
		_hold_opening()
		wardrobe.clear()
		expected_bytes=0
		expected_hash=""
		waiting_lines=not RoleLines.rows(play.book,play.role,run.act_id).is_empty()
		if not waiting_lines: _send("act_ready",[])
		return
	if msg[2]!=epoch: return
	if kind=="stage_line":
		if not peer_ready or awaiting_open or msg.size()!=6 or not msg[4] is String or not msg[5] is bool: return
		if msg[4].length()>80 or (msg[5] and not play.stage.speech_cards.valid(msg[4])): return
		play.stage.speech_cards.put(play.ensemble.actors.get(play.remote_role),msg[4],play.stage.time)
		return
	if kind in ["act_ready","act_begin"]:
		if not awaiting_open or msg.size()!=4 or waiting_lines: return
		if not room.guest and kind=="act_ready":
			_start_opening()
			_send("act_begin",[])
			_state()
		elif room.guest and kind=="act_begin": _start_opening()
		return
	if sealing:
		if not room.guest and kind=="final_frame": _final_frame(msg)
		return
	if awaiting_open and kind not in ["cast_lines","cast_chunk","fx","cast_word"]: return
	if kind=="seal":
		if room.guest and peer_ready and not run.finished and msg.size()==4:
			_seal()
			seq+=1
			_send("final_frame",_sample_pose(play.role)+[play.copies.final_grips()])
		return
	if play.race_start.waiting and kind in ["line","door_input","bag_input","lift_request","grasp","release","wrist"]: return
	match kind:
		"cast_lines","cast_chunk": _receive_lines(msg)
		"bag_input","unpack":
			if peer_ready: play.satchel.receive(msg)
		"race_camera":
			if peer_ready and play.finish_line.visible and not run.finished and msg.size()==7 and msg[4] is int and msg[5] is float and msg[6] is Array: play.race_view.receive(msg[4],msg[5],msg[6])
		"count_in":
			if peer_ready and room.guest and not run.finished and msg.size()==5 and msg[4] is int: play.race_start.receive(msg[4])
		"crossed":
			if room.guest and peer_ready and not run.finished and msg.size()==6 and msg[4] is String and msg[5] is float:
				play.finish_line.receive(msg[4],msg[5])
		"challenge_step":
			if not room.guest or not peer_ready or run.finished or msg.size()!=7 or not msg[4] is String or not msg[5] is String or not msg[6] is int: return
			play.entry.challenges.advance_step(msg[4],msg[5],msg[6])
		"challenge_pass":
			if not room.guest or not peer_ready or run.finished or msg.size()!=6 or not msg[4] is String or not msg[5] is String: return
			play.entry.challenges.grant(msg[4],msg[5])
		"door_input","door_result":
			if peer_ready: play.entry.receive(msg)
		"prop_detail":
			if peer_ready and not room.guest and not run.finished and not play.race_start.waiting: props.receive_detail(msg)
		"reading_result":
			if peer_ready and not room.guest and not run.finished: play.reading.receive_result(msg)
		"page":
			if peer_ready and not run.finished: play.reading.receive(msg)
		"personal":
			if peer_ready: play.copies.receive(msg)
		"lift_request","lift":
			if peer_ready: play.lift.receive(msg)
		"grasp","object","release","wrist":
			if peer_ready: props.receive(msg)
		"loaded":
			if room.guest or peer_ready: return
			peer_ready=true
			run.paused=false
			_send("begin",[])
			_state()
		"begin":
			if not room.guest or peer_ready: return
			peer_ready=true
			run.paused=false
		"pose":
			if peer_ready: _pose(msg)
		"cue":
			if not room.guest or not peer_ready or run.finished or msg.size() not in [18,19]: return
			if msg.size()==19 and (not msg[18] is String or play._checks.get(msg[18],{}).get("kind")!="face"): return
			if not msg[16] is float or not is_finite(msg[16]) or msg[16]<run.total_elapsed or not msg[17] is bool: return
			if run.show_limit>0 and msg[16]>run.show_limit: return
			if msg[17] and (not msg[7] is bool or msg[7]!=true or msg[8]!="fail" or run.show_limit<=0 or msg[16]!=run.show_limit): return
			if not msg[15] is float or not is_finite(msg[15]) or (msg[15]!=-1 and (msg[15]<0 or msg[15]>100)): return
			if not msg[7] is bool or not msg[14] is Array or msg[14].size()>7 or (not msg[7] and not msg[14].is_empty()): return
			for row in msg[14]:
				if not row is String or row.length()>32 or row.contains("\n"): return
			if not msg[12] is int or msg[12]<=last_cue or not msg[13] is String: return
			if msg[13]!="" and play._checks.get(msg[13],{}).get("kind")!="action": return
			if not msg[10] is Vector2i or msg[10].x<0 or msg[10].y<msg[10].x or not msg[9] is String or msg[9].length()>play.Prompts.LIMIT or not msg[4] is String or Schema.find(play.act.events,msg[4]).is_empty(): return
			if not msg[5] is float or not is_finite(msg[5]) or not msg[6] is Array or not msg[8] is String: return
			for id in msg[6]:
				if not id is String or not play._events.has(id): return
			if not msg[11] is Array or (not msg[11].is_empty() and (not msg[7] or msg[8]!="end")): return
			for id in msg[11]:
				if not id is String or Schema.find(play.book.roles,id).get("control")!="player" or msg[11].count(id)!=1: return
			last_cue=msg[12]
			play.report_lines=msg[14].duplicate()
			play.pose_card.received="" if msg[7] else msg[13]
			play.entry.challenges.received_face=msg[18] if not msg[7] and msg.size()==19 else ""
			play.received_progress=msg[10]
			play.received_prompt=msg[9]
			run.event_id=msg[4]
			run.elapsed=msg[5]
			run.patience=msg[15]
			run.total_elapsed=msg[16]
			run.time_up=msg[17]
			run.remote_events=msg[6]
			if msg[7] and not run.finished: run._finish(msg[8],msg[11])
		"cast_word":
			if not room.guest or not peer_ready or run.finished or msg.size()!=6: return
			if not msg[4] is String or msg[4] not in play.understudy.slots or not play.ensemble.actors.has(msg[4]): return
			if not msg[5] is String or msg[5].length()>play.Lines.MAX_LENGTH: return
			play.perform_word(msg[4],msg[5])
		"fx":
			if not room.guest or msg.size() not in [6,7] or msg[4] not in FX or not msg[5] is String: return
			if msg.size()==7 and (msg[4]!="say" or not msg[6] is String or not play.ensemble.actors.has(msg[6])): return
			play._effect({"kind":msg[4],"value":msg[5],"role":msg[6] if msg.size()==7 else ""})
		"noise","utterance":
			if room.guest or not peer_ready or run.finished or play.race_start.waiting or msg.size()<5 or msg[4]!=run.event_id: return
			if kind=="noise":
				if msg.size()!=5: return
				play.accept_noise(play.remote_role)
			else:
				if msg.size()!=6 or not msg[5] is Array: return
				var words:Array=msg[5]
				if words.is_empty() or words.size()>play.Lines.MAX_WORDS: return
				for word in words:
					if not word is String or word.is_empty() or word.length()>6 or play.Lines.split(word)!=[word]: return
				if "".join(words).length()>play.Lines.MAX_LENGTH: return
				play.accept_utterance(play.remote_role,words,play.partner_clues)
		"pulse": pass
		_: return
	age=0

func _pose(msg:Array) -> void:
	if msg.size()!=14 or not msg[13] is int or msg[13] < -1 or msg[13]>=play.stage.SKINS.size() or not msg[4] is int or not msg[5] is String: return
	var key:String=msg[5]
	if key==play.role or (not room.guest and key!=play.remote_role) or not play.ensemble.puppets.has(key) or msg[4]<=last.get(key,-1): return
	if not msg[6] is PackedFloat32Array or not Remote.valid_pose(msg[6]) or not msg[7] is PackedVector2Array or msg[7].size()!=11: return
	if not msg[8] is int or msg[8] not in [-1,0,1] or not msg[9] is float or not msg[10] is float or not msg[11] is int or not msg[12] is bool: return
	if not is_finite(msg[9]) or not is_finite(msg[10]) or msg[11]< -1 or msg[11]>10: return
	for pt in msg[7]:
		if not pt.is_finite() or pt.length()>16000: return
	var body=play.ensemble.actors[key]
	if key==play.remote_role and msg[13]>=0:
		var actual:int=play.Wardrobe.resolve(play.opening.stage.actors,key,msg[13])
		if body.rig.skin!=play.stage.SKINS[actual]: body.rig.skin=play.stage.SKINS[actual]
	if not targets.has(key): Remote.apply_pose(body.rig,msg[6])
	targets[key]=msg[6]
	last[key]=msg[4]
	for i in 11: body.controls[i]=msg[7][i]
	for i in 2: body.feet[i]=body.controls[i+2]
	body.kneeling=msg[8]
	body.drop=msg[9]
	body.danger=msg[10]
	body.held=msg[11]
	body._read_contacts()
	body._weigh_pose()
	if key==play.remote_role:
		partner_age=0.0
		play.peer_pose_current=true
		play.peer_fresh=not msg[12]
