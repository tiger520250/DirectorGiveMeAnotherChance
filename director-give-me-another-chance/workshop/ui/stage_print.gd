@tool
extends RefCounted
## 演员画布沿用排练室的台口，地板接缝对齐演员脚底。边幕画在演员背后，不挡手柄。
const CLOUD = preload("res://theatre/art/proscenium/cloud.png")
const SKY = preload("res://theatre/art/proscenium/night.png")
const FRAME = preload("res://theatre/art/proscenium/frame.png")
const SLIP = preload("res://theatre/art/slip.png")
const MOON = preload("res://theatre/art/proscenium/moon.png")

static func stage(canvas:Control, floor_y:float, face:bool, clock:float) -> void:
	var size := canvas.size
	var height := size.y if face else floor_y*900.0/618.0
	var rect := Rect2(0,0,size.x,height)
	canvas.draw_texture_rect(SKY,Rect2(Vector2.ZERO,size),false)
	if not face:
		canvas.draw_texture_rect(SKY,rect,false)
		var unit := minf(size.y,size.x*0.74)
		var moon := Vector2(size.x*0.233,size.y*0.36) + Vector2(sin(clock*0.62)*unit*0.014,0)
		var span := unit*0.19
		canvas.draw_line(Vector2(size.x*0.233,0),moon,Color("e5b867"),2,true)
		canvas.draw_set_transform(moon,0.045*sin(clock*0.62))
		canvas.draw_texture_rect(MOON,Rect2(-Vector2.ONE*span/2,Vector2.ONE*span),false)
		canvas.draw_set_transform(Vector2.ZERO)
		for side in [-1,1]:
			var drift := sin(clock*0.42+side)*unit*0.025
			var cloud := Vector2(size.x*(0.5+side*0.3)+drift,size.y*(0.6+0.04*side))
			canvas.draw_texture_rect(CLOUD,Rect2(cloud-Vector2(0.19,0.10)*unit,Vector2(0.38,0.20)*unit),false)
	var pad := size.x*(0.135 if face else 0.065)
	canvas.draw_texture_rect(FRAME,rect.grow_individual(pad,0,pad,0),false)

static func entrance(control:Control) -> void:
	if Engine.is_editor_hint() or not control.is_inside_tree(): return
	control.modulate.a = 0.0
	control.create_tween().tween_property(control,"modulate:a",1.0,0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

static func ticket(parent:Control, caption:String) -> Label:
	var panel := PanelContainer.new()
	var paper := preload("res://workshop/ui/workshop_skin.gd").stock(12)
	panel.add_theme_stylebox_override("panel",paper)
	parent.add_child(panel)
	var text := Label.new()
	text.text = caption
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_theme_color_override("font_color",Color("161a21"))
	text.add_theme_font_size_override("font_size",22)
	panel.add_child(text)
	return text
