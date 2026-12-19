extends Control
## 只在画布内转发手势，保留原舞台的长按选点、旋钮、拖动马达及特写命中。
const Performer = preload("res://theatre/performer.tscn")
const Catalog = preload("res://workshop/assets/catalog.gd")
const Icon = preload("res://theatre/action_icon.gd")
const Pointer = preload("res://theatre/pointer.gd")
const Mirror = preload("res://theatre/face_view.gd")
const INK := Color("161a21")
const GOLD := Color("ffbf39")
const PAPER := Color("fff0bf")
const JADE := Color("85d8c4")

# 不向整个游戏注册 _input，也不接管全局光标。
class LocalPointer extends Pointer:
	func _ready() -> void:
		bind_performer(get_node("../Performer"))
		set_process_input(false)

	func handle_bounds() -> Rect2:
		var host := get_parent() as Node2D
		var window := host.get_parent() as Control
		var local := host.transform.affine_inverse()
		return Rect2(local*Vector2.ZERO,window.size/host.scale).grow(-32)

class Paper extends Node:
	func on_shelf(_at: Vector2) -> bool: return false

class Rehearsal extends Node2D:
	var time := 0.0
	var assistance := 0.0
	var menu := false
	var show_run = self
	var state := ""
	var room = self
	var dance = null
	func direction() -> String: return ""
	func dancing() -> bool: return false
	var hud: Node
	var props = self
	var detail: Detail
	func can_pose() -> bool: return true
	func command_at(_at: Vector2) -> String: return ""
	func nearby(_part: int) -> bool: return false
	func offer(_part: int) -> void: pass
	func clear_offer() -> void: pass
	func _init() -> void:
		# Pointer 只需要特写的开关，不应把舞台自身的 visible 当作特写。
		detail = Detail.new()
		add_child(detail)
		var paper := Paper.new()
		paper.name = "StagePaper"
		add_child(paper)
	class Detail extends Node:
		var visible := false
		var finger := Pointer.NONE
		func cancel() -> void: finger = Pointer.NONE

signal joint_tapped(index:int)
var marked_joint:=-1
var joint_rules:Dictionary
var badges:=Node2D.new()
var stage := Rehearsal.new()
var body: Catalog.Sample.Body = Performer.instantiate()
var pointer := LocalPointer.new()
var mirror := Mirror.new()
var marks := preload("res://theatre/actor_handles.gd").new()
var face_rule: Resource
var _tracking := false
var _home := 0.0
var ghost := Node2D.new()
var model := PackedVector2Array()
var face_mode := false
var mirrored := false
var show_target := true

func _ready() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	add_child(stage)
	stage.add_child(ghost)
	ghost.draw.connect(_draw_ghost)
	stage.add_child(body)
	pointer.name = "Pointer"
	stage.add_child(pointer)
	stage.add_child(mirror)
	mirror.bind(body.rig,stage)
	mirror.set_process(false)
	mirror.get_child(0).mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(marks)
	stage.hud = marks
	mouse_exited.connect(func(): pointer.hover = -1)
	marks.z_index = 100
	stage.add_child(badges)
	badges.z_index=101
	badges.draw.connect(_draw_rules)
	resized.connect(_layout)
	visibility_changed.connect(cancel_drag)
	set_mode(false)

func set_mode(face: bool) -> void:
	cancel_drag()
	face_mode = face
	stage.menu = face
	mirror.visible = face
	marks.visible = not face
	face_rule = null
	mirror.reference_rule = null
	model.clear()
	body.visible = not face
	body.set_physics_process(not face)
	pointer.set_physics_process(not face)
	mirrored = false
	reset()
	_layout()

func reset() -> void:
	cancel_drag()
	body.reset_pose()
	pointer.reset_selection()
	_home = body.controls[10].x
	stage.assistance = 1.5
	body.rig.expression.reset()

func reference(data: Dictionary) -> void:
	if face_mode:
		face_rule = null if data.has("mood") else Catalog.face_rule(data.face,mirrored)
	else:
		model = Catalog.unpack(data.points)
		if mirrored: model = Catalog.Session.Eval.mirror(model)
	ghost.queue_redraw()

func _layout() -> void:
	if not is_node_ready(): return
	var extent := Vector2(1000,810) if face_mode else Vector2(876,748)
	stage.scale = Vector2.ONE*minf(size.x/extent.x,size.y/extent.y)
	queue_redraw()
	stage.position = size/2 - stage.scale*(Vector2(0,18) if face_mode else Vector2(_home,391))

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	if not face_mode and int(stage.time*24)!=int((stage.time+dt)*24): queue_redraw()
	stage.time += dt
	stage.assistance = maxf(0,stage.assistance-dt)
	if face_mode:
		mirror.reference_rule = face_rule if show_target else null
		mirror._process(dt)
		mirror.queue_redraw()
	elif pointer.owner_id==Pointer.NONE and absf(_home-body.controls[10].x)>0.1:
		_home = lerpf(_home,body.controls[10].x,1.0-exp(-dt*9))
		_layout()
	marks.queue_redraw()
	if not face_mode: badges.queue_redraw()
	ghost.queue_redraw()

func _draw() -> void:
	if size.x<=0 or size.y<=0: return
	var floor_y := stage.position.y+stage.scale.y*688
	preload("res://workshop/ui/stage_print.gd").stage(self,floor_y,face_mode,stage.time)

# A bar denotes support, an upward chevron denotes clearance. Keep the grip free.
func _draw_rules() -> void:
	if face_mode or joint_rules.is_empty() or not pointer.choices.is_empty(): return
	for i in Catalog.CONTACTS:
		var ground:bool=i in joint_rules.required
		if not ground and i in joint_rules.allowed: continue
		var pos:Vector2=body.controls[i]+Vector2(-46 if i%2==0 else 46,-34)
		var color:=JADE if ground else Color("ff886b")
		badges.draw_circle(pos,16,INK,true,-1,true)
		badges.draw_circle(pos,14,color,false,2,true)
		if ground:
			badges.draw_line(pos-Vector2(8,-5),pos+Vector2(8,5),color,3,true)
			badges.draw_line(pos+Vector2(0,-7),pos+Vector2(0,2),color,4,true)
		else:
			badges.draw_polyline(PackedVector2Array([pos+Vector2(-7,4),pos-Vector2(0,5),pos+Vector2(7,4)]),color,3,true)
	if marked_joint>=0 and marked_joint<body.controls.size():
		badges.draw_circle(body.controls[marked_joint],30,GOLD,false,3,true)

func _draw_ghost() -> void:
	if face_mode or model.is_empty() or not show_target: return
	ghost.draw_set_transform(Vector2(body.controls[10].x,0))
	Icon.draw(ghost,model,4,Color("4c9d94"))
	Icon.draw(ghost,model,0,Color("306665"))

func cancel_drag() -> void:
	if not pointer.is_node_ready(): return
	_tracking = false
	mouse_default_cursor_shape = CURSOR_ARROW
	pointer.cancel()
	mirror.cancel()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]: cancel_drag()

func _gui_input(e: InputEvent) -> void:
	if e.device==InputEvent.DEVICE_ID_EMULATION: return
	if e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT: return
	if not (e is InputEventMouse or e is InputEventScreenTouch or e is InputEventScreenDrag): return
	var id: int = Pointer.MOUSE if e is InputEventMouse else e.index
	var p: Vector2 = stage.transform.affine_inverse()*e.position
	var button := e is InputEventMouseButton or e is InputEventScreenTouch
	if not face_mode:
		if not button: pointer.move(id,p)
		elif e.pressed and not e.canceled: pointer.press(id,p)
		else:
			var joint:=pointer.selected
			var tapped:bool=pointer.owner_id==id and joint>=0 and not e.canceled and not pointer.adjusting and body.held<0 and pointer.choices.is_empty() and p.distance_to(pointer.start)<pointer.threshold
			pointer.release(id,p,e.canceled)
			if tapped: joint_tapped.emit(joint)
	elif button and e.pressed and not e.canceled:
		if stage.detail.finger!=Pointer.NONE: return
		stage.detail.finger = id
		mirror.press(p)
	elif stage.detail.finger==id:
		if not button or not e.canceled: mirror.move(p)
		if button:
			mirror.cancel()
			stage.detail.cancel()
	if button:
		if e.pressed:
			_tracking = (mirror.selected>=0 if face_mode else pointer.selected>=0)
			if _tracking: stage.assistance = 0.0
		elif _tracking and pointer.owner_id==Pointer.NONE and stage.detail.finger==Pointer.NONE:
			_tracking = false
	mouse_default_cursor_shape = CURSOR_DRAG if _tracking else CURSOR_ARROW
	accept_event()
