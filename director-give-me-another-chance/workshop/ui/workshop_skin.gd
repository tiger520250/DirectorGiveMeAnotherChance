@tool
extends RefCounted
## Shared palette and metrics. Keep all resources local to the workshop.
const SLIP:=preload("res://theatre/art/slip.png")
const INK:=Color("101e24")
const PAPER:=Color("fff0bf")
const AMBER:=Color("ffbf39")
const MINT:=Color("8ce0c7")
const ROSE:=Color("ffa293")
const EDGE:=Color("476362")
const FOCUS:=Color("ffe2a9")
const PANEL:=Color("17383d")
const TAB:=Color("b93622")
const STATES:=["normal","hover","pressed","hover_pressed","disabled","focus"]

static func plate(bg:Color,edge:Color,padding:int=7,radius:int=2) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=bg
	box.border_color=edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	box.anti_aliasing=true
	return box

static func stock(padding:int=16) -> StyleBoxTexture:
	var paper:=StyleBoxTexture.new()
	paper.texture=SLIP
	paper.region_rect=Rect2(19,200,276,182)
	paper.set_content_margin_all(padding)
	return paper

static func surface(padding:int=10) -> StyleBoxFlat:
	var box:=plate(Color("143338fa"),Color("906c40"),padding)
	box.shadow_size=5
	box.shadow_color=Color("070e1866")
	box.border_width_top=3
	return box

static func button_style(state:String,accent:bool,padding:int) -> StyleBoxFlat:
	var active:=state in ["pressed","hover_pressed"]
	var hover:=state=="hover"
	var bg:=Color("1c3d40") if not accent else TAB
	var edge:=Color("355659") if not accent else Color("ffad52")
	if active:
		bg=Color("64302c") if accent else Color("1b4041")
		edge=AMBER if accent else MINT
	elif hover:
		bg=Color("a34d3d") if accent else Color("306362")
		edge=AMBER
	elif state=="disabled":
		bg=Color("152a2b")
		edge=Color("20393c")
	elif state=="focus":
		var ring:=plate(Color.TRANSPARENT,FOCUS,0)
		ring.draw_center=false
		ring.set_border_width_all(2)
		return ring
	var result:=plate(bg,edge,padding,1)
	if accent: result.border_color=AMBER if hover or active else Color("ec8741")
	result.border_width_bottom=2 if accent and not active else 1
	result.content_margin_left=padding+4
	result.content_margin_right=padding+4
	result.shadow_offset=Vector2(1,2)
	result.shadow_size=2 if accent and not active else 0
	result.shadow_color=Color("0b101766")
	return result

static func button(b:Button,accent:bool,padding:int=7) -> void:
	for state in STATES: b.add_theme_stylebox_override(state,button_style(state,accent,padding))
	b.add_theme_color_override("font_color",PAPER)
	b.add_theme_color_override("font_hover_color",Color.WHITE)
	b.add_theme_color_override("font_pressed_color",FOCUS)
	b.add_theme_color_override("font_focus_color",PAPER)
	b.add_theme_color_override("font_disabled_color",Color("98a4b4"))
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

static func theme_for(game:bool) -> Theme:
	var skin:=Theme.new()
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","Droid Sans Fallback","SimHei"])
	face.font_weight = 600
	skin.default_font = face
	skin.set_color("font_color","CheckButton",PAPER)
	skin.set_stylebox("panel","PopupMenu",surface(6))
	skin.set_color("font_color","PopupMenu",PAPER)
	skin.set_stylebox("hover","PopupMenu",plate(TAB,AMBER,3))
	skin.default_font_size=19 if game else 15
	for type in ["Button","OptionButton"]:
		for state in STATES: skin.set_stylebox(state,type,button_style(state,false,7 if game else 5))
		skin.set_color("font_color",type,PAPER)
		skin.set_color("font_hover_color",type,Color.WHITE)
	for type in ["LineEdit","TextEdit"]:
		skin.set_stylebox("normal",type,plate(INK,EDGE,6))
		skin.set_stylebox("focus",type,button_style("focus",false,0))
		skin.set_color("font_color",type,PAPER)
		skin.set_color("caret_color",type,AMBER)
		skin.set_color("selection_color",type,Color("9a412b"))
	for type in ["AcceptDialog","ConfirmationDialog","FileDialog","PanelContainer","PopupPanel"]:
		skin.set_stylebox("panel",type,surface(12 if type!="PanelContainer" else 6))
	for type in ["ItemList","Tree"]:
		skin.set_stylebox("panel",type,plate(INK,EDGE,6))
		skin.set_color("font_color",type,PAPER)
		skin.set_stylebox("selected",type,plate(TAB,AMBER,4))
	for type in ["HScrollBar","VScrollBar"]:
		var rail:=plate(Color("102328"),Color("102328"),5)
		skin.set_stylebox("scroll",type,rail)
		for state in ["grabber","grabber_highlight","grabber_pressed"]:
			skin.set_stylebox(state,type,plate(Color("cf9654") if state=="grabber" else AMBER,INK,5))
	var border:=surface(5)
	border.expand_margin_top=36
	border.border_width_top=2
	skin.set_stylebox("embedded_border","Window",border)
	skin.set_color("title_color","Window",PAPER)
	skin.set_constant("title_height","Window",34)
	skin.set_color("font_color","Label",PAPER)
	skin.set_color("font_color","CheckBox",PAPER)
	skin.set_constant("v_separation","PopupMenu",13 if game else 9)
	for type in ["CheckButton","CheckBox","OptionButton","Button"]:
		skin.set_color("font_pressed_color",type,FOCUS)
		skin.set_color("font_focus_color",type,PAPER)
		skin.set_color("font_disabled_color",type,Color("9eb4ad"))
		skin.set_stylebox("focus",type,button_style("focus",false,0))
	for type in ["HSeparator","VSeparator"]:
		skin.set_stylebox("separator",type,plate(Color("41605b"),Color("41605b"),0,0))
		skin.set_constant("separation",type,2)
	for type in ["HSplitContainer","VSplitContainer"]: skin.set_constant("separation",type,12)
	skin.set_color("font_color","TooltipLabel",PAPER)
	skin.set_stylebox("panel","TooltipPanel",plate(INK,AMBER,9))
	return skin

static func graph(canvas:GraphEdit) -> void:
	canvas.add_theme_stylebox_override("panel",plate(INK,EDGE,0))
	canvas.add_theme_color_override("grid_minor",Color("193339"))
	canvas.add_theme_color_override("grid_major",Color("275155"))
	canvas.add_theme_constant_override("port_hotzone_inner_extent",16)
	canvas.add_theme_constant_override("port_hotzone_outer_extent",18)
	canvas.connection_lines_thickness=3.5
	canvas.connection_lines_antialiased=true
