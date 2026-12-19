@tool
extends HBoxContainer
## 从道具架点取或拖到台上。拖动中只画样品，松手才写入剧本。
const Opening=preload("res://workshop/core/opening.gd")
const Print=preload("res://workshop/ui/prop_print.gd")
const Ticket=preload("res://workshop/ui/ticket_print.gd")
const Art=preload("res://workshop/ui/playbill_art.gd")
var plan:Control
var _source:Button
var _pointer:=-2
var _gesture:=preload("res://workshop/ui/workshop_gesture.gd").new()
signal place(kind:String,where:Vector2)

func install(view:Control) -> void:
	plan=view
	add_theme_constant_override("separation",4)
	for kind in Opening.TITLES:
		var b:=Button.new()
		b.name=kind
		b.text=Opening.TITLES[kind]
		b.tooltip_text="点击添加%s，或拖到舞台上"%b.text
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		b.clip_text=true
		b.mouse_default_cursor_shape=CURSOR_DRAG
		b.set_meta(&"cue","step")
		Ticket.choice(b,false)
		b.add_theme_font_size_override("font_size",17)
		for state in ["normal","hover","pressed","hover_pressed"]:
			var paper:=b.get_theme_stylebox(state)
			paper.content_margin_top=53
			paper.content_margin_bottom=9
		b.draw.connect(func(): Print.icon(b,kind,Vector2(b.size.x/2,29),minf(45,b.size.x-6)))
		b.gui_input.connect(_input_from.bind(b))
		b.pressed.connect(func():
			if not _gesture.moved: place.emit(kind,Vector2.INF))
		add_child(b)
	visibility_changed.connect(_unfold)

func _unfold() -> void:
	if not is_visible_in_tree():
		_cancel()
		return
	for b in get_children(): Art.unfold(b,b.get_index()*0.038)

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT: _cancel()

func _cancel() -> void:
	if _source==null: return
	_source=null
	_pointer=-2
	plan.clear_sample()
	_gesture.moved=false

func _input_from(ev:InputEvent,b:Button) -> void:
	if ev is InputEventKey and ev.keycode==KEY_ESCAPE:
		_cancel()
		return
	var touch:=ev is InputEventScreenTouch or ev is InputEventScreenDrag
	if not touch and not ev is InputEventMouse: return
	var button:=ev is InputEventMouseButton or ev is InputEventScreenTouch
	if ev is InputEventMouseButton and ev.button_index!=MOUSE_BUTTON_LEFT: return
	var id:int=ev.index if touch else -1
	var at:Vector2=plan.get_global_transform().affine_inverse()*b.get_global_transform()*ev.position
	if button and ev.pressed and not ev.canceled and not _source:
		_pointer=id
		_source=b
		_gesture.begin(at,touch)
	if _pointer!=id or b!=_source: return
	if button and not ev.pressed:
		if not ev.canceled and _gesture.moved:
			var pos:Vector2=plan.sample_at(b.name,at)
			if pos.is_finite(): place.emit(b.name,pos)
		_cancel()
	elif not button and _gesture.crossed(at): plan.sample_at(b.name,at)
