@tool
extends Control
## 剧库、节目单和工作台共用台口。只绘制背景，拖动时不改变任何控件的坐标。
const Print = preload("res://workshop/ui/stage_print.gd")
const Rail = preload("res://theatre/art/proscenium/rail.png")

var clock := 0.0
var desk := false
var _last := -1

static func install(host:Control):
	var art = new()
	art.mouse_filter = MOUSE_FILTER_IGNORE
	host.add_child(art)
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return art

func _process(dt:float) -> void:
	if desk or not is_visible_in_tree(): return
	clock += dt
	if int(clock*20)!=_last:
		_last=int(clock*20)
		queue_redraw()

func _draw() -> void:
	if size.x<1 or size.y<1: return
	var w := size.x
	var h := size.y
	draw_texture_rect_region(Print.SKY,Rect2(Vector2.ZERO,size),Rect2(0,0,1600,600))
	if desk:
		draw_rect(Rect2(Vector2.ZERO,size),Color("0d1c24a3"))
	else:
		var pad := w*0.11
		draw_texture_rect(Print.FRAME,Rect2(-pad,-h*0.08,w+pad*2,h*1.38),false)
		for sign_x in [-1,1]:
			var pos := Vector2(w*(0.5+sign_x*0.436),h*(0.80+0.03*sign_x))
			pos.x+=sin(clock*0.92+sign_x)*6
			draw_line(Vector2(pos.x-sin(clock*0.92+sign_x)*6,0),pos,Color("d6a451"),2,true)
			var radius := minf(36,w*0.022)
			draw_set_transform(pos,sin(clock*0.92+sign_x)*0.09)
			if sign_x==-1: draw_texture_rect(Print.MOON,Rect2(-Vector2.ONE*radius,Vector2.ONE*radius*2),false)
			else:
				var star:=PackedVector2Array()
				for j in 10: star.append(Vector2.UP.rotated(j*PI/5)*radius*(1 if j%2==0 else 0.44))
				draw_colored_polygon(star,Color("ffbf39"))
		draw_set_transform(Vector2.ZERO)
		draw_texture_rect_region(Rail,Rect2(0,h-15,w,15),Rect2(0,0,1600,30))

static func ribbon(parent:Control,caption:String,px:=19) -> Label:
	var label:=Label.new()
	label.text=caption
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",Color("fff0bf"))
	var paper:=preload("res://workshop/ui/workshop_skin.gd").plate(Color("962b22"),Color("efae43"),5,0)
	paper.border_width_bottom=3
	paper.content_margin_left=14
	paper.content_margin_right=14
	label.add_theme_stylebox_override("normal",paper)
	parent.add_child(label)
	return label

static func reveal(node:Control,delay:=0.0) -> void:
	if Engine.is_editor_hint() or not node.is_inside_tree(): return
	node.modulate.a=0
	var tween:=node.create_tween()
	tween.tween_property(node,"modulate:a",1.0,0.22).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

static func unfold(button:Button,delay:float) -> void:
	if Engine.is_editor_hint() or not button.is_inside_tree(): return
	reveal(button,delay)
	# 纸签从中间展开，按钮的布局和点击范围不跟着缩放。
	var stock:=button.get_theme_stylebox("normal") as StyleBoxTexture
	if not stock: return
	var tween:=button.create_tween()
	tween.tween_interval(delay)
	tween.tween_method(func(gap:float):
		stock.expand_margin_top=gap
		stock.expand_margin_bottom=gap
		button.queue_redraw(),-13.0,0.0,0.27).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func stamp(node:Control) -> void:
	if not is_instance_valid(node) or not node.is_visible_in_tree() or Engine.is_editor_hint(): return
	node.pivot_offset=node.size*0.5
	var tween:=node.create_tween()
	tween.tween_property(node,"scale",Vector2.ONE,0.24).from(Vector2(1.08,1.08)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func bind_button(b:Button) -> void:
	if Engine.is_editor_hint() or b.has_meta(&"playbill_press"): return
	b.set_meta(&"playbill_press",true)
	b.button_down.connect(func():
		b.pivot_offset=b.size*0.5
		b.scale=Vector2(0.97,0.97))
	b.button_up.connect(func():
		if b.is_inside_tree(): b.create_tween().tween_property(b,"scale",Vector2.ONE,0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))

# 书页底部有留白才印插画。Sprite2D 不参与容器排版，不遮挡滚动和点击。
static func bookplate(panel:PanelContainer, column:VBoxContainer, left:bool) -> void:
	var scroll:=column.get_parent() as ScrollContainer
	var plate:=Sprite2D.new()
	plate.texture=preload("res://workshop/ui/print/masks.png") if left else preload("res://workshop/ui/print/quill.png")
	plate.name="Bookplate"
	plate.modulate.a=0.80
	plate.hide()
	panel.add_child(plate)
	var fit:=func():
		var room:=scroll.size.y-column.get_combined_minimum_size().y-26.0
		var width:=minf(minf(scroll.size.x*0.87,210.0),room*1.5625)
		if width<105 or scroll.get_v_scroll_bar().visible or scroll.get_h_scroll_bar().visible:
			plate.hide()
			return
		plate.position=panel.size-Vector2(panel.size.x*0.5,26+width*0.32)
		plate.scale=Vector2.ONE*width/500.0
		if not plate.visible:
			plate.show()
			if not Engine.is_editor_hint() and plate.is_visible_in_tree():
				var tw:=plate.create_tween().set_parallel()
				tw.tween_property(plate,"rotation",0.0,0.44).from(-0.18 if left else 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw.tween_property(plate,"modulate:a",0.80,0.26).from(0.0)
	scroll.resized.connect(fit)
	column.minimum_size_changed.connect(fit)
	column.resized.connect(fit)
	scroll.visibility_changed.connect(fit)
