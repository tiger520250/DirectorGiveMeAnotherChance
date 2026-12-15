extends Node2D

const SKINS := [preload("res://actors/skins/print/mime.tres"), preload("res://actors/skins/print/velvet.tres")]
const Body = preload("res://theatre/body.gd")
const Props = preload("res://props/prop_room.gd")
const TaskSheet = preload("res://theatre/tasks.gd")
const Pointer = preload("res://theatre/pointer.gd")
const Run = preload("res://plays/performance.gd")
var show_run: Run
var curtain_call: RefCounted
const MENU := {"start": Rect2(304,507,228,94), "bill": Rect2(544,507,228,94), "skin": Rect2(316,621,208,74), "guide": Rect2(542,621,208,74), "audio": Rect2(1282,46,124,68), "exit": Rect2(1420,46,122,68)}
const STAGE := {"menu": Rect2(48,45,156,68), "guide": Rect2(1062,45,144,68), "skin": Rect2(1220,45,144,68), "reset": Rect2(1378,45,162,68)}
const HELP := {"close": Rect2(620,652,360,82)}
const PRAISE := ["手举得好。别忘了，你还有两条腿。", "走起来了！这就是表演。", "好一个单膝跪地！谁答应你了？", "漂亮！连月亮都想鼓掌。"]
@onready var partner = $Partner
@onready var props: Props = $Props
@onready var body: Body = $Performer
@onready var tasks: TaskSheet = $Tasks
@onready var pointer: Pointer = $Pointer
@onready var hud = $Overlay
@onready var sound = $Sound
@onready var detail = $Detail
var stage_rate := 1.0:
	set(value):
		stage_rate = value
		body.stage_rate = value
var farewell: Node2D
var menu := true
var opener := preload("res://theatre/menu_actor.gd").new()
@onready var flies = $Flies
@onready var marquee = $Marquee
var guide := false
var intermission := false
const Nearby = preload("res://theatre/stage_actions.gd")
var skin_index := 0
var subtitle := ""
var reveal := preload("res://theatre/line_reveal.gd").new()
var audience_speaking := false
var actor_speaking := false
var offstage := false
var speech_left := 0.0
var time := 0.0
var assistance := 0.0
var ticket_x := 1148.0
var wipe := 0.0
var _pending := ""
var _break := false
var scroll := 0.0
var _travel := 0.0
var _distance := 0.0
var _origin := 0.0
var _cargo := {}


func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_viewport().size_changed.connect(_fit)
	_fit()
	tasks.bind(body)
	body.stumbled.connect(func():
		if show_run.live():
			show_run.falls += 1
		if not menu and curtain_call==null: show_run.reception.event("fall"))
	tasks.completed.connect(_mark)
	body.hit_floor.connect(func(): sound.cue("thud"))
	body.landed.connect(func(_i,_a,_b): sound.cue("step"))
	_show_menu()


func _fit() -> void:
	var available := get_viewport_rect().size
	var viewport_scale := available / Vector2(1600,900)
	scale = Vector2.ONE * minf(viewport_scale.x, viewport_scale.y)
	position = (available - Vector2(1600,900)*scale) * 0.5


func _show_menu() -> void:
	curtain_call = null
	intermission = false
	pointer.reset_selection()
	sound.music("overture")
	show_run = Run.new(self)
	detail.close()
	body.reading_memory.clear()
	menu = true
	partner.reset(false)
	props.reset(true)
	$Wings.hide()
	props.hide()
	_scroll_to(0)
	$Title.show()
	$Risers.hide()
	opener.start(body)
	marquee.begin()
	body.rig.scale = Vector2.ONE
	$Sun.position = Vector2(1100,349)
	$Pool.position.x = 1100
	$Sky.visible = false
	$MenuSky.texture = preload("res://theatre/art/proscenium/night.png")
	$Sun.hide()
	$Sun.rotation = 0
	$Boards.hide()
	flies.hide()
	$Pool.hide()
	$MenuSky.visible = true
	say("别紧张。台下才八百双眼睛。", 86400)


func _rehearse() -> void:
	curtain_call = null
	intermission = false
	pointer.reset_selection()
	sound.music("practice")
	var script_book := show_run.book
	show_run = Run.new(self)
	show_run.book = script_book
	detail.close()
	body.reading_memory.clear()
	menu = false
	marquee.finish()
	body.terrain = props.floor_at
	body.foot_barrier = props.foot_limit
	partner.reset(true)
	props.reset(true)
	tasks.enabled = true
	props.show()
	$Wings.show()
	_scroll_to(0)
	$Sky.texture = $MenuSky.texture
	$Sun.texture = marquee.House.WHEEL
	$Boards.texture = marquee.House.BOARDS
	$Boards.show()
	flies.lamp_on = true
	flies.show()
	$Title.hide()
	$Risers.show()
	$Sky.visible = true
	$MenuSky.visible = false
	$Sun.show()
	$Pool.show()
	body.reset_pose()
	body.set_physics_process(true)
	tasks.reset()
	hud.strikes.fill(0.0)
	ticket_x = 1148
	$Sun.position = Vector2(752,421)
	$Pool.position.x = 752
	assistance = 0.0
	say("",0)


func _scroll_to(x: float) -> void:
	scroll = clampf(x, 0, Props.SPAN)
	body.position.x = -scroll
	props.position.x = -scroll
	partner.position.x = -scroll
	$Wings.position.x = Props.SPAN - scroll
	$Risers.position.x = 100 - scroll


func _area() -> void:
	var x := body.rig.position.x
	var right := x > Props.SEAM + (-40 if props.room else 40)
	if props.room == right: return
	props.room = right
	if show_run.live(): return
	tasks.enabled = not right
	tasks.clear_streak()
	hud.strikes.fill(0.0)


func _shortcut(desk := false) -> void:
	if body.fallen or body.pinned.has(true) or not body.planted(0) or not body.planted(1) or body.kneeling >= 0:
		say("先在平地上站好，再用路牌快移。", 2.5)
		return
	for item in props.items:
		if not item.grips.is_empty() and not item.lifted():
			say("单手只能拖箱，双手抬起再快移。", 2.5)
			return
	var target := 752.0 if props.room else 752.0 + Props.SPAN
	if desk: target = Props.DESK_MARK
	for i in 2:
		var foot := body.feet[i]
		if foot.y + body.shoe_depth(i) < 687 or props.floor_at(foot.x + target - body.rig.position.x) < 688:
			say("落脚处有障碍，直接迈步过去吧。", 2.5)
			return
	props.clear_offer()
	_cargo.clear()
	for item in props.items:
		if item.lifted(): _cargo[item] = item.position.x
	_origin = scroll
	_distance = target - body.rig.position.x
	_travel = 0.001
	body.set_physics_process(false)


func _glide(dt: float) -> void:
	_travel = minf(1, _travel + dt / 0.62)
	var t := smoothstep(0, 1, _travel)
	var shift := _distance * t
	_scroll_to(lerpf(_origin, Props.SPAN if body.rig.position.x + _distance > Props.SEAM else 0.0, t))
	body.position.x += shift
	for item in _cargo: item.position.x = _cargo[item] + shift
	props.queue_redraw()
	if _travel < 1: return
	body.position.x = -scroll
	body.translate_pose(_distance)
	_cargo.clear()
	body.set_physics_process(true)
	_travel = 0
	_area()


func menu_active() -> bool:
	return menu and not guide and show_run.state in ["", "bill"] and _pending.is_empty()

func can_pose() -> bool:
	return menu_active() or can_perform() or (curtain_call!=null and curtain_call.released and _pending.is_empty())

func can_perform() -> bool:
	return not menu and not intermission and show_run.state!="review" and not guide and _pending.is_empty() and _travel == 0


func buttons() -> Dictionary:
	if detail.visible: return {}
	if intermission:
		return {"resume_show":Rect2(609,346,382,82),"mode":Rect2(586,463,205,70),"audio":Rect2(809,463,205,70),"restart":Rect2(586,560,205,70),"menu":Rect2(809,560,205,70)}
	if guide: return HELP
	if show_run.state in ["bill","review"]: return show_run.buttons()
	if show_run.live() and show_run.state!="scene":
		var actions := show_run.buttons()
		if show_run.outside(): Nearby.layout(self,actions)
		return actions
	if menu:
		if not sound.clips.is_empty(): return MENU
		var silent_menu := MENU.duplicate()
		silent_menu.erase("audio")
		return silent_menu
	var targets := STAGE.duplicate()
	if body.rig.skin.face: targets["face"] = Rect2(34,376,156,145)
	targets["talk"] = Rect2(34,535,156,129)
	if props.room and absf(body.rig.position.x - Props.DESK_MARK) > 55:
		targets["desk"] = Rect2(48,125,156,62)
	targets["room"] = Rect2(220,45,184,68) if props.room else Rect2(862,45,184,68)
	if props.room or props.has_items() or not props.bindings.is_empty():
		targets["mode"] = Rect2(420 if props.room else 220,45,184,68)
		var x := 620 if props.room else 420
		var slot := 0
		var badges := 0
		var held_items := props.items.filter(func(item): return not item.grips.is_empty())
		held_items.sort_custom(func(a,b): return a.can_turn and not b.can_turn)
		for item in held_items:
			if item.closeup_scene and item.lifted():
				targets["inspect_" + str(item.name)] = Rect2(33,218 + badges * 152,162,132)
				badges += 1
			var y := 45 if slot == 0 else 123
			var left := x if slot == 0 else maxi(8, x - 206 * (slot - 1))
			targets["drop_" + str(item.name)] = Rect2(left,y,190,62)
			if item.can_turn and slot < 2: targets["turn_" + str(item.name)] = Rect2(left+206,y,176,62)
			slot += 1
		if props.candidate:
			targets["take"] = Rect2(220 if props.room and slot < 4 else 862,123,184,62)
	if show_run.live():
		for key in ["guide","skin","reset","room","desk","mode","menu"]: targets.erase(key)
		targets.merge(show_run.buttons(),true)
	if partner.activities.button_text() in ["接回信","取消接回"]: targets["exchange"] = Rect2(233,210,180,66)
	Nearby.layout(self,targets)
	return targets


func command_at(p: Vector2) -> String:
	if detail.visible: return ""
	if not _pending.is_empty() or _travel > 0: return ""
	var targets := buttons()
	if can_perform() and not body.fallen:
		for item in props.items:
			if item.closeup_scene and item.lifted() and item.visible and item.touches(p-body.position,3.0):
				var inspect := "inspect_"+str(item.name)
				if targets.has(inspect): return inspect
	for key in targets:
		if targets.has("near:"+key): continue
		if key in ["enter","bag"] and p.distance_to(targets[key].get_center()) > targets[key].size.x*0.5: continue
		if targets[key].has_point(p): return key
	if guide or intermission: return ""
	if not subtitle.is_empty() and reveal.count<subtitle.length() and Rect2(305,772,898,124).has_point(p):
		return "read_line"
	if curtain_call: return ""
	if menu:
		if marquee.age<0.69: return ""
		var key: String = marquee.house.hit(p)
		if not key.is_empty() and menu_active() and pointer.over_actor(p-body.position): return ""
		return key
	if show_run.state in ["","door","invited","walking","scene"]:
		var prop_key: String = flies.hit(p)
		if not prop_key.is_empty() and not pointer.over_actor(p-body.position): return prop_key
	if show_run.state!="": return ""
	if not menu and ticket_x < 1270:
		var local: Vector2 = hud.ticket_transform().affine_inverse() * p
		if Rect2(0,99,305,192).has_point(local):
			return "task" + str(int((local.y-99)/48))
	return ""


func _read_again() -> void:
	var script_book := show_run.book
	_show_menu()
	show_run.book = script_book
	show_run.state = "bill"
	say("",0)
	$Title.hide()


func _intermit(value: bool) -> void:
	intermission = value
	pointer.reset_selection()
	body.set_physics_process(can_perform())
	sound.stream_paused = value
	for channel in sound.get_children(): channel.stream_paused = value


func activate(key: String) -> void:
	if not _pending.is_empty(): return
	if key.begins_with("near:"): key = key.trim_prefix("near:")
	pointer.context_open = false
	if key=="read_line":
		reveal.finish()
		return
	if can_perform() and key=="lamp":
		flies.pull()
		return
	if can_perform() and key.begins_with("house:piece:"):
		flies.house.tap(self,key)
		return
	if menu and key.begins_with("house:"):
		marquee.house.tap(self,key)
		return
	if menu_active() and show_run.state=="": marquee.press(key)
	if intermission and key in ["menu","restart"]: _intermit(false)
	if key == "audio":
		sound.enabled = not sound.enabled
		if intermission: sound.stream_paused = true
	if key in ["start","bill"]: sound.cue("tear")
	elif key in ["skin","guide","switch_play","turn_page"]: sound.cue("paper")
	elif key not in ["pause_show","audio"]: sound.cue("tap")
	match key:
		"pause_show": _intermit(true)
		"resume_show": _intermit(false)
		"face": detail.open_face()
		"talk": detail.open_mouth()
		"room": _shortcut()
		"desk": _shortcut(true)
		"enter", "bag", "prompt", "finish": show_run.act(key)
		"turn_page":
			show_run.page = 1-show_run.page
		"switch_play":
			show_run.page = 0
			show_run.book = Run.FIRST if show_run.proposal() else Run.SECOND
		"start", "menu", "bill", "leave_bill", "restart", "perform":
			if key=="perform" and show_run.state not in ["bill","review"]: return
			_pending = key
			wipe = 0
			_break = false
		"guide", "close":
			guide = key == "guide"
			body.set_physics_process(can_pose())
			if not menu: assistance = 3
		"mode":
			props.automatic = not props.automatic
			props.clear_offer()
			say("杯子松手握，家具等金圈满再松手。" if props.automatic else "拖手碰道具，松手后点「握住」。", 3)
		"exchange":
			if partner.activities.letter.guest_hand>=0: partner.activities.exchange()
		"take": props.take()
		"reset":
			body.reading_memory.clear()
			partner.reset(true)
			props.reset()
			_scroll_to(Props.SPAN if props.room else 0.0)
			body.reset_pose(752 + scroll)
			tasks.clear_streak()
			say("",0)
		"skin":
			skin_index = 1 - skin_index
			body.rig.skin = SKINS[skin_index]
			say("今天演白脸默剧。" if skin_index == 0 else "就穿这身红黑菱格吧。", 2)
		"exit": _exit_show()
		_:
			if key.begins_with("inspect_"):
				detail.open(props.get_node(key.trim_prefix("inspect_")))
			elif key.begins_with("drop_"):
				props.drop(props.get_node(key.trim_prefix("drop_")))
			elif key.begins_with("turn_"):
				props.turn(props.get_node(key.trim_prefix("turn_")))
			elif key.begins_with("task"):
				var idx := int(key.right(1))
				say(Props.HINTS[idx] if props.room else TaskSheet.HINTS[idx], 4)
				assistance = 3.0


func _mark(index: int) -> void:
	var all_done := not tasks.done.has(false)
	sound.cue("bow" if all_done else "tick")
	say("四项全过！继续即兴，舞台归你。" if all_done else PRAISE[index], 3.2)


func say(line: String, seconds: float, actor := false, deliver := true) -> void:
	if actor:
		if not deliver: sound.cue("actor")
		elif show_run.live(): show_run.voice(line)
		elif line=="信给你": partner.activities.exchange()
		else:
			sound.cue("actor")
			partner.hear(line)
	reveal.start(line,seconds,actor and actor_speaking)
	audience_speaking = false
	offstage = false
	actor_speaking = actor
	subtitle = line
	speech_left = seconds


func take_bow() -> void:
	show_run.state = "review"
	pointer.reset_selection()
	partner.reply = ""
	partner.queue_redraw()
	partner.modulate.a = 1.0
	curtain_call = preload("res://theatre/curtain_call.gd").new(self)
	show_run.reception.event("curtain")
	say(show_run.reception.quote,3.4)


func _exit_show() -> void:
	if farewell: return
	pointer.cancel()
	pointer.set_process_input(false)
	detail.close()
	if intermission: _intermit(false)
	_pending = "exit"
	body.set_physics_process(false)
	partner.body.set_physics_process(false)
	farewell = preload("res://theatre/farewell.gd").new()
	add_child(farewell)
	move_child(farewell,body.get_index())

func _physics_process(dt: float) -> void:
	if farewell: return
	if curtain_call:
		curtain_call.advance(self,dt)
		return
	if menu:
		if menu_active(): opener.tick(self,dt)
		else: body.set_physics_process(false)
		return
	if not can_perform(): return
	_area()
	if show_run.live(): show_run.tick(dt * stage_rate)
	else:
		show_run.reception.tick(show_run,dt*stage_rate)
		if not props.room: tasks.observe(dt * stage_rate)


func _process(dt: float) -> void:
	if farewell:
		farewell.advance(dt)
		return
	dt *= stage_rate
	if _travel > 0: _glide(dt)
	if not _pending.is_empty():
		if _pending not in ["start","bill"] or marquee.tear>=1 or _break:
			if wipe==0: sound.cue("curtain")
			wipe = minf(1, wipe + dt / 0.74)
		if wipe >= 0.5 and not _break:
			_break = true
			if _pending=="perform":
				_rehearse()
				show_run.begin()
			elif _pending=="bill":
				show_run.state = "bill"
				opener.start(body)
				marquee.torn = ""
				say("",0)
				$Title.hide()
				pointer.reset_selection()
			elif _pending=="restart": _read_again()
			elif _pending=="leave_bill" and menu:
				show_run.state = ""
				say("别紧张。台下才八百双眼睛。",86400)
				$Title.show()
			elif _pending == "start":
				_rehearse()
				sound.cue("bow")
			else: _show_menu()
		if wipe >= 1: _pending = ""
	if not guide and not intermission:
		time += dt
		assistance = maxf(0, assistance - dt)
		reveal.advance(dt)
		speech_left -= dt
		if speech_left <= 0 and not subtitle.is_empty(): say("",0)
		if menu:
			marquee.advance(dt)
			if menu_active():
				body.set_physics_process(opener.rise==null)
		else:
			if can_perform() and pointer.owner_id == Pointer.NONE and show_run.state not in ["door","invited"]:
				var goal := clampf((body.rig.position.x - 900.0) * Props.SPAN / 1052.0, 0, Props.SPAN)
				_scroll_to(lerpf(scroll, goal, 1-exp(-10*dt)))
			flies.advance()
			$Sun.rotation = time*0.087
			var x := body.rig.position.x + body.position.x
			$Sun.position.x = lerpf($Sun.position.x, x, 1.0-exp(-8*dt))
			$Pool.position.x = x
			var reach := x + 120
			if partner.body.fallen and partner.body.rig.position.x + partner.position.x > 810:
				reach = 1600
			# 搭档只将排练单推向右幕边，完整收起仍由玩家和道具触发。
			var ticket_rest := 1148.0
			if not props.room:
				var partner_x: float = partner.body.rig.position.x + partner.position.x
				ticket_rest += 60.0*smoothstep(962,1032,partner_x)
			for item in props.items:
				var screen_x: float = item.position.x - scroll
				var bottom := 335 if props.room else 579
				if screen_x > 1100 and screen_x < 1510 and item.position.y - item.extent().y < bottom: reach = 1600
			for p in body.controls: reach = maxf(reach, p.x + body.position.x + 82)
			if pointer.selected >= 0: reach = maxf(reach, pointer.point.x - scroll + 90)
			ticket_x = move_toward(ticket_x, 1650 if reach >= 1140 else ticket_rest, 3200*dt)
			for i in 4:
				if (props.done[i] if props.room else tasks.done[i]): hud.strikes[i] = minf(1,hud.strikes[i] + dt * 3.2)
	$StagePaper.queue_redraw()
	$House.refresh()
	hud.self_modulate.a = 1.0 - smoothstep(0.02,0.35,$House.cover)
	hud.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if farewell: return
	if event.is_action_pressed("ui_cancel") and show_run.state=="review":
		activate("leave_bill")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and menu and (guide or show_run.state=="bill"):
		pointer.cancel()
		activate("close" if guide else "leave_bill")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and show_run.live() and not detail.visible and _pending.is_empty():
		pointer.cancel()
		_intermit(not intermission)
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if farewell: return
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_exit_show()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		pointer.cancel()
		if detail.visible:
			detail.close()
			return
		if show_run.state in ["bill","review"]: activate("leave_bill")
		elif show_run.live(): _intermit(not intermission)
		else: activate("close" if guide else ("exit" if menu else "menu"))
