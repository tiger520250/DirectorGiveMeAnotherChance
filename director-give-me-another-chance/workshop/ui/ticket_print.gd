@tool
extends RefCounted
## 印刷材料取自排练单和剧院夜幕。标题、票根和书脊分开九切，折线和星标不随内容拉长。
const BLACK=preload("res://workshop/ui/print/black.png")
const RED=preload("res://workshop/ui/print/vermilion.png")
const TEAL=preload("res://workshop/ui/print/petrol.png")
const STUB=preload("res://workshop/ui/print/stub.png")
const PAPER=preload("res://workshop/ui/print/label.png")
const CLOTH=preload("res://workshop/ui/print/ribbon.png")
const VERMILION=preload("res://workshop/ui/print/curtain.png")
const GOLD=preload("res://workshop/ui/print/brass.png")
const BINDING=preload("res://workshop/ui/print/binding.png")
const FACE=preload("res://theatre/art/playbill_fg.png")
const INK=Color("271e22")
const CREAM=Color("fff0c1")
const SEAL=Color("a42717")
const SEA=Color("10524b")

static func cut(tex:Texture2D, side:int, top:int, bottom:int, padding:int) -> StyleBoxTexture:
	var stock:=StyleBoxTexture.new()
	stock.texture=tex
	stock.set_texture_margin(SIDE_LEFT,side)
	stock.set_texture_margin(SIDE_RIGHT,side)
	stock.set_texture_margin(SIDE_TOP,top)
	stock.set_texture_margin(SIDE_BOTTOM,bottom)
	stock.set_content_margin_all(padding)
	return stock

static func binding() -> StyleBoxTexture:
	return cut(BINDING,26,26,26,13)

static func tab(b:Button,selected:bool) -> void:
	var skin=preload("res://workshop/ui/workshop_skin.gd")
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		var bg:=Color("183839") if state=="normal" else Color("24504c")
		var stock:StyleBox=skin.plate(bg,Color.TRANSPARENT,5)
		if selected: stock=cut(VERMILION,33,10,12,5)
		stock.content_margin_bottom=8 if selected else 5
		stock.content_margin_left=12
		stock.content_margin_right=12
		b.add_theme_stylebox_override(state,stock)
	b.add_theme_color_override("font_color",CREAM if selected else Color("cadac6"))
	b.add_theme_color_override("font_hover_color",Color("ffda88"))
	b.add_theme_font_size_override("font_size",20)
	b.custom_minimum_size.y=46
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

static func masthead(label:Label) -> void:
	var strip:=cut(CLOTH,33,10,12,6)
	strip.content_margin_bottom=10
	strip.content_margin_left=28
	strip.content_margin_right=28
	label.add_theme_stylebox_override("normal",strip)
	label.add_theme_font_size_override("font_size",22)

static func tool(b:Button,accent:=false) -> void:
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		var stock:=cut(VERMILION if accent else GOLD,13,9,10,4)
		stock.region_rect=Rect2(27,1,156,46)
		stock.content_margin_bottom=8
		stock.content_margin_left=10
		stock.content_margin_right=10
		if not accent and state in ["normal","disabled"]:
			var plain:=StyleBoxEmpty.new()
			plain.set_content_margin_all(4)
			plain.content_margin_bottom=8
			plain.content_margin_left=10
			plain.content_margin_right=10
			b.add_theme_stylebox_override(state,plain)
		else: b.add_theme_stylebox_override(state,stock)
	b.add_theme_color_override("font_color",CREAM)
	b.add_theme_color_override("font_hover_color",CREAM if accent else INK)
	b.add_theme_color_override("font_pressed_color",CREAM if accent else INK)
	b.add_theme_color_override("font_focus_color",CREAM)
	b.add_theme_font_size_override("font_size",17)

static func choice(b:Button, active:bool) -> void:
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","hover_pressed"]:
		var stock:=cut(VERMILION if active else (PAPER if state=="normal" else GOLD),17,10,12,8)
		stock.region_rect=Rect2(31,0,152,48)
		stock.content_margin_bottom=11
		b.add_theme_stylebox_override(state,stock)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(state,CREAM if active else INK)

static func chapter(label:Label) -> void:
	var strip:=cut(VERMILION,32,10,12,7)
	strip.content_margin_bottom=11
	label.add_theme_stylebox_override("normal",strip)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",CREAM)

static func card(node:GraphNode, entry:bool, linked:bool) -> void:
	for selected in [false,true]:
		var suffix:="_selected" if selected else ""
		var stock:=cut(STUB,82,8,54,11)
		stock.content_margin_top=3
		stock.content_margin_bottom=6
		var band:=cut(RED if selected else (TEAL if entry or linked else BLACK),46,18,10,10)
		band.content_margin_top=19
		band.content_margin_bottom=7
		band.content_margin_left=43
		band.content_margin_right=42
		node.add_theme_stylebox_override("panel"+suffix,stock)
		node.add_theme_stylebox_override("titlebar"+suffix,band)
	node.add_theme_color_override("title_color",CREAM)
	node.add_theme_constant_override("separation",3)
	var title:=node.get_titlebar_hbox().get_child(0)
	if title is Label:
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		title.add_theme_font_size_override("font_size",19)
		title.add_theme_color_override("font_color",CREAM)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL

# 写在布面上的横线，不再给每个字段套一层方框。
static func ruled(field:LineEdit) -> void:
	var rule:=StyleBoxFlat.new()
	rule.bg_color=Color("07171f55")
	rule.border_color=Color("bd935a")
	rule.border_width_bottom=2
	rule.set_content_margin_all(7)
	field.add_theme_stylebox_override("normal",rule)
	var focus:=rule.duplicate() as StyleBoxFlat
	focus.bg_color=Color.TRANSPARENT
	focus.border_color=Color("ffe5a5")
	field.add_theme_stylebox_override("focus",focus)
	field.add_theme_color_override("font_color",CREAM)
	field.add_theme_color_override("caret_color",CREAM)
