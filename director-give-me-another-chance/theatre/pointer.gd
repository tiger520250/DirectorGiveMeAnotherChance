extends Node
## 首个有效指针独占一次手势，鼠标与触摸统一为舞台坐标。
const Body = preload("res://theatre/body.gd")
const NONE := -10
const MOUSE := -1
## 基础拾取半径（舞台像素），触屏适当扩大。
@export_range(24, 80) var radius := 48.0
## 超过此距离才开始拖动，避免一次点击改变姿态。
@export_range(1, 16) var threshold := 5.0
var owner_id := NONE
var selected := -1
var hover := -1
var choices: Array[int] = []
var start := Vector2.ZERO
var point := Vector2.ZERO
var command := ""
var context_open := false
var body: Body
@export var hold_seconds := 0.35
@export var dwell_seconds := 0.22
const OPTION_RADIUS := 39.0
var focused := -1
var candidate := -1
var dwell := 0.0
var adjusting := false
var _elapsed := 0.0
var _confirmed := false
var _pending: Array[int] = []
var _pivot := Vector2.ZERO


var _desktop_cursor := false

func _exit_tree() -> void:
	if _desktop_cursor:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_DRAG]:
			Input.set_custom_mouse_cursor(null, shape)

func _ready() -> void:
	_desktop_cursor = not OS.has_feature("android") and DisplayServer.get_name() != "headless"
	if _desktop_cursor:
		Input.set_custom_mouse_cursor(preload("res://theatre/art/cue.png"), Input.CURSOR_ARROW, Vector2(16,16))
		Input.set_custom_mouse_cursor(preload("res://theatre/art/cue.png"), Input.CURSOR_POINTING_HAND, Vector2(16,16))
		Input.set_custom_mouse_cursor(preload("res://theatre/art/grip.png"), Input.CURSOR_DRAG, Vector2(16,16))
	bind_performer(get_node("../Performer"))

func _stage_offset() -> Vector2:
	# An ensemble actor is nested under a driver, while a pose editor and the
	# main stage own their performer directly. Convert to the pointer host.
	if body.get_parent()==get_parent(): return body.position
	return get_parent().to_local(body.global_position)

func bind_performer(next:Body, release_drag:=true) -> void:
	if is_instance_valid(body):
		cancel(release_drag)
		body.stumbled.disconnect(reset_selection)
		body.pose_reset.disconnect(reset_selection)
	body=next
	reset_selection()
	body.stumbled.connect(reset_selection)
	body.pose_reset.connect(reset_selection)


var shelf_id:=NONE
var shelf_start:=0.0
var shelf_key:=""
var swiping:=false

func _slide(x:float) -> void:
	var catalog=get_parent().show_run.catalog
	var dx:=x-shelf_start
	if absf(dx)>9: swiping=true
	if swiping: catalog.drag=clampf(dx,-catalog.STEP,catalog.STEP)

func _input(event: InputEvent) -> void:
	if _desktop_cursor and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		Input.set_default_cursor_shape(Input.CURSOR_DRAG if event.pressed else Input.CURSOR_ARROW)
	if get_parent().room and get_parent().room.locked(): return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var show = get_parent().get("workshop_run")
	if show and owner_id == NONE and (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag) and show.over_tools(event.position): return
	var panel = get_parent().drag_tuning
	if panel and panel.visible and owner_id == NONE and (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag):
		if panel.get_global_rect().has_point(event.position) or get_viewport().gui_is_dragging(): return
	var t := body.get_global_transform_with_canvas().affine_inverse()
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:
		if shelf_id==NONE and get_node("../StagePaper").on_shelf(t*event.position+_stage_offset()):
			get_parent().show_run.catalog.shift(-1 if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_LEFT] else 1)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press(MOUSE, t * event.position)
		else:
			release(MOUSE, t * event.position, event.canceled)
	elif event is InputEventMouseMotion:
		move(MOUSE, t * event.position)
	elif event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			press(event.index, t * event.position)
		else:
			release(event.index, t * event.position, event.canceled)
	elif event is InputEventScreenDrag:
		move(event.index, t * event.position)


func reset_selection() -> void:
	context_open = false
	focused = -1
	_clear()


func press(id: int, p: Vector2) -> void:
	if shelf_id!=NONE: return
	if owner_id==NONE and get_node("../StagePaper").on_shelf(p+_stage_offset()):
		shelf_id=id
		shelf_start=p.x
		swiping=false
		shelf_key=get_parent().command_at(p+_stage_offset())
		return
	if get_parent().detail.visible:
		get_parent().detail.press(id, p + _stage_offset())
		return
	if owner_id != NONE: return
	point = p
	hover = -1
	start = p
	command = get_parent().command_at(p + _stage_offset())
	# 道具与手重叠时，轻点进入特写，拖动仍操控演员。
	if (command.is_empty() or command in ["enter","bag"] or command.begins_with("inspect_")) and get_parent().can_pose():
		context_open = false
		if has_adjuster() and p.distance_to(adjuster()) < (32 if id != MOUSE else 25):
			adjusting = true
			selected = focused
			_pivot = body.controls[selected]
		else:
			_pending = _matches(p, id != MOUSE)
			selected = _pending.front() if not _pending.is_empty() else -1
		if selected >= 0:
			if get_parent().menu: get_parent().opener.take_over(body)
			else: get_parent().props.clear_offer()
		else:
			focused = -1
	if selected >= 0 or not command.is_empty(): owner_id = id


func over_actor(p: Vector2) -> bool:
	return (has_adjuster() and p.distance_to(adjuster())<32) or not _matches(p,true).is_empty()


func _matches(p: Vector2, touch: bool) -> Array[int]:
	var found: Array[int] = []
	var scores := {}
	for i in body.controls.size():
		var d := p.distance_to(body.controls[i])
		var reach := radius + (10 if touch else 0) + (16 if i == Body.HEAD else 0)
		if d > reach: continue
		# 点在脸上时优先头部。精确落在控制点时仍可抓住关节。
		var score := d
		if i == Body.HEAD and body.over_art(body.neck, p): score = maxf(5, d - 22)
		if d < 1: score = d
		if i == focused and d <= 24: score = maxf(0.5,score-7.0)
		scores[i] = score
		found.append(i)
	found.sort_custom(func(a,b): return scores[a] < scores[b])
	if found.is_empty() and body.can_grip_fallen_core():
		var chest_point := body.chest.to_local(body.to_global(p))
		if Rect2(-58,-142,116,166).has_point(chest_point):
			found.append(Body.HIP if chest_point.y > -32 else Body.CHEST)
	return found


func handle_bounds() -> Rect2:
	return Rect2(156,143,1288,530)

func marker(i: int) -> Vector2:
	var columns := mini(4, choices.size())
	var row := floori(float(i) / columns)
	var count := mini(columns, choices.size() - row * columns)
	var margin := 185.0 + (columns-1)*46
	var bounds := handle_bounds()
	var x := clampf(start.x, bounds.position.x+margin-156-_stage_offset().x, bounds.end.x-margin+156-_stage_offset().x)
	return Vector2(x + (i % columns - (count-1)*0.5)*92, start.y + (98 + row*90)*(-1 if start.y > 408 else 1))


func has_adjuster() -> bool:
	return focused >= 0 and focused < Body.HEAD


# 为旋钮留出空间，不盖住相邻控制点。
func adjuster() -> Vector2:
	var pos := body.controls[focused]
	var best := -INF
	var result := pos
	for j in 12:
		var offset := Vector2(76 if focused%2 else -76, 0).rotated(j * PI / 6)
		var q := pos + offset
		if not handle_bounds().has_point(q + _stage_offset()): continue
		var stage = get_parent()
		if stage.show_run.state in ["door","invited"] and q.distance_to(stage.get_node("Door").KNOCKER)<82: continue
		var score := 65.0
		for other in body.controls: score = minf(score, other.distance_to(q))
		if score > best:
			best = score
			result = q
	return result if best > -INF else pos + Vector2.UP*76


func _physics_process(dt: float) -> void:
	if selected < 0 or adjusting or _confirmed or body.held >= 0: return
	if not get_parent().can_pose(): return
	if choices.is_empty():
		if _pending.size() < 2: return
		_elapsed += dt
		if _elapsed >= hold_seconds: choices.assign(_pending)
		return
	var index := -1
	for j in choices.size():
		if point.distance_to(marker(j)) <= OPTION_RADIUS:
			index = j
			break
	if candidate != index:
		candidate = index
		dwell = 0.0
	if candidate < 0: return
	dwell += dt
	if dwell < dwell_seconds: return
	command = ""
	selected = choices[candidate]
	focused = selected
	_confirmed = true
	choices.clear()
	start = point


func move(id: int, p: Vector2) -> void:
	if shelf_id==id:
		_slide(p.x)
		return
	if get_parent().detail.visible:
		get_parent().detail.move(id, p + _stage_offset())
		return
	if owner_id == NONE and id == MOUSE:
		point = p
		hover = -1
		if get_parent().can_pose() and get_parent().command_at(p + _stage_offset()).is_empty():
			var hits := _matches(p, false)
			if not hits.is_empty(): hover = hits[0]
		return
	if owner_id != id: return
	point = p
	if selected < 0: return
	if not choices.is_empty():
		if candidate >= 0 and p.distance_to(marker(candidate)) > OPTION_RADIUS:
			candidate = -1
			dwell = 0.0
		return
	var slop := maxf(threshold, 10) if id != MOUSE and not _confirmed and _pending.size() > 1 else threshold
	if body.held < 0 and start.distance_to(p) >= slop:
		command = ""
		body.begin(selected, start)
	if body.held < 0: return
	if adjusting:
		body.adjust((start - _pivot).angle_to(p - _pivot), p.x - start.x)
	elif selected == Body.ELBOW or selected == Body.ELBOW + 1:
		# 手肘绕肩转动时，手掌会放大起拖阈值。逐渐补回这段行程，不给后续拖动加延迟。
		var delta := p - start
		var remaining := clampf((5.0 * slop - delta.length()) / (4.0 * slop), 0.0, 1.0)
		var take_up := minf(delta.length(), slop * remaining * remaining)
		body.aim_drag(p - delta.normalized() * take_up)
	else:
		body.aim_drag(p)


func release(id: int, p: Vector2, cancelled := false) -> void:
	if shelf_id==id:
		_slide(p.x)
		shelf_id=NONE
		var catalog=get_parent().show_run.catalog
		if cancelled or swiping:
			var steps:=roundi((shelf_start-p.x)/catalog.STEP)
			if steps==0 and absf(p.x-shelf_start)>36: steps=signi(int(shelf_start-p.x))
			catalog.shift(0 if cancelled else steps)
		elif shelf_key!="" and get_node("../StagePaper").on_shelf(p+_stage_offset()): get_parent().activate(shelf_key)
		return
	if get_parent().detail.visible:
		get_parent().detail.release(id, p + _stage_offset(), cancelled)
		return
	if owner_id != id: return
	# Some devices coalesce the last leg of a drag into the release event.
	# A noisy button-up coordinate must not flush an in-flight throw.
	var final_sample := not cancelled and p.distance_to(point) > 6.0 and (not body.motor.active or body.motor.point.distance_to(body.motor.target) < 2.0)
	if not cancelled: move(id, p)
	var run := command
	if not choices.is_empty(): run = ""
	var accepted := not cancelled and run.is_empty() and selected >= 0 and choices.is_empty()
	if accepted: focused = selected
	if accepted and not adjusting and body.get_parent()!=get_parent(): context_open=true
	if body.held >= 0:
		var part := body.held
		if final_sample and body.motor.active:
			body.complete_sample()
		body.finish(cancelled)
		if accepted and not adjusting and not get_parent().menu and body.get_parent()==get_parent(): get_parent().props.offer(part)
	elif accepted and not adjusting and not get_parent().menu and body.get_parent()==get_parent():
		context_open = true
		if not _confirmed:
			if get_parent().props.nearby(selected): get_parent().props.offer(selected)
	_clear()
	if not cancelled and not run.is_empty() and get_parent().command_at(p + _stage_offset()) == run:
		get_parent().activate(run)


func _clear() -> void:
	hover = -1
	owner_id = NONE
	selected = -1
	command = ""
	choices.clear()
	_pending.clear()
	candidate = -1
	dwell = 0.0
	_elapsed = 0.0
	adjusting = false
	_confirmed = false


func cancel(release_drag:=true) -> void:
	if shelf_id!=NONE:
		shelf_id=NONE
		get_parent().show_run.catalog.shift(0)
	if is_node_ready() and get_parent().detail: get_parent().detail.cancel()
	# A replay can own the limb while the pointer has no gesture to release.
	if release_drag and is_instance_valid(body): body.finish(true)
	_clear()


func _notification(what: int) -> void:
	if _desktop_cursor and what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		cancel()
