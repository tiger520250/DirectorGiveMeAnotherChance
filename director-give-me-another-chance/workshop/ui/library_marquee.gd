extends RefCounted
## 剧库沿用工作台的布面、标签和纸签，按钮保留键盘焦点。
const Ticket=preload("res://workshop/ui/ticket_print.gd")

static func search(field:LineEdit) -> void:
	Ticket.ruled(field)
	field.custom_minimum_size=Vector2(290,50)
	field.add_theme_font_size_override("font_size",20)
	field.add_theme_color_override("font_placeholder_color",Color("f3dbaa"))
	for state in ["normal","focus"]:
		var rule:=field.get_theme_stylebox(state) as StyleBoxFlat
		rule.bg_color=Color("10292eed")
		rule.content_margin_left=44
	field.draw.connect(func():
		var p:=Vector2(22,field.size.y*0.5-2)
		field.draw_circle(p,8,Ticket.CREAM,false,2,true)
		field.draw_line(p+Vector2(6,6),p+Vector2(12,12),Ticket.CREAM,2,true))

static func style(b:Button,kind:String,width:int) -> void:
	b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size=Vector2(width,50)
	match kind:
		"tab":
			Ticket.tab(b,b.button_pressed)
			b.toggled.connect(func(on): Ticket.tab(b,on))
		"new","outline","plain": Ticket.choice(b,kind=="new")
		"arrow":
			Ticket.choice(b,true)
			b.add_theme_font_size_override("font_size",38)
		_:
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			Ticket.tool(b,kind=="play")
			b.add_theme_font_size_override("font_size",21)
			if kind=="remove": b.add_theme_color_override("font_color",Color("ffb4a5"))
