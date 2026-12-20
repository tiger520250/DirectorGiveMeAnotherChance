extends Node
## The same physical stage drives a rehearsal and a public performance.
const Casting=preload("res://workshop/core/casting.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Opening = preload("res://workshop/core/opening.gd")
const Runner = preload("res://workshop/runtime/runner.gd")
const Catalog = preload("res://workshop/assets/catalog.gd")
const Scorer = preload("res://workshop/assets/scorer.gd")
const Prop = preload("res://props/prop.gd")
signal concluded(result: String)
signal leave_requested
signal word_performed(key:String,text:String)
var stage
var race_view:=preload("res://workshop/runtime/race_view.gd").new()
var long_stage:=false
var scenery:Node2D
var original_limits:=Vector2.ZERO

var directed_props:=preload("res://workshop/runtime/preview_props.gd").new(self)

func direct_actor(key:String) -> bool:
	if not preview or not runner.paused or runner.finished or replica or remote_role!="": return false
	if stage.detail.visible or not ensemble.actors.has(key): return false
	var target=ensemble.actors[key]
	if not target.visible: return false
	stage.pointer.bind_performer(target,not ensemble.performances.has(input_role()))
	stage.props.clear_offer()
	understudy.yield_control(self,key)
	ensemble.direct(key if key!=role else "")
	satchel.select_actor(key)
	understudy.props.refresh_view(self)
	directed_props.cue_details()
	runner.assisted=true
	follow_performer(ensemble.manual)
	return true

var followed:=""
func follow_performer(id:String) -> void:
	if not preview: return
	followed=id if ensemble.actors.has(id) else ""
	if long_stage:
		stage._scroll_to(camera_goal(stage.body.rig.position.x))
		for npc in ensemble.drivers.values(): npc.position.x=stage.body.position.x

func camera_goal(x:float) -> float:
	if preview and followed!="" and ensemble.actors.has(followed):
		x=ensemble.actors[followed].rig.position.x
	if race_view.watching and race_view.scroll_x>=0: return race_view.scroll_x
	return clampf(x-705.0,0.0,stage.body.extension_right)

func _set_span(layout:Dictionary) -> void:
	long_stage=layout.get("pages",1)>1
	stage.body.extension_left=0.0 if long_stage else original_limits.x
	stage.body.extension_right=preload("res://workshop/core/stage_span.gd").width(layout)-1504.0 if long_stage else original_limits.y

const PoseBridge = preload("res://workshop/runtime/pose_bridge.gd")
var lift:=preload("res://workshop/runtime/shared_lift.gd").new()
var understudy:=preload("res://workshop/runtime/understudy.gd").new()
var ensemble := preload("res://workshop/runtime/cast.gd").new()
var runner: Runner
var book: Dictionary
var role := ""
var remote_role := ""
const Wardrobe=preload("res://workshop/core/wardrobe.gd")
var preferred_skin:=-1
var seat := ""
var remote_seat := ""
var replica := false
var peer_fresh := false
# 跌倒限制部分交互，但实际位置仍能用于判定冲线。
var peer_pose_current:=false
const Prompts=preload("res://workshop/core/prompts.gd")
var satchel:=preload("res://workshop/runtime/satchel.gd").new()
var entry:=preload("res://workshop/runtime/entry.gd").new()
var report_lines:Array=[]
var received_prompt:=""
var received_progress:=Vector2i.ZERO
var act := {}
var opening := {}
var peer_opening:=PackedByteArray()
var prop_manager := preload("res://props/runtime/prop_manager.gd").new()
var items := prop_manager.physical
var personal := prop_manager.personal
var copies:=preload("res://workshop/runtime/personal_props.gd").new()
var race_start:=preload("res://workshop/runtime/race_start.gd").new()
var finish_line:=preload("res://workshop/runtime/finish_line.gd").new()
var slip_clearance:=0.0
var pose_card:=preload("res://workshop/runtime/pose_card.gd").new()
var scores := {}
const LetterProp = preload("res://props/letter.gd")
const MouthPanel = preload("res://theatre/mouth_view.gd")
const Lines = preload("res://workshop/core/lines.gd")
var clues := {}
var partner_clues := {}
var reading := preload("res://workshop/runtime/network_reading.gd").new()
var _clue_index := {}
var _lines := []
var moments := []
var preview := false
var caption_source := ""
# 本地戏单开演使用剧场自己的控件，联机和编辑器由各自的宿主管理。
var formal := false
const Bow = preload("res://theatre/curtain_call.gd")
signal formal_command(key: String)
var controls: Control
var inspector: Control
var _retry := false
var _checks := {}
var _story_checks:={}
var _events := {}

func over_tools(point: Vector2) -> bool:
	for tool in [controls,inspector]:
		if is_instance_valid(tool) and tool.is_visible_in_tree() and tool.get_global_rect().has_point(point): return true
	return false

func begin(source: Dictionary, testing := false, start_act := "", start_event := "", player := "") -> String:
	var error := Schema.structure(source)
	if error != "": return error
	if runner != null: return "已有演出正在进行"
	book = source.duplicate(true)
	role = player
	if not testing and remote_role=="":
		var choices:=Casting.solo(book)
		if choices.is_empty(): return "请按剧本的真人要求在局域网开演"
		if role=="": role=choices.keys()[0]
		if not choices.has(role): return "请选择允许单人出演的角色"
	if role == "":
		for cast in book.roles:
			if cast.control == "player":
				role = cast.id
				break
	if role == "": return "请至少安排一名玩家演员"
	seat=role
	remote_seat=remote_role
	Casting.seat_competitors(book,role,remote_role)
	for asset in book.assets:
		if asset.kind!="line": continue
		var issue := Lines.issue(asset.data)
		if issue!="": return asset.name+"："+issue
		for rule in asset.data.get("locks",{}).values(): _watch_clue(rule.letter,rule.clue)
	for part in book.acts:
		for gate in part.opening.get("gates",[]):
			for goal_id in preload("res://workshop/core/challenge_gates.gd").refs(gate):
				var asset:=Schema.find(book.assets,goal_id)
				var problem:=preload("res://workshop/core/challenge_gates.gd").asset_issue(asset)
				if problem!="": return gate.name+"："+problem
				if asset.kind!="line":
					var data:=Catalog.expand(asset)
					problem=Scorer.validate(asset.kind,data)
					if problem!="" or (asset.kind=="action" and not data.has("points")): return gate.name+"：动作或表情素材无效"
					_checks[asset.id]=asset
		var issues := Opening.issues(part.opening)
		if not issues.is_empty(): return part.name+"："+"；".join(issues)
		for cue in part.events: _events[cue.id] = cue
		for source_scope in [part]+part.events:
			for route in source_scope.get("routes",source_scope.get("rules",[])): _bind(route.when)
	for route in book.rules: _bind(route.when)
	var start := Schema.find(book.acts,start_act if start_act!="" else book.entry)
	if start.is_empty() or Schema.find(start.events,start_event if start_event!="" else start.entry).is_empty(): return "找不到开场事件，请检查幕和事件入口"
	stage = get_parent()
	if preferred_skin<0: preferred_skin=stage.skin_index
	preview = testing
	process_physics_priority = 30
	stage._rehearse()
	original_limits=Vector2(stage.body.extension_left,stage.body.extension_right)
	stage.workshop_run = self
	stage.tasks.enabled = false
	stage.get_node("Training").hide()
	stage.partner.process_mode = Node.PROCESS_MODE_DISABLED
	stage.partner.hide()
	stage.props.private_stage = true
	stage.props.picked_up.connect(_taken)
	stage.body.stumbled.connect(_fell)
	Scorer.watch(stage.body)
	runner = Runner.new(testing)
	runner.act_changed.connect(_open)
	if not preview and not replica and remote_seat=="":
		runner.before_transition = _lower_curtain
	runner.effect_requested.connect(_effect)
	runner.ended.connect(_end)
	runner.start(Prompts.public_copy(book) if replica else book,start_act,start_event)
	return ""

func _bind(condition: Dictionary) -> void:
	for child in condition.get("children",[]): _bind(child)
	if condition.kind=="read" and condition.get("value","")!="": _watch_clue(condition.get("ref",""),condition.value)
	if condition.kind not in ["action","face"]: return
	var asset := Schema.find(book.assets,condition.get("ref",""))
	if asset.is_empty() or asset.kind != condition.kind: return
	_checks[asset.id] = asset
	_story_checks[asset.id]=true
	if not condition.has("seconds"): condition.seconds = Catalog.expand(asset).get("seconds",0)

func _capture() -> Dictionary:
	if act.is_empty(): return {}
	var previous := {"actors":[],"props":[],"private_items":understudy.props.capture(self)}
	previous.private_items[role]=[]
	if remote_role!="": previous.private_items[remote_role]=copies.held_by_peer()
	for key in ensemble.actors:
		previous.actors.append({"role":key,"action":Catalog.capture("action",ensemble.actors[key]),"face":Catalog.face_data(ensemble.actors[key].rig.expression),"words":clues.duplicate(true) if key==role else (partner_clues.duplicate(true) if key==remote_role else understudy.voice.memories.get(key,{}).duplicate(true))})
	for entry in opening.stage.props:
		if not items.has(entry.id): continue
		var item: Prop = items[entry.id]
		if not item.lifted() and not ensemble.holders.has(item): continue
		var record := Opening.default_item(entry.kind,entry.id,item.position.x)
		if personal.has(entry.id): record.personal=true
		var points := item.grip.snapshot(role, ensemble.owner(item))
		if points.size() == item.required_hands:
			Opening._set_grips(record,points)
			if personal.has(entry.id): previous.private_items[role].append(record)
			else: previous.props.append(record)
	return previous

func _clear_items() -> void:
	prop_manager.clear(stage.props)

func refresh_lines() -> void:
	_lines.clear()
	var events:={}
	for cue in act.get("events",[]): events[cue.id]=true
	for asset in book.assets:
		if asset.kind=="line" and Lines.allows(asset.data,role):
			var scope:Array=asset.data.get("events",[])
			if not scope.is_empty() and not scope.any(func(id):return events.has(id)): continue
			_lines.append(asset)
			for rule in asset.data.get("locks",{}).values(): _watch_clue(rule.letter,rule.clue)

func _open(key: String, received:Dictionary={}) -> void:
	race_view.reset(self)
	stage.speech_cards.messages.clear()
	report_lines.clear()
	var next := Schema.find(book.acts,key)
	if replica and not received.is_empty():
		opening=received
	elif not _retry:
		var previous:Dictionary=_capture() if runner.entering_from_act else {}
		if not replica and remote_seat!="" and runner.entering_from_act:
			var receiver:=Casting.on_stage(next,remote_seat)
			var guest:=Opening.resolve_for(next,previous,receiver)
			peer_opening=preload("res://workshop/runtime/opening_transfer.gd").encode(guest,receiver)
		opening=Opening.resolve_for(next,previous,Casting.on_stage(next,seat))
		if not replica: opening.private_items=understudy.props.plan(next,previous)
	_retry = false
	role=Casting.on_stage(next,seat)
	remote_role=Casting.on_stage(next,remote_seat)
	if replica and not act.is_empty():
		book.assets=Prompts.public_copy(book).assets
	act = next
	stage.curtain_call = null
	refresh_lines()
	stage.detail.close()
	if ensemble.manual!="":
		stage.pointer.bind_performer(stage.body)
		followed=""
	stage.pointer.cancel()
	stage.pointer.reset_selection()
	stage.say("",0)
	copies.clear()
	personal.clear()
	lift.clear()
	ensemble.clear()
	_clear_items()
	moments.clear()
	pose_card.reset()
	scores.clear()
	prop_manager.populate(stage.props, opening.stage.props)
	var actor := Opening._actors(opening.stage).get(role,{}) as Dictionary
	stage.skin_index=Wardrobe.resolve(opening.stage.actors,role,preferred_skin)
	stage.body.rig.skin=stage.SKINS[stage.skin_index]
	stage.body.visible = not actor.is_empty()
	stage.body.set_physics_process(stage.body.visible)
	stage.body.reading_memory.clear()
	_set_span(opening.stage)
	if not is_instance_valid(scenery): scenery=preload("res://workshop/core/scenery.gd").new()
	scenery.install(stage,opening.stage,Schema.find(act.scenes,_events.get(runner.event_id,{}).get("scene","")))
	# 工坊只使用作者放置的地形，不继承排练室左侧台阶。
	stage.props.flat_course=true
	stage.body.base_terrain=stage.props.base_height
	stage.get_node("Risers").hide()
	stage.body.reset_pose(actor.get("x",752.0))
	entry.reset(self)
	peer_pose_current=false
	finish_line.reset(self)
	race_start.reset(self)
	satchel.reset(self)
	stage._scroll_to(stage._camera_goal(stage.body.rig.position.x))
	ensemble.populate(stage,role,opening.stage.actors)
	if followed!="": follow_performer(followed)
	understudy.props.restore_view()
	understudy.reset(self)
	ensemble.puppets.clear()
	for actor_id in ensemble.drivers:
		if replica or actor_id==remote_role:
			ensemble.puppets[actor_id]=true
			ensemble.actors[actor_id].set_physics_process(false)
	for entry in opening.stage.actors:
		if entry.role!=role and entry.get("skin","")!="":
			ensemble.actors[entry.role].rig.skin=stage.SKINS[Wardrobe.resolve(opening.stage.actors,entry.role,0)]
		var pose = entry.get("action","")
		if pose is String and pose!="": pose=Catalog.expand(Schema.find(book.assets,pose))
		if pose is Dictionary:
			var problem:=PoseBridge.apply(ensemble.actors[entry.role],pose,entry.x)
			if problem!="": opening.warnings.append("开场姿势："+problem)
			else: ensemble.posed[entry.role]=true
		var face = entry.get("face","")
		if face is String and face != "": face = Catalog.expand(Schema.find(book.assets,face)).get("face",{})
		if face is Dictionary and not face.is_empty(): _restore_face(face,ensemble.actors[entry.role])
	self.entry.constrain()
	clues = actor.get("words",{}).duplicate(true)
	partner_clues = Opening._actors(opening.stage).get(remote_role,{}).get("words",{}).duplicate(true)
	lift.reset(self)
	for entry in opening.stage.props:
		if not items.has(entry.id): continue
		if lift.groups.has(items[entry.id]):
			lift.restore(items[entry.id],Opening.grips(entry))
			continue
		var slots := []
		for point in Opening.grips(entry):
			if point.role == role: slots.append(int(point.hand))
			elif not personal.has(entry.id): ensemble.hold(items[entry.id],point.role,int(point.hand),true)
		if slots.size()==items[entry.id].required_hands: stage.props.restore_grips(items[entry.id],slots)
	understudy.props.populate(self)
	directed_props.reset_cues()
	_light(opening.stage.get("light","warm"))
	stage.sound.music("score" if formal else "practice")

func _restore_face(data: Dictionary, actor) -> void:
	var face = Catalog.face_rule(data)
	var pose = actor.rig.expression
	for i in 2:
		pose.brows[i] = face.brows[i]
		pose.gaze[i] = face.pupils[i]
		pose.upper[i] = face.lids[i].x
		pose.lower[i] = face.lids[i].y
		pose.corners[i] = face.mouth[i*2]
	pose.lip_mid = face.mouth[1]
	pose.jaw = face.jaw
	pose.notify_animated()

func retry() -> void:
	_retry = true
	runner.retry_act()

func _taken(item: Prop, _slot: int) -> void:
	var key := item.placement_id
	if items.get(key) != item: return
	copies.taken(key)
	moments.append({"kind":"take_prop","role":role,"ref":key})

func _fell() -> void:
	if runner.finished: return
	moments.append({"kind":"fall","role":role})

func _watch_clue(key: String, clue: String) -> void:
	if not _clue_index.has(key): _clue_index[key]={}
	_clue_index[key][clue]=true

func observe_letter(item: Prop, seen: Array, remote := false) -> void:
	observe_for(remote_role if remote else role,item,seen)

func observe_for(actor_id:String,item:Prop,seen:Array) -> void:
	var key := directed_props.item_id(item)
	if key=="" or not ensemble.actors.has(actor_id): return
	var memory:Dictionary=clues if actor_id==role else partner_clues if actor_id==remote_role else understudy.voice.memories.get(actor_id,{})
	if not memory.has(key): memory[key]={}
	for clue in _clue_index.get(key,{}):
		if not memory[key].has(clue) and Lines.exposed(item,seen,clue):
			memory[key][clue]=true
			moments.append({"kind":"read","role":actor_id,"ref":key,"value":clue,"status":"revealed","act_epoch":runner.act_epoch})

func detail_event(item: Prop, status: String) -> void:
	var key := directed_props.item_id(item)
	if key=="": return
	if item is LetterProp and ensemble.manual=="":
		reading.local_event(key,status)
		if status!="opened":
			for reader in understudy.reader.readers.keys():
				if status=="completed": understudy.reader.advance(self,reader,runner.directions(reader).get("read",{}),0.0)
				understudy.reader.leave(reader)
	moments.append({"kind":"detail","role":input_role(),"ref":key,"status":status,"act_epoch":runner.act_epoch})
	if status=="completed" and item is LetterProp:
		moments.append({"kind":"read","role":input_role(),"ref":key,"status":"completed","act_epoch":runner.act_epoch})

func _enabled_line(data: Dictionary) -> bool:
	if data.get("events",[]).is_empty(): return true
	for id in runner.active_events():
		if id in data.events: return true
	return false

const FREE_LINES := ["我 来 了","请 等 我","好"]

func input_role() -> String:
	return ensemble.manual if ensemble.manual!="" else role

func input_memory() -> Dictionary:
	return clues if ensemble.manual=="" else understudy.voice.memories.get(ensemble.manual,{})

func prepare_speech(line) -> void:
	var available := []
	if ensemble.manual!="":
		for asset in book.assets:
			if asset.kind=="line" and Lines.allows(asset.data,ensemble.manual) and _enabled_line(asset.data): available.append(asset.data)
		if available.is_empty(): line.build(FREE_LINES,true)
		else: line.use_script(available,input_memory())
		return
	for asset in _lines:
		if _enabled_line(asset.data): available.append(asset.data)
	if available.is_empty(): line.build(FREE_LINES,true)
	else: line.use_script(available,clues)

func spoken(text: String) -> void:
	var mouth = stage.detail.view
	if not mouth or not mouth is MouthPanel: return
	var line = mouth.line
	if not mouth.closing or line.words.is_empty() or line.spoken!=line.words.size() or text!="".join(line.words): return
	if line.ends_here(): accept_utterance(input_role(),Array(line.words),input_memory())

func accept_noise(actor_id:String) -> void:
	if race_start.waiting or runner.finished or runner.paused: return
	moments.append({"kind":"noise","role":actor_id,"spoken":true,"act_epoch":runner.act_epoch})

# 房主从当前可说的词重算有效句和全部匹配，客机不指定结果。
func accept_utterance(actor_id:String,tokens:Array,memory:Dictionary) -> void:
	if race_start.waiting or runner.finished or runner.paused or tokens.is_empty(): return
	var refs:=[]
	var available:=false
	var valid:=false
	for asset in book.assets:
		if asset.kind!="line" or not Lines.allows(asset.data,actor_id) or not _enabled_line(asset.data): continue
		available=true
		if not Lines.options([asset.data],tokens,memory).terminal: continue
		valid=true
		if Lines.heard(asset.data,tokens,memory): refs.append(asset.id)
	if not available: valid=" ".join(tokens) in FREE_LINES
	if not valid: return
	for ref in refs:
		moments.append({"kind":"voice","role":actor_id,"ref":ref,"spoken":true,"tokens":tokens.duplicate(),"value":"".join(tokens),"act_epoch":runner.act_epoch})
	moments.append({"kind":"aside","role":actor_id,"spoken":true,"refs":refs,"tokens":tokens.duplicate(),"act_epoch":runner.act_epoch})

func accept_line(actor_id:String,ref:String,line,memory:Dictionary) -> void:
	if race_start.waiting: return
	if not line.ends_here() or line.words.is_empty() or runner.finished: return
	var asset:=Schema.find(book.assets,ref)
	if asset.get("kind")!="line" or asset.data not in line.sources: return
	if not _enabled_line(asset.data) or not Lines.allows(asset.data,actor_id): return
	if Lines.heard(asset.data,line.words,memory):
		moments.append({"kind":"voice","role":actor_id,"ref":ref,"spoken":true,"tokens":Array(line.words).duplicate(),"value":"".join(line.words),"act_epoch":runner.act_epoch})

func perform_word(actor_id:String,text:String) -> void:
	var label:String=Schema.find(book.roles,actor_id).get("name",actor_id)
	stage.say(label+"：「"+text+"」",2.5,true,false)
	stage.speech_cards.put(ensemble.actors.get(actor_id),text,stage.time)
	word_performed.emit(actor_id,text)

func _item_facts(facts:Array,id:String,actor_id:String,instance:Prop=null) -> void:
	if actor_id=="" or (actor_id==remote_role and not peer_fresh): return
	facts.append({"kind":"hold_prop","role":actor_id,"ref":id})
	var item:Prop=instance if instance else items[id]
	preload("res://workshop/core/hand_pose.gd").collect(facts,ensemble.actors[actor_id],item,id,actor_id)
	var bottom:=item.position.y+item.extent().y
	if stage.props._bed(item,bottom)-bottom>=12.0:
		facts.append({"kind":"lift_prop","role":actor_id,"ref":id})

# 自动从包切入信件时有两次独立交互。每次运行器采样只推进一层，
# 同一演员同一物品的后续交互留到下一帧；换幕时由 _open 一并清空。
func _ordered_moments() -> Array:
	var current:=moments
	moments=[]
	if current.size()<2: return current
	var extracted:={}
	var ready:=[]
	for row in current:
		var actor:String=row.get("role","")
		var id:String=row.get("ref","")
		if row.kind=="bag" and row.get("status")=="completed": extracted[actor]=id
		if row.kind in ["detail","read"] and extracted.get(actor)==id:
			moments.append(row)
		else: ready.append(row)
	return ready

# 和节目单共用内幕。合拢时才装下一幕，开到位再让判定和倒计时继续。
# 联机仍由房主的交接屏障接管，试演跳转保持即时。
var changing_act := false

func _lower_curtain(next: Dictionary) -> bool:
	if changing_act: return false
	# 原地接戏不打断连贯的持物和动作，只为跨幕换景落幕。
	if act.opening.get("scenery",[])==next.opening.get("scenery",[]) and act.opening.get("backdrop","stage")==next.opening.get("backdrop","stage") and act.opening.get("pages",1)==next.opening.get("pages",1):
		return false
	changing_act = true
	stage.pointer.cancel()
	stage.detail.close()
	stage.body.set_physics_process(false)
	stage.sound.cue("curtain")
	var motion := create_tween()
	motion.tween_method(_wipe,0.0,0.5,0.47)
	motion.tween_interval(0.12)
	motion.tween_callback(_swap_act)
	motion.tween_method(_wipe,0.5,1.0,0.5)
	motion.tween_callback(_resume_act)
	return true

func _wipe(t: float) -> void:
	stage.wipe = t
	stage._refresh_curtain()

func _swap_act() -> void:
	runner.resume_transition()
	directed_props.cue_details()
	stage.body.set_physics_process(false)
	stage.sound.cue("hoist",1.16,-4.0)

func _resume_act() -> void:
	changing_act = false
	stage.body.set_physics_process(stage.body.visible and stage.can_perform())

func _physics_process(dt: float) -> void:
	if changing_act or stage.curtain_call: return
	if runner and not runner.paused: directed_props.cue_details()
	if is_instance_valid(scenery) and not runner.paused:
		var current_scene_id:String=_events.get(runner.event_id,{}).get("scene","")
		if current_scene_id!="" and current_scene_id!=scenery.scene_key:
			var selected:=Schema.find(act.scenes,current_scene_id)
			if not selected.is_empty():
				scenery.select_scene(opening.stage,selected)
				if scenery.moving_moon: stage.sound.cue("hoist",1.25,-3)
		scenery.advance_fly(dt*stage.stage_rate)
		if scenery.show_controls():
			var goal:String=runner.directions(role).get("area",{}).get("id","")
			scenery.operate(stage.body,Schema.find(act.opening.get("areas",[]),goal),stage.sound)
	if not runner or runner.paused or not stage.can_perform(): return
	race_view.tick()
	if race_start.tick(dt):
		moments.clear()
		ensemble.notices.clear()
		return
	# 舞台坐标随镜头移动，纸签固定在屏幕上。演员靠近纸签时逐渐收窄。
	var clearance:=0.0
	for body in ensemble.actors.values():
		if race_view.watching and body==stage.body: continue
		var head:Vector2=body.controls[body.HEAD]+stage.body.position
		if head.y<635 and head.x<1580:
			clearance=maxf(clearance,smoothstep(925,1080,head.x))
	slip_clearance=lerpf(slip_clearance,clearance,1.0-exp(-dt*12.0))
	entry.challenges.tick(dt)
	entry.constrain()
	ensemble.unavailable_peer=remote_role if not peer_fresh else ""
	ensemble.tick(dt*stage.stage_rate)
	if replica:
		if not runner.finished: pose_card.update(self,dt)
		return
	if runner.finished:
		ensemble.notices.clear()
		return
	understudy.tick(self,dt*stage.stage_rate)
	var facts := _ordered_moments()
	facts.append_array(ensemble.notices)
	ensemble.notices.clear()
	for key in ensemble.actors:
		if key==remote_role and not peer_fresh: continue
		ensemble.support_contacts(facts,key)
		for area in act.opening.get("areas",[]):
			if preload("res://workshop/core/areas.gd").contains(area,ensemble.actors[key]):
				facts.append({"kind":"area","role":key,"ref":area.id})
		# 剧情条件一直有效，挑战门只计算当前演员面前的这一步。
		var active:=_story_checks.keys()
		var step:=entry.challenges.nearby_step(key,ensemble.actors[key].controls[ensemble.actors[key].HIP].x)
		if not step.is_empty() and step.asset.kind!="line" and not _story_checks.has(step.asset.id): active.append(step.asset.id)
		var jaw:float=stage.detail.view.original_jaw if key==input_role() and stage.detail.visible and stage.detail.view is MouthPanel else -1.0
		for id in active:
			var score := Scorer.evaluate(_checks[id],ensemble.actors[key],jaw)
			if key==role: scores[id] = score
			if score.matched: facts.append({"kind":_checks[id].kind,"role":key,"ref":id})
	for id in items:
		if satchel.packed.has(id): continue
		if lift.groups.has(items[id]):
			for actor_id in lift.owners(items[id]): _item_facts(facts,id,actor_id)
			continue
		var owner_id:=ensemble.owner(items[id])
		_item_facts(facts,id,owner_id)
	understudy.props.update(self,dt*stage.stage_rate,facts)
	copies.append_facts(facts)
	entry.challenges.evaluate(facts,dt*stage.stage_rate)
	runner.advance(dt*stage.stage_rate,facts,dt,finish_line.evaluate(dt))
	if not runner.finished: pose_card.update(self,dt)

func _light(value: String) -> void:
	if is_instance_valid(scenery):
		scenery.modulate={"cool":Color("a0c7ff"),"blue":Color("a0c7ff"),"dark":Color("635571"),"dim":Color("635571")}.get(value,Color.WHITE)
	stage.get_node("Pool").modulate = {"cool":Color("89c4fe"),"blue":Color("89c4fe"),"dim":Color("b0a7b083"),"dark":Color("b0a7b083")}.get(value,Color.WHITE)

func _effect(effect: Dictionary) -> void:
	if replica and effect.kind in ["npc","cancel","recording"]: return
	var audience = stage.get_node("House").motion.response
	match effect.kind:
		"npc","cancel":
			var available:=items.duplicate()
			for id in satchel.packed: available.erase(id)
			ensemble.command(effect,available)
		"recording": ensemble.play_clip(effect,Schema.find(book.assets,effect.get("ref","")).get("data",{}))
		"applause": audience.play(stage,"small",false)
		"sigh": audience.play(stage,"miss",false)
		"say":
			var speaker: String = effect.get("role","")
			var line: String = effect.get("value","")
			if ensemble.actors.has(speaker):
				# 舞台提示只负责表演，不能替演员通过台词判定。
				stage.speech_cards.put(ensemble.actors[speaker],line,stage.time)
				stage.sound.cue("actor",1.14 if line.ends_with("？") else 1.0)
				ensemble.speaking_until[speaker] = ensemble.time + clampf(line.length()*0.14,0.7,3.2)
			else:
				var who := line.get_slice("：",0)
				var named := who in ["导演","前排","观众","后排","后台","猫师傅"] and line.contains("：")
				stage.say(line.trim_prefix(who+"：") if named else line,3.0)
				caption_source = who if named else ""
				stage.audience_speaking = caption_source in ["前排","观众","后排"]
				if stage.audience_speaking:
					stage.sound.cue("gasp" if line.ends_with("？") else "laugh",1.0,-5.0)
				elif caption_source in ["猫师傅","后台"]:
					stage.sound.cue("actor",1.2,-3.0)
				else:
					stage.sound.cue("director",1.0,-5.0)
		"light": _light(str(effect.get("value","warm")))
		"music":
			var key: String = effect.get("value","")
			if key=="" or key in stage.sound.TRACKS: stage.sound.music(key)

func stop_audio() -> void:
	stage.sound.stop()
	for player in stage.sound.get_children():
		if player is AudioStreamPlayer: player.stop()

func _end(result: String) -> void:
	race_view.tick()
	if runner.time_up:
		stage.pointer.cancel()
		stage.detail.close()
		stage.say("时间到！",2.5)
	elif result=="fail" and runner.patience==0:
		stage.pointer.cancel()
		stage.detail.close()
		stage.say("导演：停！今天就演到这儿。",3.0)
	understudy.reset_interactions()
	pose_card.reset()
	if not replica and finish_line.settled: report_lines=finish_line.lines()
	elif not replica: report_lines=preload("res://workshop/core/curtain_report.gd").format_lines(book.get("report",{}),runner.variables)
	for key in understudy.reader.readers.keys(): understudy.reader.leave(key)
	for key in understudy.voice.playing.keys():
		if ensemble.actors.has(key): understudy.voice.stop(key,ensemble.actors[key])
	if formal:
		stage.pointer.cancel()
		stage.detail.close()
		stage.pointer.reset_selection()
		stage.props.clear_offer()
		stage.ticket_x = 1148.0
		stage.body.set_physics_process(false)
		if result=="end":
			var cast := ensemble.actors.values().filter(func(actor): return actor.visible)
			if not cast.is_empty(): stage.curtain_call = Bow.new(stage,false,cast)
			for item in items.values():
				if item.fixed and item.definition.cue_only: item.hide()
			stage.sound.cue("bow")
			stage.sound.cue("scattered_claps")
		else:
			stage.sound.cue("hush")
	concluded.emit(result)

var local_exits: Dictionary = {}

func task_caption() -> String:
	if not runner: return ""
	if runner.finished:
		if runner.time_up: return "整场时间到"
		if runner.result!="end" and runner.patience==0: return "导演耐心耗尽，演出中止"
		if runner.result!="end": return "演出中止"
		if preview and local_exits.has(runner.terminal_route):
			var exit_info:Dictionary=local_exits[runner.terminal_route]
			return str(exit_info.label).left(22)+" → 「"+str(exit_info.next).left(14)+"」"
		if runner.winners.is_empty(): return "挑战成功" if finish_line.visible and finish_line.time_for(role)>=0 else "演出完成"
		if finish_line.visible and runner.winners.size()>1: return "并列第一"
		if role in runner.winners: return "你获胜了" if runner.winners.size()==1 else "你们共同获胜"
		var winner_names:=PackedStringArray()
		for id in runner.winners: winner_names.append(Schema.find(book.roles,id).get("name",id))
		return "本场惜败 · "+"、".join(winner_names).left(19)+"获胜"
	var cue:Dictionary=_events.get(runner.event_id,{})
	if cue.is_empty(): return ""
	if race_view.watching: return "观战中 · "+Schema.find(book.roles,remote_role).name.left(10)
	if finish_line.time_for(role)>=0: return "已冲线 · %.2f 秒\n等待对手"%finish_line.time_for(role)
	var challenge:=entry.challenges.target()
	if not challenge.is_empty():
		var prefix:="%d/%d  "%[challenge.number,challenge.total] if challenge.total>1 else ""
		var gate:Dictionary=entry.challenges.gates[challenge.row.id]
		if challenge.number>1 and gate.steps[challenge.number-2].asset.id==challenge.asset.id: prefix+="再次"
		return prefix+entry.challenges.Spec.caption(challenge.asset)
	var instruction:=finish_line.direction()
	if instruction!="": return instruction
	if replica and received_prompt!="": return received_prompt
	var note:=actor_note(cue,role)
	if note!="": return note
	if cue.prompt=="" and cue.routes.size()==1 and cue.routes[0].when.kind=="face":
		var goal:=entry.challenges.face_goal()
		if not goal.is_empty(): return "表情："+entry.challenges.face_label(goal)
	return Prompts.caption(cue,role)

# 仅在本事件明确由搭档单独操作挎包或信件时改写默认演出单。
# 角色专属台词优先；多人条件、非道具分支仍显示作者的公共提示。
func actor_note(cue:Dictionary,viewer:String) -> String:
	var own:=Prompts.personal(cue,viewer)
	if own!="" or cue.is_empty(): return own
	var owner:=""
	var activity:=""
	for route in cue.routes:
		var guard:Dictionary=route.when
		if guard.kind=="timeout" or route.to=="@fail": continue
		var who:String=guard.get("role","")
		if who=="" or who==viewer or (owner!="" and owner!=who): return ""
		match guard.kind:
			"door": activity="正在开门"
			"bag": activity="正在打开挎包"
			"detail","read":
				var target = items.get(guard.get("ref",""))
				if not target or not target.closeup_scene: return ""
				if target is LetterProp:
					activity="正在读信" if guard.kind=="read" or activity=="正在读信" else "正在拆信"
				else:
					activity = "正在" + target.action_label()
			_: return ""
		owner=who
	if owner=="": return ""
	var label:String=Schema.find(book.roles,owner).get("name","搭档")
	return label.left(10)+"　"+activity

# An event's patience deadline and its actual exit need not coincide.
# Only direct, time-only jumps guarantee a change of scene on a timer.
static func stage_clock(cue:Dictionary,elapsed:float,compact:=false) -> String:
	var limit:float=cue.get("seconds",0.0)
	if limit<=0: return ""
	var next_jump:=INF
	for route in cue.get("routes",[]):
		if route.get("mode","jump")!="jump" or route.when.kind!="timeout": continue
		var at:=float(route.when.get("seconds",0))
		next_jump=minf(next_jump,at if at>0 else limit)
	if elapsed<limit:
		var left:=ceili(maxf(0,minf(limit,next_jump)-elapsed))
		return "本段 %d秒"%left if compact else "剩余 %d 秒"%left
	if is_finite(next_jump) and next_jump>elapsed:
		var left:=ceili(next_jump-elapsed)
		return "补救 %d秒"%left if compact else "补救还剩 %d 秒"%left
	return "本段超时" if compact else "已超时"

func inset_result(hud) -> void:
	var ribbon := Rect2(491, 62, 618, 92)
	for pin in [536, 1064]: hud.draw_line(Vector2(pin, 0), Vector2(pin, 68), hud.GOLD, 4, true)
	hud.draw_rect(ribbon.grow(5), hud.INK)
	hud.draw_rect(ribbon, hud.PAPER)
	hud.draw_rect(ribbon.grow(-5), hud.GOLD, false, 2)
	var title: String = book.title
	if title.length() > 16: title = title.left(15) + "…"
	hud._text("《" + title + "》  ·  谢幕", Vector2(800, 108), 28, hud.INK)

func paint(hud) -> void:
	if not runner or act.is_empty(): return
	var cue: Dictionary = _events.get(runner.event_id,{})
	if cue.is_empty(): return
	if not runner.finished:
		race_start.draw(hud)
		if not race_start.waiting and not race_view.watching: entry.paint(hud)
		if not race_view.watching:
			if satchel.packed.has(satchel.key): hud._shine(hud.bag_clasp(),43,satchel.available())
			if is_instance_valid(scenery): scenery.paint_pedal(hud)
			pose_card.draw(hud)
	var slip:Transform2D=hud.ticket_transform()
	if formal and runner.finished:
		inset_result(hud)
		if not stage.can_pose(): slip.origin.x = 1148.0
	if slip.origin.x>=1600: return
	var caption:=task_caption()
	var inset:=1.0 if not runner.finished and not pose_card.points.is_empty() else slip_clearance
	slip.origin+=Vector2(151,20)*inset
	slip=slip.scaled_local(Vector2.ONE.lerp(Vector2(0.82,0.84),inset))
	hud.draw_set_transform_matrix(slip)
	var x := 0
	hud.draw_texture(hud.SLIP,Vector2(0,-100))
	# Cover only the printed title, keeping the rehearsal ticket and cut edges.
	hud.draw_rect(Rect2(66,34,168,44),Color("e13822"))
	hud._text("试 演 单" if preview else "演 出 单",Vector2(150,57),34,Color("fff0c9"))
	hud._text(act.name.left(10),Vector2(x+150,126),25,hud.RED)
	var lines:=PackedStringArray()
	for part in caption.replace("　","\n").split("\n",false):
		var width:=clampi(part.length(),10,12) if part.length()<=12 else 10
		for start in range(0,part.length(),width):
			lines.append(part.substr(start,width).strip_edges())
	if lines.size()>3:
		lines.clear()
		var compact:=caption.replace("　","").replace("\n","")
		for start in range(0,compact.length(),10): lines.append(compact.substr(start,10))
	for i in mini(3,lines.size()):
		hud._text(lines[i],Vector2(x+150,175+38*i),mini(26,int(245.0/maxi(1,lines[i].length()))),hud.INK)
	if runner.finished and not report_lines.is_empty():
		var offset:=181.0+33.0*mini(3,lines.size())
		var spacing:=minf(29.0,(337.0-offset)/maxi(1,report_lines.size()-1))
		for i in report_lines.size():
			var row:String=report_lines[i]
			var size:=mini(24,mini(int(spacing),int(239.0/maxf(1.0,ThemeDB.fallback_font.get_string_size(row,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x)*24)))
			hud._text(row,Vector2(150,offset+i*spacing),size,hud.RED if i==0 else hud.INK)
	var progress:=received_progress if replica else runner.personal_progress(role)
	if progress.y>0 and not runner.finished:
		var label:="已完成，等同伴" if progress.x==progress.y else "个人进度 %d / %d"%[progress.x,progress.y]
		hud._text(label,Vector2(x+150,260),21,hud.INK)
	if runner.patience>=0 and not runner.finished:
		hud._text("耐心",Vector2(77,330),19,hud.INK)
		hud.draw_rect(Rect2(109,324,138,12),Color("51242042"))
		hud.draw_rect(Rect2(109,324,1.38*runner.patience,12),hud.RED if runner.patience<=25 else hud.INK)
	if not runner.finished and runner.show_limit>0:
		var remaining:=runner.seconds_left()
		var clock:="全场 "+preload("res://plays/obstacle_course.gd").time_text(remaining)
		if cue.seconds>0: clock+=" · "+stage_clock(cue,runner.elapsed,true)
		hud._text(clock,Vector2(150,295),18 if cue.seconds>0 else 24,hud.RED if remaining<=10 else hud.INK)
	elif cue.seconds>0 and not runner.finished:
		hud._text(stage_clock(cue,runner.elapsed),Vector2(x+150,295),24,hud.RED)
	hud.draw_set_transform(Vector2.ZERO)
