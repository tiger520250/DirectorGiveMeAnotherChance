extends Node2D
const WorkshopEntryView=preload("res://props/entry_view.gd")
const DetailInk = preload("res://actors/ink.gd")
## 道具和演员特写共享时钟、返回、失衡中断和单指路由。
const Prop = preload("res://props/prop.gd")
const Mirror = preload("res://theatre/face_view.gd")
const LetterProp = preload("res://props/letter.gd")
const Mouth = preload("res://theatre/mouth_view.gd")
const BACK := Rect2(51,43,194,70)
const NONE := -10
const CENTER := Vector2(800,450)
const HELP := Rect2(1468,42,76,76)
var asking := false
var hint_left := 0.0
var frame: CloseupFrame
var leaving: CloseupFrame

# 特写内容始终使用舞台中心坐标；只有外框负责转场，退出时不再接收操作。
class CloseupFrame extends Node2D:
	var pivot := Node2D.new()
	var source: Vector2
	var initial_scale: float
	var motion: Tween

	func _init(origin: Vector2, switching: bool) -> void:
		source = origin
		initial_scale = 0.89 if switching else 0.14
		show_behind_parent = true
		add_child(pivot)
		set_open(0.0)

	func _draw() -> void:
		draw_rect(Rect2(0,0,1600,900),Color("0a152699"),true,-1,true)

	func set_open(t: float) -> void:
		pivot.scale = Vector2.ONE * lerpf(initial_scale,1.0,t)
		pivot.position = source.lerp(CENTER,t) - CENTER*pivot.scale
		pivot.modulate.a = smoothstep(0.0,0.46,t)
		self_modulate.a = 1.0 if initial_scale > 0.5 else t

	func unfold(switching: bool) -> void:
		motion = create_tween()
		motion.tween_method(set_open,0.0,1.0,0.16 if switching else 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func settle() -> void:
		if motion.is_running(): motion.kill()
		set_open(1.0)

	func fold(origin: Vector2) -> void:
		motion.kill()
		source = origin
		initial_scale = 0.14
		var target := Vector2.ONE * initial_scale
		motion = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		motion.tween_property(pivot,"scale",target,0.18)
		motion.tween_property(pivot,"position",source-CENTER*target,0.18)
		motion.tween_property(self,"modulate:a",0.0,0.18)
		motion.chain().tween_callback(queue_free)

@onready var stage = get_parent()
var item: Prop
var view
var finger := NONE
var returning := false
var outside_press := false
var link := ""
var saved_line
var saved_last := ""
const NAV := {"letter":"读信", "face":"调表情", "talk":"说台词"}
var point := Vector2.ZERO


func open(prop: Prop) -> void:
	if visible or not stage.can_perform() or not prop.closeup_scene: return
	if prop.definition.cue_only and not prop.detail_cued: return
	if prop.fixed:
		if not prop.visible or stage.pointer.body.fallen: return
	elif stage.workshop_run and stage.workshop_run.ensemble.manual!="":
		if not stage.workshop_run.directed_props.held().values().has(prop): return
	elif not prop.lifted():
		if stage.workshop_run:
			if stage.workshop_run.reading.offered()!=prop: return
		elif not (stage.room.coop and prop.net_taken and stage.room.coop.may_read()): return
	item = prop
	if item.fixed: stage.pointer.body.stumbled.connect(close)
	else: item.released.connect(close)
	_show_view(item.closeup_scene.instantiate(),item)


func open_entry(subject: Node) -> void:
	if visible or not stage.can_perform() or (stage.pointer.body.fallen and not stage.room.dancing()): return
	stage.pointer.body.stumbled.connect(close)
	_show_view(preload("res://props/entry_view.gd").new(),subject)


func open_face() -> void:
	if visible or not (stage.menu_active() or stage.can_perform()) or not stage.pointer.body.rig.skin.face: return
	if stage.menu: stage.opener.custom_face=true
	stage.pointer.body.stumbled.connect(close)
	_show_view(Mirror.new(),stage.pointer.body.rig)


func open_mouth() -> void:
	if visible or not (stage.menu_active() or stage.can_perform()): return
	stage.pointer.body.stumbled.connect(close)
	_show_view(Mouth.new(),stage.pointer.body.rig)


func _origin() -> Vector2:
	if item: return stage.to_local(item.global_position)
	if view is Mirror or view is Mouth: return stage.pointer.body.controls[stage.body.HEAD]+stage.body.position
	if view.kind == "bag": return stage.hud.bag_center()
	if stage.room.dancing() and stage.room.dance.race: return stage.room.dance.race.door_point()
	var door = stage.get_node("Door")
	return door.position + door.KNOCKER


func _show_view(content: Node2D, subject: Node) -> void:
	stage.pointer.reset_selection()
	stage.props.clear_offer()
	view = content
	if is_instance_valid(leaving): leaving.queue_free()
	view.position = CENTER
	var switching := is_instance_valid(frame)
	frame = CloseupFrame.new(CENTER,switching)
	add_child(frame)
	frame.pivot.add_child(view)
	if item is LetterProp and stage.get("workshop_run") and stage.workshop_run.ensemble.manual!="":
		view.bind(subject,stage,stage.workshop_run.input_role())
	else: view.bind(subject,stage)
	if item and stage.get("workshop_run"): stage.workshop_run.detail_event(item,"opened")
	if not switching: frame.source = _origin()
	frame.set_open(0.0)
	frame.unfold(switching)
	self_modulate.a = 0.0
	stage.stage_rate = 1.0 if stage.room.dancing() else 0.4
	show()
	stage.hud.queue_redraw()


# 特写之间只转交本次会话的句子；回舞台后按正常流程接戏。
func links() -> Dictionary:
	var targets := {}
	if not view or (not item and not (view is Mirror or view is Mouth)): return targets
	var letter = _letter()
	var next_y := 312
	for key in NAV:
		if stage.room.dancing() and not stage.room.dance.buttons().has(key): continue
		if key=="letter" and (not _in_hand(letter) or item==letter): continue
		if key=="face" and (view is Mirror or not stage.pointer.body.rig.skin.face): continue
		if key=="talk" and view is Mouth: continue
		if item and item.has_method("step") and item.step()<3: continue
		targets[key] = Rect2(1382,next_y,177,77)
		next_y += 96
	return targets

func _in_hand(prop) -> bool:
	if stage.get("workshop_run") and stage.workshop_run.ensemble.manual!="":
		return prop in stage.workshop_run.directed_props.held().values()
	return prop.lifted()

func _letter():
	if stage.get("workshop_run"):
		if stage.workshop_run.ensemble.manual!="":
			for held in stage.workshop_run.directed_props.held().values():
				if held is LetterProp: return held
			return stage.props.get_node("Letter")
		for prop in stage.props.items:
			if prop is LetterProp and prop.lifted(): return prop
	return stage.props.get_node("Letter")

func _jump(key: String) -> void:
	if view is Mouth:
		saved_line = view.line
		saved_last = view.last
	_detach(true)
	match key:
		"face": open_face()
		"letter": open(_letter())
		"talk":
			open_mouth()
			if saved_line and view is Mouth and stage.get("workshop_run") and not saved_line.sources.is_empty() and saved_line.sources==view.line.sources:
				view.line.words.assign(saved_line.words)
				view.line.spoken = saved_line.spoken
				view.last = saved_last
				view.bubbles = view.line.choices()
			elif saved_line and view is Mouth and not stage.get("workshop_run"):
				saved_line.known.merge(view.line.known,true)
				view.line = saved_line
				view.last = saved_last
				view.bubbles = saved_line.choices()

func close() -> void:
	saved_line = null
	saved_last = ""
	_detach()

func _detach(switching := false) -> void:
	if stage.get("workshop_run") and view is WorkshopEntryView and view.kind=="bag":
		stage.workshop_run.satchel.notify("completed" if view.complete() else "cancelled")
	if stage.get("workshop_run") and view is WorkshopEntryView and view.kind=="door":
		stage.workshop_run.entry.notify("completed" if view.complete() else "cancelled")
	if item and view and stage.get("workshop_run"):
		var success: bool = view.has_method("complete") and view.complete()
		stage.workshop_run.detail_event(item,"completed" if success else "cancelled")
	if not view: return
	cancel()
	if item and item.name==&"Letter" and stage.room.coop: stage.room.coop.capture_page(view)
	if item and not item.fixed: item.released.disconnect(close)
	else: stage.pointer.body.stumbled.disconnect(close)
	hint_left = 0.0
	if switching:
		frame.queue_free()
	else:
		leaving = frame
		frame = null
		view.process_mode = Node.PROCESS_MODE_DISABLED
		leaving.show_behind_parent = false
		leaving.z_index = z_index
		leaving.reparent(stage,false)
		leaving.fold(_origin())
	item = null
	view = null
	stage.stage_rate = 1.0
	hide()
	stage.hud.queue_redraw()


func cancel() -> void:
	finger = NONE
	link = ""
	returning = false
	outside_press = false
	asking = false
	if view: view.cancel()


func _inside(p: Vector2) -> bool:
	var local: Vector2 = p-view.position
	if view is Mouth:
		return Rect2(-561,-288,1122,635).has_point(local) or Rect2(-520,-399,935,113).has_point(local) or Rect2(557,-317,230,131).has_point(local)
	if view is Mirror: return Rect2(-472,-314,944,628).has_point(local) or Rect2(-225,338,450,72).has_point(local)
	if item: return Rect2(-450,-305,900,619).has_point(local) or Rect2(-197,-322,390,75).has_point(local)
	return Rect2(-511,-306,1022,603).has_point(local)

func press(id: int, p: Vector2) -> void:
	if finger != NONE: return
	frame.settle()
	self_modulate.a = 1.0
	finger = id
	point = p
	asking = view.has_method("hint") and HELP.has_point(p)
	if asking: return
	hint_left = 0.0
	returning = BACK.has_point(p)
	var targets := links()
	for key in targets:
		if targets[key].has_point(p):
			link = key
			return
	outside_press = not returning and not _inside(p)
	if outside_press: return
	if not returning: view.press(p - view.position)


func move(id: int, p: Vector2) -> void:
	if finger != id or outside_press: return
	point = p
	if not outside_press and not asking and not returning and link.is_empty(): view.move(p - view.position)


func release(id: int, p: Vector2, cancelled: bool) -> void:
	if finger != id: return
	if asking:
		if not cancelled and HELP.has_point(p): hint_left = 0.0 if hint_left > 0 else 4.0
		cancel()
		return
	if not link.is_empty():
		var action := link
		var targets := links()
		cancel()
		if not cancelled and targets.has(action) and targets[action].has_point(p): _jump(action)
		return
	if outside_press:
		if not cancelled and not _inside(p) and point.distance_to(p)<22: close()
		else: cancel()
		return
	if not cancelled and returning and BACK.has_point(p):
		stage.sound.cue("tap")
		close()
		return
	if not cancelled:
		move(id, p)
		if not returning and view.has_method("finish"): view.finish(p-view.position)
	cancel()
	_finish_prop()


func _finish_prop() -> void:
	if not view or not view.has_method("complete") or not view.complete(): return
	if view is Mouth: close()
	elif not item and view.kind=="bag" and stage.get("workshop_run"):
		var taken=stage.workshop_run.satchel.letter
		if taken is LetterProp and _in_hand(taken):
			_detach(true)
			open(taken)
		else: close()
	elif not item and view.kind=="bag" and stage.props.get_node("Letter").lifted():
		_jump("letter")
	else:
		close()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if not visible: return
	hint_left = maxf(0.0,hint_left-dt)
	self_modulate.a = minf(1.0,self_modulate.a+dt*5.5)
	if item and item.definition.cue_only and not item.detail_cued:
		close()
		return
	if item and not item.fixed and not _in_hand(item) and not (stage.room.coop and item.net_taken):
		if not stage.workshop_run or not stage.workshop_run.reading.joined(item):
			close()
			return
	if hint_left<=0 and not asking and view and view.has_method("advance_prop"):
		view.advance_prop(dt)
	if finger == NONE or view is Mouth: _finish_prop()
	if not view: return
	view.queue_redraw()
	queue_redraw()


func _draw() -> void:
	if not view: return
	var hud = stage.hud
	var r := BACK
	draw_rect(Rect2(r.position + Vector2(4,6),r.size),hud.INK,true,-1,true)
	if returning and BACK.has_point(point): r.position.y += 4
	draw_rect(r,hud.PAPER,true,-1,true)
	draw_rect(r,hud.INK,false,4,true)
	var center := r.get_center()
	DetailInk.stroke(self, [center+Vector2(-48,-13),center+Vector2(-64,0),center+Vector2(-48,13)],hud.INK,6,true)
	label("回舞台", center+Vector2(18,0),32,hud.INK)
	stage.show_run.sheet.pressure(self,stage.show_run)
	if stage.room.dancing() and not stage.menu:
		var d=stage.room.dance
		var goal:String=d.face(d.me) if view is Mirror else d.line(d.me).replace(" ","")
		var center_x:=1320 if view.has_method("hint") else 1436
		if d.race and goal=="": goal="自由表情" if view is Mirror else ("自由发言" if view is Mouth else "开锁")
		draw_rect(Rect2(center_x-143,42,286,68),hud.INK,true,-1,true)
		var clock_text:="%ds"%ceili(d.remaining)
		if d.race and d.race.countdown>0: clock_text="起跑 %d"%ceili(d.race.countdown)
		label(clock_text+"   "+goal,Vector2(center_x,76),25,hud.GOLD)
	var audience = stage.show_run.reception
	if stage.show_run.live() and audience.urged and audience.age<2.4 and hint_left<=0:
		var bubble := Vector2(1292,780+4*sin(12*audience.age))
		draw_rect(Rect2(bubble-Vector2(104,28),Vector2(208,56)),hud.INK,true,-1,true)
		draw_rect(Rect2(bubble-Vector2(100,24),Vector2(200,48)),hud.GOLD,true,-1,true)
		label("接着演！" if audience.crowd=="laugh" else "别停，快！",bubble,27,hud.INK)
	if stage.body.danger > 0.5:
		label("快失衡了！",Vector2(1340,80),29,hud.GOLD)
	if view.has_method("hint"):
		var help_center := HELP.get_center()
		DetailInk.circle(self, help_center,29,hud.INK,true,-1,true)
		DetailInk.circle(self, help_center,27,hud.PAPER,false,2,true)
		label("?",help_center,32,hud.GOLD if asking or hint_left > 0 else hud.PAPER)
	var targets := links()
	for key in targets:
		var tab: Rect2 = targets[key]
		if link==key: tab.position.y += 5
		draw_rect(tab.grow(4),hud.INK,true,-1,true)
		draw_rect(tab,hud.PAPER if link==key else hud.GOLD,true,-1,true)
		label(NAV[key]+"  ›",tab.get_center(),29,hud.INK)
	if hint_left > 0 and view.has_method("hint"):
		var words: String = view.hint()
		var width: float = hud.heavy.get_string_size(words,0,-1,27).x + 56
		draw_rect(Rect2(800-width/2,806,width,56),hud.INK,true,-1,true)
		label(words,Vector2(800,834),27,hud.PAPER)


func label(text: String, at: Vector2, size: int, color: Color) -> void:
	var font: Font = stage.hud.heavy
	var offset := Vector2(-font.get_string_size(text,0,-1,size).x, font.get_ascent(size)-font.get_descent(size))*0.5
	draw_string(font, (at+offset).round(), text, 0, -1, size, color)
