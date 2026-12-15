extends Node2D
const INK := Color("161a21")
const PAPER := Color("fff0bf")
const RED := Color("ed4229")
const GOLD := Color("ffbf39")
const BLUE := Color("193b43")
const Props = preload("res://props/prop_room.gd")
const Body = preload("res://theatre/body.gd")
const Pointer = preload("res://theatre/pointer.gd")
var font := SystemFont.new()
var heavy := SystemFont.new()
@onready var theatre = get_parent()
@onready var body: Body = $"../Performer"
@onready var input: Pointer = $"../Pointer"


func _ready() -> void:
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "Droid Sans Fallback", "SimHei"])
	heavy.font_names = font.font_names
	heavy.font_weight = 800


func _text(content: String, center: Vector2, size: int, color: Color, bold := true) -> void:
	var face := heavy if bold else font
	var width := face.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var offset := Vector2(-width * 0.5, (face.get_ascent(size) - face.get_descent(size)) * 0.5)
	draw_string(face, (center + offset).round(), content, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _shape(rect: Rect2, color: Color, skew := 9.0) -> void:
	var a := rect.position
	var b := rect.end
	draw_colored_polygon(PackedVector2Array([a+Vector2(skew,0), Vector2(b.x,a.y), b-Vector2(skew,0), Vector2(a.x,b.y)]),color)


func _button(key: String, rect: Rect2) -> void:
	if key in ["bag","enter","switch_play"]: return
	if key=="prompt":
		var hot := rect.has_point(get_local_mouse_position()) or input.command==key
		if not hot: return
		var ribbon := Rect2(1450,807,124,53)
		_shape(ribbon.grow(4),INK)
		_shape(ribbon,PAPER)
		_text("提词",ribbon.get_center(),27,INK)
		return
	if key.begins_with("near:"):
		var hot := rect.has_point(get_local_mouse_position()) or input.command==key
		_shape(rect.grow(4),INK)
		_shape(rect,PAPER if hot else GOLD)
		var action: String = theatre.Nearby.label(key.trim_prefix("near:"),theatre)
		_text(action,rect.get_center(),23 if action.length()>3 else 28,INK)
		return
	if key in ["face","talk"] or key.begins_with("inspect_"):
		_badge(key,rect)
		return
	var names := {"start":"开始排练", "guide":"动作指南" if theatre.menu else "指南", "skin":"换套戏服" if theatre.menu else "换装", "exit":"退出", "reset":"归位", "menu":"‹ 退场", "audio":"有声" if theatre.sound.enabled else "静音", "close":"知道了"}
	var props: Props = theatre.props
	names["switch_play"] = "‹  最后一封信" if theatre.show_run.proposal() else "求婚  ›"
	names.merge({"pause_show":"Ⅱ  暂停", "resume_show":"继续演出", "bill":"正式演出", "perform":"再演一次" if theatre.show_run.state=="review" else "确认开演", "restart":"挑选剧本" if theatre.show_run.state=="review" else "重演", "leave_bill":"‹  主菜单", "finish":"谢幕"})
	names["room"] = "‹  排练室" if props.room else "道具室  ›"
	names["exchange"] = theatre.partner.activities.button_text()
	names["desk"] = "书桌  ›"
	names["mode"] = "智能抓取" if props.automatic else "按钮抓取"
	names["take"] = "握住" + props.candidate.title if props.candidate else "握住"
	if key.begins_with("drop_"):
		var item = props.get_node(key.trim_prefix("drop_"))
		names[key] = "放下" + item.title
	elif key.begins_with("turn_"):
		names[key] = "扶正" if props.get_node(key.trim_prefix("turn_")).sideways else "倾倒"
	var pressed := input.command == key and rect.has_point(input.point + body.position)
	var major: bool = key in ["perform","close"] and not theatre.curtain_call
	var hover := not DisplayServer.is_touchscreen_available() and rect.has_point(get_local_mouse_position())
	var r := rect.grow(-3)
	r.position.y += 5 if pressed else (-3 if hover else 0)
	_shape(Rect2(rect.position+Vector2(4,6), rect.size), INK)
	_shape(r.grow(3), GOLD if hover or major else INK)
	_shape(r, RED if major or key=="perform" else (GOLD if hover or key in ["room","take","exchange","bill","finish"] else PAPER))
	var c := r.get_center()
	var text_size := 44 if major else 29
	_text(names[key], c - Vector2(18 if major else 0,1), text_size, PAPER if major or key=="perform" else INK)
	if major:
		var end := Vector2(r.end.x - 45, c.y)
		draw_line(end - Vector2(38,0),end, PAPER, 6,true)
		draw_polyline([end-Vector2(16,16),end,end-Vector2(16,-16)], PAPER,6,true)
		for dir in [-1,1]:
			draw_circle(Vector2(c.x+dir*(r.size.x/2-5),c.y),10, INK)


func _badge(key: String, rect: Rect2) -> void:
	var pressed := input.command == key
	var hot := pressed or (not DisplayServer.is_touchscreen_available() and rect.has_point(get_local_mouse_position()))
	var center := rect.get_center()+Vector2(0,4 if pressed else (-4 if hot else 0))
	var time: float = theatre.time
	var phase := time*2.9+rect.position.y*0.019
	var zoom := 0.9 if pressed else (1.1 if hot else 1.0+0.035*sin(phase))
	center.y += 5.5*sin(phase)
	var title := ""
	match key:
		"face":
			title = "表情"
			draw_set_transform(center,-0.09+0.11*sin(phase),Vector2.ONE*zoom)
			_mask_button()
		"talk":
			title = "说话"
			var chatter := pow(maxf(0,sin(phase*0.81)),3.0)*(0.5+0.5*sin(time*16))
			draw_set_transform(center,0.06+sin(phase)*0.08,Vector2.ONE*zoom*0.32)
			preload("res://theatre/lips.gd").draw(self,(0.38 if hot else 0.12)+0.32*chatter,0.46*chatter,0)
		_:
			title = "读信"
			var item = theatre.props.get_node(key.trim_prefix("inspect_"))
			draw_set_transform(center,-0.07+0.13*sin(phase),Vector2.ONE*zoom)
			item.draw_badge(self, Rect2(-68,-42,136,84))
	draw_set_transform(Vector2.ZERO)
	if hot:
		var tag := Rect2(rect.get_center()+Vector2(-42,38),Vector2(84,37))
		_shape(tag,INK,5)
		_text(title,tag.get_center(),23,PAPER)


func _mask_button() -> void:
	var mask := PackedVector2Array([Vector2(-55,-47),Vector2(-3,-34),Vector2(54,-49),Vector2(47,4),Vector2(26,37),Vector2(0,50),Vector2(-36,29),Vector2(-51,4)])
	draw_colored_polygon(mask,PAPER)
	draw_colored_polygon([Vector2(-3,-34),Vector2(54,-49),Vector2(47,4),Vector2(26,37),Vector2(0,50),Vector2(7,4)],RED)
	mask.append(mask[0])
	draw_polyline(mask,INK,7,true)
	for s in [-1,1]:
		var blink := 1-smoothstep(0,0.15,absf(fmod(theatre.time+0.06*s,3.25)-1.45))
		if blink>0.5:
			draw_line(Vector2(s*41,-14),Vector2(s*8,-7),INK,5,true)
			continue
		draw_colored_polygon([Vector2(s*41,-14),Vector2(s*27,-20),Vector2(s*8,-7),Vector2(s*25,-2)],INK)
		draw_circle(Vector2(s*26+4*sin(theatre.time*2.2),-12),4,GOLD)
	draw_colored_polygon([Vector2(-27,5),Vector2(2,17),Vector2(28,6),Vector2(12,28),Vector2(-8,26)],INK)
