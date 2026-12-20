extends Node2D

const SKINS := preload("res://workshop/core/wardrobe.gd").SKINS
const Body = preload("res://theatre/body.gd")
const Props = preload("res://props/prop_room.gd")
const TaskSheet = preload("res://theatre/tasks.gd")
const Pointer = preload("res://theatre/pointer.gd")
const Run = preload("res://plays/performance.gd")
var show_run: Run
var curtain_call: RefCounted
const MENU := {"start": Rect2(304,507,228,94), "bill": Rect2(544,507,228,94), "skin": Rect2(316,621,208,74), "lan": Rect2(542,621,208,74), "audio": Rect2(1282,46,124,68), "exit": Rect2(1420,46,122,68), "workshop":Rect2(1046,46,211,68)}
const STAGE := {"menu": Rect2(48,45,156,68), "lan": Rect2(1062,45,144,68), "skin": Rect2(1220,45,144,68)}
const Room = preload("res://lan/room.gd")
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
var workshop_foyer: Node
const FOYER_PATH:="res://workshop/ui/foyer.gd"
var _foyer_script:Script
var _shelf_ready:=false
var workshop_bill=preload("res://plays/workshop_bill.gd").new()
var workshop_shelf := preload("res://workshop/core/library.gd").new()
var workshop_run: Node
var menu := true
var opener := preload("res://theatre/menu_actor.gd").new()
@onready var flies = $Flies
@onready var marquee = $Marquee
var room: Room
var intermission := false
const Nearby = preload("res://theatre/stage_actions.gd")
var skin_index := 0
var subtitle := ""
var reveal := preload("res://theatre/line_reveal.gd").new()
var audience_speaking := false
var actor_speaking := false
var speech_cards:=preload("res://theatre/speech_cards.gd").new()
signal stage_line(text:String, quick:bool)

func can_chat() -> bool:
	return workshop_run.remote_role!="" and not workshop_run.runner.finished if workshop_run else room!=null and room.admitted

func finish_line(text:String, quick:=false) -> void:
	if quick and (not can_chat() or not speech_cards.valid(text)): return
	speech_cards.put(pointer.body,text,time)
	if not can_chat(): return
	if workshop_run: stage_line.emit(text,quick)
	else: room._send(["stage_line",room.epoch,text,quick])
var offstage := false
var speech_left := 0.0
var time := 0.0
var assistance := 0.0
var ticket_x := 1148.0
var wipe := 0.0
var _pending := ""
var _break := false
const Training = preload("res://actions/session.gd")
var training := false
var scroll := 0.0
var _travel := 0.0
var _distance := 0.0
var _origin := 0.0
var _cargo := {}


var drag_tuning: PanelContainer


func _ready() -> void:
	get_tree().auto_accept_quit = false
	if OS.has_feature("android") or OS.get_cmdline_user_args().has("--mobile-render"):
		# Use the same transform for the stage and hit tests. Skip the framebuffer copy.
		$PaperEdges.hide()
		var window := get_window()
		var ratio := clampf(minf(window.size.x / 1280.0, window.size.y / 720.0), 0.5, 1.0)
		window.content_scale_size = Vector2i(Vector2(1280, 720) * ratio)
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	get_viewport().size_changed.connect(_fit)
	_fit()
	room = Room.new()
	room.name = "LanRoom"
	add_child(room)
	if OS.is_debug_build():
		var tuning_layer := CanvasLayer.new()
		tuning_layer.layer = 110
		add_child(tuning_layer)
		drag_tuning = preload("res://theatre/drag_tuning.gd").new()
		tuning_layer.add_child(drag_tuning)
	tasks.bind(body)
	if not OS.get_cmdline_args().has("--script"): tasks.actions.load_records("user://action_training.cfg")
	tasks.process_physics_priority = 20
	body.stumbled.connect(func():
		if show_run.live():
			show_run.falls += 1
		if not menu and curtain_call==null: show_run.reception.event("fall"))
	tasks.completed.connect(_mark)
	tasks.actions.completed.connect(_board_applause)
	body.hit_floor.connect(func(): sound.cue("thud"))
	body.landed.connect(func(_i,_a,_b): sound.cue("step"))
	_show_menu()


func _fit() -> void:
	transform = preload("res://theatre/house.gd").projection(get_viewport_rect().size)
	$House/OuterDrape.fit(position / scale)


func _show_menu() -> void:
	curtain_call = null
	intermission = false
	pointer.reset_selection()
	sound.music("overture")
	show_run = Run.new(self)
	detail.close()
	body.reading_memory.clear()
	menu = true
	training = false
	$Training.hide()
	body.extension_left = 0
	tasks.enabled = false
	tasks.clear_streak()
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
	$MenuSky.texture = marquee.House.NIGHT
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
	training = false
	body.extension_left = Training.LEFT
	$Training.show()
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
	scroll = clampf(x, body.extension_left, body.extension_right)
	$Training.position.x = -scroll
	body.position.x = -scroll
	props.position.x = -scroll
	partner.position.x = -scroll
	$Wings.position.x = Props.SPAN - scroll
	if workshop_run and is_instance_valid(workshop_run.scenery): workshop_run.scenery.position.x=-scroll
	$Risers.position.x = 100 - scroll


func _area() -> void:
	var x := body.rig.position.x
	var right := x > Props.SEAM + (-40 if props.room else 40)
	var left := body.extension_left<0 and x < 100 + (40 if training else -40)
	if props.room == right and training == left: return
	training = left
	props.room = right
	if show_run.live(): return
	tasks.enabled = not right and not left
	tasks.clear_streak()
	hud.strikes.fill(0.0)


func _shortcut(desk := false, board := -1) -> void:
	if room.coop and room.coop.held:
		say("合抬时要一起走。",2)
		return
	if body.fallen or body.pinned.has(true) or not body.planted(0) or not body.planted(1) or body.kneeling >= 0:
		say("先在平地上站好，再用路牌快移。", 2.5)
		return
	for item in props.items:
		if not item.grips.is_empty() and not item.lifted():
			say("单手只能拖箱，双手抬起再快移。", 2.5)
			return
	var target := 752.0 if props.room or training else 752.0 + Props.SPAN
	if board>=0: target = Training.center(board)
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


func _camera_goal(x: float) -> float:
	if workshop_run and (workshop_run.long_stage or workshop_run.race_view.watching): return workshop_run.camera_goal(x)
	if body.extension_left<0 and x<640:
		return maxf(body.extension_left,(x-752.0)*(1.0-smoothstep(200,640,x)))
	return clampf((x-900)*Props.SPAN/1052.0,0,Props.SPAN)

func _glide(dt: float) -> void:
	_travel = minf(1, _travel + dt / 0.62)
	var t := smoothstep(0, 1, _travel)
	var shift := _distance * t
	_scroll_to(lerpf(_origin, _camera_goal(body.rig.position.x + _distance), t))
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
	return menu and show_run.state in ["", "bill"] and _pending.is_empty()

func can_pose() -> bool:
	if room and room.locked(): return false
	if curtain_call: return curtain_call.released and _pending.is_empty()
	if workshop_run and (workshop_run.race_start.waiting or workshop_run.race_view.watching): return false
	if workshop_run and workshop_run.ensemble.manual=="" and workshop_run.ensemble.performances.has(workshop_run.role): return false
	if room and room.dancing(): return room.dance.can_pose() and _pending==""
	return menu_active() or can_perform()

func can_perform() -> bool:
	if workshop_run and workshop_run.changing_act: return false
	if workshop_run and workshop_run.formal and workshop_run.runner and workshop_run.runner.finished: return false
	return not menu and not intermission and not room.departing() and show_run.state!="review" and _pending.is_empty() and _travel == 0


func add_performer_buttons(out:Dictionary) -> void:
	if body.rig.skin.face: out.face=Rect2(34,376,156,145)
	out.talk=Rect2(34,535,156,129)

func buttons() -> Dictionary:
	if workshop_run and workshop_run.changing_act: return {}
	if room and room.exit_cue and room.exit_cue.can_leave(self): return {"depart":Room.ExitCue.BUTTON}
	if detail.visible: return {}
	if workshop_run and workshop_run.formal and workshop_run.runner.finished:
		return {"menu": Rect2(48,45,205,68), "restart": Rect2(1294,45,244,68)}
	if intermission:
		return {"resume_show":Rect2(609,346,382,82),"mode":Rect2(586,463,205,70),"audio":Rect2(809,463,205,70),"restart":Rect2(586,560,205,70),"menu":Rect2(809,560,205,70)}
	if room and (room.panel_open or room.departing()): return {}
	if room and room.dancing() and room.dance.phase!="opening": return room.dance.buttons()
	if show_run.state in ["bill","review"]:
		var program:Dictionary={} if workshop_bill.from_shelf() else show_run.buttons()
		if show_run.state=="bill":
			if workshop_bill.active(): workshop_bill.buttons(program)
			add_performer_buttons(program)
		return program
	if show_run.live() and show_run.state!="scene":
		var actions := show_run.buttons()
		if show_run.outside(): Nearby.layout(self,actions)
		return actions
	if menu:
		var tickets := MENU.duplicate()
		if room and room.peer and (room.guest or not room.admitted): tickets.erase("workshop")
		add_performer_buttons(tickets)
		if sound.clips.is_empty(): tickets.erase("audio")
		if room and room.guest:
			tickets.erase("start")
			tickets.erase("bill")
			tickets["depart"] = Rect2(319,514,432,82)
		return tickets
	if workshop_run and workshop_run.ensemble.manual!="":
		var actor_tools:={"talk":Rect2(34,535,156,129)}
		if pointer.body.rig.skin.face: actor_tools["face"]=Rect2(34,376,156,145)
		workshop_run.directed_props.buttons(actor_tools)
		return actor_tools
	var targets := STAGE.duplicate()
	if room and room.guest:
		targets.erase("menu")
		targets["depart"] = Rect2(40,45,172,68)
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
			if item.inspectable():
				targets["inspect_" + str(item.name)] = Rect2(33,218 + badges * 152,162,132)
				badges += 1
			var y := 45 if slot == 0 else 123
			var left := x if slot == 0 else maxi(8, x - 206 * (slot - 1))
			targets["drop_" + str(item.name)] = Rect2(left,y,190,62)
			if item.can_turn and not item.shared and slot < 2: targets["turn_" + str(item.name)] = Rect2(left+206,y,176,62)
			slot += 1
	if not show_run.live() and not props.room:
		if training:
			var index := Training.nearest(body.rig.position.x)
			if tasks.actions.station>=0: targets["mirror_board"] = $Training.mirror_rect()
			if index+1<Training.BOARDS.size(): targets["harder"] = Rect2(220,45,166,68)
			if index>0: targets["easier"] = Rect2(403,45,166,68)
			if targets.has("mode"):
				targets["mode"] = Rect2(48,125,156,62)
				for key in targets:
					if key.begins_with("drop_") or key.begins_with("turn_"): targets[key].position.y += 78
		else:
			targets["training"] = Rect2(48,125,156,62) if targets.has("mode") else Rect2(220,45,184,68)
	if show_run.live():
		for key in ["lan","skin","room","desk","mode","menu"]: targets.erase(key)
		targets.merge(show_run.buttons(),true)
	if partner.activities.button_text() in ["接回信","取消接回"]: targets["exchange"] = Rect2(233,210,180,66)
	if room.coop and room.coop.may_read(): targets["read_together"]=Rect2(34,219,162,66)
	Nearby.layout(self,targets)
	if workshop_run and workshop_run.reading.offered():
		targets["read_together"]=Rect2(34,219,162,66) if not targets.keys().any(func(button):return str(button).begins_with("inspect_")) else Rect2(207,219,162,66)
	if workshop_run:
		if workshop_run.formal:
			targets.erase("mode")
			targets.pause_show = Rect2(48,45,156,68)
		if workshop_run.race_view.watching: return {}
		if workshop_run.race_start.waiting:
			targets.clear()
			add_performer_buttons(targets)
			if workshop_run.formal: targets.pause_show = Rect2(48,45,156,68)
			return targets
		workshop_run.entry.buttons(targets)
		workshop_run.satchel.buttons(targets)
		for key in ["menu","room","desk","training","lan","skin","exchange"]: targets.erase(key)
	return targets


func command_at(p: Vector2) -> String:
	if detail.visible: return ""
	if not _pending.is_empty() or _travel > 0: return ""
	var targets := buttons()
	if can_perform() and not body.fallen:
		for item in props.items:
			if not item.inspectable() or not item.visible: continue
			var inspect := "inspect_"+str(item.name)
			if item.fixed:
				if item.distance(p-body.position)<12 or item.detail_tag(to_local(item.global_position),time).grow(6).has_point(p):
					return inspect
			elif targets.has(inspect) and item.touches(p-body.position,3.0): return inspect
	for key in targets:
		if targets.has("near:"+key): continue
		if key in ["enter","bag"] and p.distance_to(targets[key].get_center()) > targets[key].size.x*0.5: continue
		if targets[key].has_point(p): return key
	if intermission or room.dancing(): return ""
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
	if not workshop_run and not menu and not training and ticket_x < 1270:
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
	if workshop_run and workshop_run.formal:
		workshop_run.runner.paused = value
		workshop_run.process_mode = PROCESS_MODE_DISABLED if value else PROCESS_MODE_INHERIT
	pointer.reset_selection()
	body.set_physics_process(can_perform())
	sound.stream_paused = value
	for channel in sound.get_children(): channel.stream_paused = value


func _prepare_shelf() -> void:
	await workshop_shelf.prepare(self)
	_shelf_ready=true

func _open_shelf() -> void:
	workshop_foyer=_foyer_script.new()
	get_tree().root.add_child(workshop_foyer)
	workshop_foyer.open(self,workshop_shelf)

func open_workshop() -> void:
	if is_instance_valid(workshop_foyer) or not menu_active(): return
	if room.peer:
		if room.admitted and not room.guest and room.workshop: room.workshop.browse()
		return
	pointer.cancel()
	_pending="workshop"
	wipe=0
	_break=false
	_shelf_ready=false
	if not _foyer_script: ResourceLoader.load_threaded_request(FOYER_PATH)
	_prepare_shelf.call_deferred()

func activate(key: String) -> void:
	if workshop_run and workshop_run.formal:
		if not can_process(): return
		if key in ["menu", "restart"] and (intermission or workshop_run.runner.finished):
			workshop_run.formal_command.emit(key)
			return
		if key in ["pause_show", "resume_show"] and not workshop_run.runner.finished:
			_intermit(key == "pause_show")
			return
		if workshop_run.runner.finished or (intermission and key not in ["mode", "audio"]): return
	if workshop_run and workshop_run.race_view.watching: return
	if workshop_run and workshop_run.race_start.waiting and key not in ["face","talk"]: return
	if workshop_run and key=="workshop_bag":
		workshop_run.satchel.interact()
		return
	if workshop_run and key=="workshop_door":
		workshop_run.entry.interact()
		return
	if workshop_bill.from_shelf() and is_instance_valid(workshop_foyer):
		if workshop_foyer.program_command(key): return
	if key=="workshop":
		open_workshop()
		return
	if key.begins_with("workshop:") and not room.peer:
		if room.dancing() and room.dance.solo and room.dance.phase=="bill": room.command("story_0")
		if show_run.state=="bill" and menu_active():
			var error:String=workshop_bill.select(self,key.trim_prefix("workshop:"))
			if error!="": say(error,4)
			else: say("",0)
		return
	if key in ["shelf_left","shelf_right"]:
		show_run.catalog.shift(-1 if key=="shelf_left" else 1)
		return
	if workshop_bill.active() and menu_active():
		if key=="perform":
			var problem:String=workshop_bill.launch(self)
			if problem!="": say(problem,4)
			return
		if key in ["turn_page","workshop_cast"]:
			workshop_bill.advance(key)
			return
		if key.begins_with("story_") or key.begins_with("script_") or key=="leave_bill":
			workshop_bill.clear(self)
	if room and room.command(key): return
	if not _pending.is_empty(): return
	if key.begins_with("near:"): key = key.trim_prefix("near:")
	if workshop_run and workshop_run.ensemble.manual!="" and workshop_run.directed_props.command(key): return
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
	if key.begins_with("story_") and show_run.state=="bill":
		var index:=key.trim_prefix("story_").to_int()
		if index in range(show_run.catalog.STORIES.size()):
			show_run.book=show_run.catalog.STORIES[index]
			show_run.page=0
		return
	if menu_active() and show_run.state=="" and key not in ["face","talk"]: marquee.press(key)
	if intermission and key in ["menu","restart"]: _intermit(false)
	if key == "audio":
		sound.enabled = not sound.enabled
		if intermission: sound.stream_paused = true
	if key in ["start","bill"]: sound.cue("tear")
	elif key in ["skin","lan","turn_page"]: sound.cue("paper")
	elif key not in ["pause_show","audio"]: sound.cue("tap")
	match key:
		"pause_show": _intermit(true)
		"resume_show": _intermit(false)
		"face": detail.open_face()
		"talk": detail.open_mouth()
		"room": _shortcut()
		"training": _shortcut(false,0)
		"mirror_board":
			if training and can_perform(): tasks.actions.toggle_mirror()
		"harder": _shortcut(false,Training.nearest(body.rig.position.x)+1)
		"easier": _shortcut(false,Training.nearest(body.rig.position.x)-1)
		"desk": _shortcut(true)
		"enter", "bag", "prompt", "finish": show_run.act(key)
		"turn_page":
			show_run.page = 1-show_run.page
		"start", "menu", "bill", "leave_bill", "restart", "perform":
			if key=="perform" and show_run.state not in ["bill","review"]: return
			_pending = key
			wipe = 0
			_break = false
		"mode":
			props.automatic = not props.automatic
			props.clear_offer()
			say("杯子松手握，家具等金圈满再松手。" if props.automatic else "拖手碰道具，松手后点「握住」。", 3)
		"exchange":
			if partner.activities.letter.guest_hand>=0: partner.activities.exchange()
		"assist":
			if room.coop and props.candidate: room.coop.request(props.candidate,props.hand)
		"read_together":
			if workshop_run and workshop_run.reading.offered(): detail.open(workshop_run.reading.offered())
			elif room.coop and room.coop.may_read(): detail.open(props.get_node("Letter"))
		"take": props.take()
		"skin":
			skin_index = 1 if skin_index == 0 else 0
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


func _board_applause(event:Dictionary) -> void:
	if training and event.station>=0 and not room.guest:
		$House.motion.response.play(self,"small",false)

func _mark(index: int) -> void:
	var all_done := not tasks.done.has(false)
	sound.cue("bow" if all_done else "tick")
	say("四项全过！继续即兴，舞台归你。" if all_done else PRAISE[index], 3.2)


func say(line: String, seconds: float, actor := false, deliver := true) -> void:
	if actor:
		if menu:
			sound.cue("actor")
			if deliver and room and room.admitted: room._send(["warmup",room.epoch,line.left(16)])
		elif room and room.dancing():
			sound.cue("actor")
			if deliver: room.dance.voice(line)
		elif deliver and room and room.admitted and room.guest:
			room._send(["voice",room.epoch,line])
		elif not deliver: sound.cue("actor")
		elif workshop_run:
			sound.cue("actor")
			workshop_run.spoken(line)
		elif show_run.live(): show_run.voice(line)
		elif line=="信给你": partner.activities.exchange()
		else:
			sound.cue("actor")
			partner.hear(line)
	if workshop_run: workshop_run.caption_source = ""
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


func _exit_show(shared := false) -> void:
	if farewell: return
	if not shared:
		if room.admitted:
			room.depart(true)
			return
		room.leave(false)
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

func _observe_actions(dt: float) -> void:
	if room.dancing() and room.dance.race: room.dance.race.constrain()
	elif workshop_run: return
	elif show_run.state in ["door","invited"]:
		body.wall.set_gate($Door.KNOCKER.x+$Door.CENTER_OFFSET)
		var push:=0.0
		for part in [body.HIP,body.CHEST,body.HEAD]: push=maxf(push,body.wall.penetration(body.controls[part],part))
		if push>0.01: body.translate_pose(-push)
	else: body.wall.set_gate(INF)
	if not farewell and not room.dancing() and can_perform() and not show_run.live() and not props.room and not detail.visible:
		tasks.observe(dt*stage_rate,training,pointer.owner_id!=Pointer.NONE)

func _physics_process(dt: float) -> void:
	if farewell or room.departing(): return
	if curtain_call:
		curtain_call.advance(self,dt)
		return
	if menu:
		if menu_active(): opener.tick(self,dt)
		else: body.set_physics_process(false)
		return
	if not can_perform() or room.dancing(): return
	if workshop_run: return
	_area()
	if show_run.live(): show_run.tick(dt * stage_rate)
	else:
		show_run.reception.tick(show_run,dt*stage_rate)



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
		if _pending=="workshop" and wipe>=0.5:
			wipe=0.5
			if not _foyer_script:
				var status:=ResourceLoader.load_threaded_get_status(FOYER_PATH)
				if status==ResourceLoader.THREAD_LOAD_LOADED: _foyer_script=ResourceLoader.load_threaded_get(FOYER_PATH)
				elif status!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					_pending=""
					wipe=0
					say("剧本工坊加载失败",3)
			if _shelf_ready and _foyer_script:
				_pending=""
				wipe=0
				_open_shelf()
				return
		elif wipe >= 0.5 and not _break:
			_break = true
			if room.dancing(): room.dance.change_scene(_pending)
			elif _pending=="perform":
				_rehearse()
				show_run.begin()
			elif _pending=="bill":
				if not room.peer: workshop_shelf.refresh()
				show_run.catalog.set_library([] if room.peer else workshop_shelf.entries.values())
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
				if room.guest: body.reset_pose(968.0)
				sound.cue("bow")
			else: _show_menu()
		if wipe >= 1: _pending = ""
	if not intermission:
		time += dt
		assistance = maxf(0, assistance - dt)
		reveal.advance(dt)
		speech_left -= dt
		if speech_left <= 0 and not subtitle.is_empty(): say("",0)
		if menu:
			marquee.advance(dt)
			if menu_active():
				body.set_physics_process(opener.rise==null and not room.departing())
		elif room.dancing():
			flies.advance()
			$Sun.rotation=time*0.087
			$Sun.position.x=800
			$Pool.position.x=800
		else:
			var follow_bow: bool = curtain_call != null and workshop_run != null and workshop_run.long_stage and can_pose()
			if (can_perform() or follow_bow) and pointer.owner_id == Pointer.NONE and show_run.state not in ["door","invited"]:
				var goal := _camera_goal(body.rig.position.x)
				_scroll_to(lerpf(scroll, goal, 1-exp(-10*dt)))
				# 谢幕后不再推进剧本，搭档只跟随镜头平移。
				if follow_bow:
					for npc in workshop_run.ensemble.drivers.values(): npc.position.x = body.position.x
			flies.advance()
			$Sun.rotation = time*0.087
			var focus_body=body
			var observing:bool=workshop_run!=null and workshop_run.race_view.watching
			if observing: focus_body=workshop_run.ensemble.actors.get(workshop_run.remote_role,body)
			var x:float=focus_body.rig.position.x-scroll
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
				var where:Vector2=item.position
				if observing:
					var id=workshop_run.items.find_key(item)
					if workshop_run.copies.samples.has(id): where=workshop_run.copies.samples[id].point
				var screen_x:float=where.x-scroll
				var bottom := 335 if props.room else 579
				if screen_x > 1100 and screen_x < 1510 and where.y - item.extent().y < bottom: reach = 1600
			for p in focus_body.controls: reach = maxf(reach, p.x-scroll+82)
			if pointer.selected >= 0: reach = maxf(reach, pointer.point.x - scroll + 90)
			ticket_x = move_toward(ticket_x, 1650 if reach >= 1140 else ticket_rest, 3200*dt)
			for i in 4:
				if (props.done[i] if props.room else tasks.done[i]): hud.strikes[i] = minf(1,hud.strikes[i] + dt * 3.2)
	if menu or $StagePaper.visible:
		$StagePaper.visible = menu
		$StagePaper.queue_redraw()
	_refresh_curtain()

func _refresh_curtain() -> void:
	$House.refresh()
	hud.self_modulate.a = 1.0 - smoothstep(0.02,0.35,$House.cover)
	hud.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if room and room.panel_open: return
	if farewell: return
	if detail.visible and event.is_action_pressed("ui_cancel"):
		detail.close()
		get_viewport().set_input_as_handled()
		return
	if room.dancing() and event.is_action_pressed("ui_cancel"):
		activate("dance_home")
		return
	if event.is_action_pressed("ui_cancel") and workshop_run and workshop_run.formal:
		_formal_back()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and show_run.state=="review":
		activate("leave_bill")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and menu and show_run.state=="bill":
		pointer.cancel()
		activate("leave_bill")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and show_run.live() and not detail.visible and _pending.is_empty():
		pointer.cancel()
		_intermit(not intermission)
		get_viewport().set_input_as_handled()

func _formal_back() -> void:
	if not can_process() or workshop_run.changing_act: return
	pointer.cancel()
	if workshop_run.runner.finished: activate("menu")
	else: _intermit(not intermission)

# 编辑器的嵌入视图可能只被隐藏，后台游戏仍会继续播放循环配乐。
var _muted_on_blur := false

func _background_audio(background: bool) -> void:
	var bus := AudioServer.get_bus_index("Master")
	if background:
		if AudioServer.is_bus_mute(bus): return
		_muted_on_blur = true
	elif _muted_on_blur:
		_muted_on_blur = false
	else: return
	AudioServer.set_bus_mute(bus, background)

func _quit_window() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)
	get_tree().quit()

func _request_window_close() -> void:
	# 等嵌套试演先交还编辑器，再显示原有的未保存确认框。
	if is_instance_valid(workshop_foyer) and is_instance_valid(workshop_foyer.editor):
		var desk = workshop_foyer.editor
		if desk.doc.dirty or is_instance_valid(desk.studio._layer):
			if desk.confirm.visible: desk.confirm.hide()
			desk._ask("退出游戏将放弃尚未保存的修改。", _quit_window, true)
			return
	_quit_window()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN] and is_inside_tree():
		if OS.has_feature("editor") and get_tree().current_scene == self:
			_background_audio(what == NOTIFICATION_APPLICATION_FOCUS_OUT)
		return
	# 系统关窗由主场景统一处理。游戏内退场、安卓返回和独立试演各走原流程。
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and get_tree().current_scene == self:
		_request_window_close.call_deferred()
		return
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST] and is_instance_valid(workshop_bill.public_show): return
	if is_instance_valid(workshop_foyer) and what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_WM_GO_BACK_REQUEST]:
		workshop_foyer.back(what==NOTIFICATION_WM_GO_BACK_REQUEST)
		return
	if workshop_run and what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_WM_GO_BACK_REQUEST]:
		if detail.visible and what==NOTIFICATION_WM_GO_BACK_REQUEST: detail.close()
		elif workshop_run.formal and what == NOTIFICATION_WM_GO_BACK_REQUEST: _formal_back()
		else: workshop_run.leave_requested.emit()
		return
	if room and room.exit_cue and what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_WM_GO_BACK_REQUEST]:
		room.exit_cue.request(room,what==NOTIFICATION_WM_CLOSE_REQUEST)
		return
	if farewell: return
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_exit_show()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		pointer.cancel()
		if detail.visible:
			detail.close()
			return
		if room.dancing(): activate("dance_home")
		elif show_run.state in ["bill","review"]: activate("leave_bill")
		elif show_run.live(): _intermit(not intermission)
		else: activate("exit" if menu else "menu")
