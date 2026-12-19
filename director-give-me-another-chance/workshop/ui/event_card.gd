@tool
extends GraphNode
## The port and its hit target stay fixed during animation; only the ink moves.
const Palette = preload("res://workshop/ui/workshop_skin.gd")
const Art = preload("res://workshop/ui/playbill_art.gd")
const Ticket = preload("res://workshop/ui/ticket_print.gd")
const WIDTH := 286
var number:=0
var hover_slot := -1
var receiving := false
var pulse := 0.0
var pulse_tween: Tween
var _entrance: Tween
var _stamp:=0.0

func arrive() -> void:
	if Engine.is_editor_hint(): return
	if _entrance: _entrance.kill()
	modulate.a=0.0
	_entrance=create_tween()
	_entrance.tween_interval(minf(0.17,0.042*(number-1)))
	_entrance.tween_property(self,"modulate:a",1.0,0.16)
	_entrance.parallel().tween_method(_imprint,0.0,1.0,0.42)

func _imprint(t:float) -> void:
	_stamp=sin(PI*t)
	# 只伸缩纸张边缘，字和接口的命中区域始终留在原位。
	var edge:=10.0*cos(t*PI*2.6)*pow(1.0-t,3.0)
	for suffix in ["","_selected"]:
		var band:=get_theme_stylebox("titlebar"+suffix) as StyleBoxTexture
		var stock:=get_theme_stylebox("panel"+suffix) as StyleBoxTexture
		if band and stock:
			band.expand_margin_top=edge
			stock.expand_margin_bottom=edge
	queue_redraw()

func _sparks(amount:float) -> void:
	for side in [-1,1]:
		var corner:=Vector2(size.x if side==1 else 0,9)
		for i in 3:
			var ray:=Vector2(side,0).rotated(-side*(0.12+i*0.48))
			var start:=corner+ray*(5+6*amount)
			draw_line(start,start+ray*amount*(16 if i==1 else 9),Color(Palette.AMBER,amount),3,true)


func _draw() -> void:
	var flare:=maxf(pulse,_stamp)
	if flare>0.025 and not receiving: _sparks(flare)
	if number>0:
		draw_string(get_theme_default_font(),Vector2(17,size.y-20),"第%02d段"%number,HORIZONTAL_ALIGNMENT_LEFT,69,15,Ticket.SEAL)
	if selected:
		draw_line(Vector2(4,53),Vector2(4,size.y-44),Palette.TAB,6,true)
		for x in [61.0,size.x-62.0]:
			var at:=Vector2(x,5-5*_stamp)
			draw_circle(at,7.0+pulse*2.0,Ticket.INK,true,-1,true)
			draw_circle(at,4.7+pulse*2.0,Palette.AMBER,true,-1,true)
			draw_circle(at-Vector2(1,1),1.7,Ticket.CREAM,true,-1,true)

func _draw_port(slot: int, pos: Vector2i, left: bool, tint: Color) -> void:
	var point := Vector2(pos)
	var hot := receiving if left else hover_slot == slot
	var ink := Palette.AMBER if hot else tint
	var r := 10.0 if hot else 8.5
	if hot or pulse>0.0:
		draw_circle(point,r+4.0+5.0*pulse,Color(ink,0.20),true,-1,true)
	draw_circle(point,r+2,Palette.INK,true,-1,true)
	draw_circle(point,r,ink,true,-1,true)
	if left: draw_circle(point,4.8,Palette.INK,true,-1,true)
	else:
		draw_polyline(PackedVector2Array([point+Vector2(-2,-4),point+Vector2(2,0),point+Vector2(-2,4)]),Palette.INK,2.5,true)

func flash() -> void:
	if pulse_tween: pulse_tween.kill()
	pulse_tween = create_tween()
	pulse_tween.tween_method(_pulse,0.0,1.0,0.14)
	pulse_tween.tween_method(_pulse,1.0,0.0,0.37)

func _pulse(amount: float) -> void:
	pulse = amount
	queue_redraw()

func highlight(on: bool) -> void:
	receiving = on
	if on: flash()
	queue_redraw()

func _hover(slot: int) -> void:
	hover_slot = slot
	queue_redraw()

func _chip(text: String, tint: Color, height: int) -> Button:
	var chip := Button.new()
	chip.text = text
	chip.custom_minimum_size = Vector2(WIDTH-22,height)
	chip.clip_text = true
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chip.add_theme_font_size_override("font_size",17)
	Palette.button(chip,false,4)
	chip.add_theme_color_override("font_color",tint)
	Art.bind_button(chip)
	add_child(chip)
	return chip

func add_path(slot: int, text: String, destination: String, tint: Color, linked: bool, edit: Callable, choose: Callable) -> void:
	var color := Ticket.SEA if tint==Color("85d8c4") else Ticket.SEAL
	var chip := _chip(text,color,60)
	for state in ["font_hover_color","font_pressed_color","font_focus_color"]: chip.add_theme_color_override(state,Ticket.SEAL)
	if chip.get_theme_font("font").get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x>WIDTH-50:
		chip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		chip.custom_minimum_size.y=84
	chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
	chip.tooltip_text = text+"\n"+destination
	for state in ["normal","hover","pressed"]:
		var box := Palette.plate(Color("fffbdf55") if state=="normal" else Color("f1b94975"),Color(color,0.45),3,0)
		box.border_width_right=0
		box.border_width_bottom=0
		box.content_margin_left=12
		box.content_margin_right=14
		box.content_margin_bottom=27
		box.border_width_left=4
		chip.add_theme_stylebox_override(state,box)
	var target := Button.new()
	chip.add_child(target)
	target.flat = true
	target.clip_text = true
	target.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	target.alignment=HORIZONTAL_ALIGNMENT_LEFT
	target.text = destination
	target.tooltip_text = destination
	target.add_theme_font_size_override("font_size",16)
	target.add_theme_color_override("font_color",Ticket.SEAL)
	target.add_theme_color_override("font_pressed_color",Ticket.SEAL)
	target.add_theme_color_override("font_focus_color",Ticket.SEAL)
	target.add_theme_color_override("font_hover_color",Color("d64219"))
	for state in ["normal","hover","pressed","focus"]: target.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	target.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	target.offset_top=-29
	target.offset_left=12
	target.offset_right=-14
	target.offset_bottom=-2
	if linked:
		chip.mouse_filter=Control.MOUSE_FILTER_IGNORE
		target.mouse_filter=Control.MOUSE_FILTER_IGNORE
	else:
		target.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		Art.bind_button(target)
		chip.mouse_entered.connect(_hover.bind(slot))
		chip.mouse_exited.connect(_hover.bind(-1))
		chip.pressed.connect(edit)
		target.pressed.connect(choose)
	set_slot(slot,false,0,tint,true,0,tint)

func add_footer(first: bool, request: Callable) -> void:
	var add := _chip("＋ 添加分支",Ticket.SEAL,42)
	add.name="AddBranch"
	for state in ["normal","hover","pressed","focus"]:
		var style:=StyleBoxEmpty.new()
		style.content_margin_top=4
		add.add_theme_stylebox_override(state,style)
	for state in ["font_hover_color","font_pressed_color","font_focus_color"]: add.add_theme_color_override(state,Ticket.SEA)
	if first: add.add_theme_font_size_override("font_size",18)
	add.pressed.connect(request)
	add.mouse_entered.connect(flash)
