extends Node2D
const PaperEdges = preload("res://theatre/paper_edges.gd")
## 吊牌的画面、输入框和命中区使用同一个局部坐标系。
const INK := Color("191923")
const PAPER := Color("ffefc0")
const GOLD := Color("ffbc35")
const RED := Color("e63d27")
const TEAL := Color("143d43")
const MINT := Color("99e1b6")
const RUST := Color("9b5338")
const PIVOT := Vector2(420,24)
var room
var nick := LineEdit.new()
var address := LineEdit.new()
var actions := {}
var ips := PackedStringArray()
var ip_index := 0
var age := 0.0
var closing := 0.0
var pressed := ""
var press_id := -2
var outside_start := Vector2.ZERO
const BOARD := Rect2(0,0,840,548)
const BANNER := Rect2(190,-32,458,106)
var heat := {}
var copied := 0.0
var kick := 0.0
var sway := 1.0
var confirm := false
var pulse := 0.0

func _ready() -> void:
	room=get_parent()
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	for field in [nick,address]:
		add_child(field)
		field.max_length=12 if field==nick else 15
		field.add_theme_font_override("font",room.stage.hud.heavy)
		field.add_theme_font_size_override("font_size",27)
		field.add_theme_color_override("font_color",PAPER)
		field.add_theme_color_override("font_placeholder_color",Color("c2bca4"))
		field.add_theme_color_override("caret_color",GOLD)
		field.add_theme_color_override("selection_color",Color("ad462f"))
		for key in ["normal","focus","read_only"]:
			var style:=StyleBoxFlat.new()
			style.bg_color=INK
			style.content_margin_left=16
			style.content_margin_right=12
			style.border_color=GOLD if key=="focus" else TEAL
			style.set_border_width_all(3)
			# 极小圆角让 StyleBoxFlat 在旋转时也绘制抗锯齿边缘。
			style.set_corner_radius_all(2)
			style.anti_aliasing_size=1.25
			field.add_theme_stylebox_override(key,style)
	nick.placeholder_text="你的艺名"
	address.placeholder_text="输入房主的 IPv4 地址"
	nick.text_submitted.connect(func(_s):
		_save_name()
		if address.visible: address.grab_focus()
		else: nick.release_focus())
	address.text_submitted.connect(func(_s):
		if not room.peer: _act("join"))

func open() -> void:
	ips.clear()
	for ip in IP.get_local_addresses():
		if room.local_address(ip) and not ip.begins_with("127.") and not ips.has(ip): ips.append(ip)
	if ips.is_empty(): ips.append("127.0.0.1")
	ip_index=0
	nick.text=room.nick
	if not room.peer: room.status=""
	age=0.0
	closing=0.0
	kick=0.0
	copied=0.0
	confirm=false
	pressed=""
	press_id=-2
	heat.clear()
	room.panel_open=true
	room.stage.sound.cue("paper")
	_layout()
	_motion(0)
	queue_redraw()

func _save_name() -> void:
	var who:=nick.text.strip_edges()
	if not who.is_empty(): room.nick=who.left(12)
	nick.text=room.nick

func dismiss() -> void:
	if closing>0: return
	_save_name()
	nick.release_focus()
	address.release_focus()
	if room.guest and not room.admitted:
		room.leave(false)
		return
	closing=0.001
	room.stage.sound.cue("paper",1.15)

func _motion(dt: float) -> void:
	age+=dt
	var editing:=nick.has_focus() or address.has_focus() or pressed!=""
	sway=move_toward(sway,0.0 if editing else 1.0,dt*4)
	var fall:=clampf(age/0.42,0,1)
	var after:=maxf(0,age-0.42)
	var drop:=-812*(1-fall*fall)+sin(after*18)*71*exp(-after*6)
	var theta:=0.055*(1-fall)+0.048*sin(after*13)*exp(-after*3.9)
	theta+=sway*0.009*sin(age*1.85)+kick*0.018*sin(age*20)
	var lift:=clampf(closing/0.32,0,1)
	var mount:=Vector2(800+5*sway*sin(age*1.85),207+drop+3*sway*sin(age*2.3)-822*lift*lift+22*sin(lift*PI))
	rotation=theta
	position=mount-PIVOT.rotated(theta)
	room.queue_redraw()

func _process(dt: float) -> void:
	if not visible: return
	if closing>0:
		closing+=dt
		if closing>=0.32:
			room.panel_open=false
			return
	if age<0.42 and age+dt>=0.42: room.stage.sound.cue("tap",0.82)
	kick=maxf(0,kick-dt*2.5)
	copied=maxf(0,copied-dt)
	pulse+=dt
	_motion(dt)
	_layout()
	for key in actions:
		var hover: bool=actions[key].has_point(get_local_mouse_position()) and not DisplayServer.is_touchscreen_available()
		heat[key]=move_toward(heat.get(key,0.0),float(hover),dt*8)
	queue_redraw()

func _layout() -> void:
	actions.clear()
	var connected: bool=room.peer!=null and (room.admitted or not room.guest)
	var pending: bool=room.guest and not room.admitted
	nick.editable=not pending and closing==0
	nick.position=Vector2(260,146 if connected else 158)
	nick.size=Vector2(394 if connected else 517,58)
	address.visible=not connected
	address.editable=not pending and closing==0
	address.position=Vector2(260,253)
	address.size=Vector2(517,58)
	actions["close"]=Rect2(752,24,58,58)
	if pending:
		actions["cancel"]=Rect2(258,420,324,75)
	elif not connected:
		actions["host"]=Rect2(61,420,342,75)
		actions["join"]=Rect2(437,420,342,75)
	else:
		if not room.guest:
			actions["copy"]=Rect2(597,320,172,54)
			if ips.size()>1: actions["next"]=Rect2(512,320,64,54)
		actions["leave"]=Rect2(62,420,270,75)
		actions["back"]=Rect2(360,420,418,75)

func _text(s: String, x: float, y: float, sz: int, color: Color, width:=720) -> void:
	var face: Font=room.stage.hud.heavy
	while sz>16 and face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>width: sz-=1
	var base:=0.5*(face.get_ascent(sz)-face.get_descent(sz))
	draw_string(face,Vector2(x-width*0.5,y+base).round(),s,HORIZONTAL_ALIGNMENT_CENTER,width,sz,color)

func _paper(r: Rect2,c: Color,slant:=6.0) -> void:
	PaperEdges.ticket(self,r,c,slant)

func _star(p: Vector2,r: float,c: Color) -> void:
	var pts:=PackedVector2Array()
	for j in 10: pts.append(p+Vector2.UP.rotated(j*PI/5)*(r if j%2==0 else r*0.46))
	draw_colored_polygon(pts,c)
	pts.append(pts[0])
	draw_polyline(pts,c,1.35,true)

func _button(key: String,title: String,fill: Color,sz:=29) -> void:
	var r: Rect2=actions[key]
	var hot: float=heat.get(key,0.0)
	var down:=pressed==key
	_paper(Rect2(r.position+Vector2(4,6),r.size),INK)
	r.position.y+=4 if down else -hot*4
	_paper(r.grow(3),INK)
	_paper(r,fill.lerp(PAPER if fill!=PAPER else GOLD,hot*0.22))
	var ink:=PAPER if fill in [RED,TEAL] else INK
	var mid:=r.get_center()
	if r.size.x>300:
		for y in range(8,int(r.size.y)-6,10):
			var p:=Vector2(r.end.x-55,r.position.y+y)
			draw_line(p,p+Vector2(0,5),ink,2,true)
		var a:=Vector2(r.end.x-29+3*sin(pulse*4)+hot*4,mid.y)
		draw_polyline([a-Vector2(6,10),a+Vector2(5,0),a-Vector2(6,-10)],ink,4,true)
		mid.x-=23
	_text(title,mid.x,mid.y,sz,ink,int(r.size.x)-20)

func _draw() -> void:
	var online: bool=room.peer!=null and (room.admitted or not room.guest)
	var pending: bool=room.guest and not room.admitted
	var box:=BOARD
	draw_rect(Rect2(12,17,840,548),Color("110e1ab8"),true,-1,true)
	draw_rect(box.grow(7),INK,true,-1,true)
	draw_rect(box,PAPER,true,-1,true)
	draw_rect(box.grow(-12),RUST,false,2,true)
	for x in [0,840]:
		draw_circle(Vector2(x,397),16,INK,true,-1,true)
		for y in range(107,362,7):
			draw_line(Vector2(x+signi(420-x)*17,y),Vector2(x+signi(420-x)*25,y+4),Color("b65e3938"),2,true)
	for x in [110,730]:
		var hole:=Vector2(x,25)
		draw_circle(hole,15,INK,true,-1,true)
		draw_circle(hole,11,GOLD,true,-1,true)
		draw_circle(hole,6,INK,true,-1,true)
		draw_line(hole,hole-Vector2(0,35),INK,9,true)
		draw_line(hole,hole-Vector2(0,35),GOLD,4,true)
	_paper(Rect2(196,-25,458,106),INK,14)
	_paper(BANNER,RED,14)
	for x in [253,585]: _star(Vector2(x,20),16+1.5*sin(pulse*3),GOLD)
	_text("双 人 同 台",420,19,48,PAPER)
	var center: Vector2=actions.close.get_center()
	draw_circle(center,23,RED if heat.get("close",0.0)>0 else INK,true,-1,true)
	for j in [-1,1]: draw_line(center-Vector2(9,9*j),center+Vector2(9,9*j),PAPER,4,true)
	for x in range(32,810,15): draw_line(Vector2(x,397),Vector2(x+8,397),RUST,2,true)
	if not online:
		_text("局 域 网 联 机",420,114,24,TEAL)
		_text("演员姓名",155,187,28,INK)
		_text("房主地址",155,282,28,INK)
		var info: String=room.status
		if info.is_empty(): info="同一台电脑双开？填写 127.0.0.1"
		_text(info,420,353,23,RUST)
		if pending: _button("cancel","取消连接",GOLD)
		else:
			_button("host","开放舞台",GOLD)
			_button("join","加入舞台",RED)
	else:
		var capacity: String="同台中   2 / 2" if room.admitted else "舞台已开放   1 / 2"
		_text(capacity,420,107,28,TEAL)
		_paper(Rect2(62,148,164,52),TEAL)
		_text("来客" if room.guest else "房主",144,174,25,PAPER)
		_text("自己",715,175,23,RUST)
		_paper(Rect2(62,231,164,52),RED if room.admitted else RUST)
		_text("房主" if room.guest else "来客",144,257,25,PAPER)
		var actor: String=room.remote.label if room.remote else ""
		if actor.is_empty(): actor="正在入场" if room.admitted else "等待入场"
		_text(actor,457,257,28,INK,390)
		if room.admitted: _star(Vector2(715,257),18,GOLD)
		else:
			for i in 3: draw_circle(Vector2(690+i*16,257-4*sin(pulse*5-i)),5,RUST,true,-1,true)
		draw_line(Vector2(60,301),Vector2(778,301),Color("b27a50"),2,true)
		if room.guest: _text("已连接房主的舞台",420,347,25,TEAL)
		else:
			_text("房主地址",144,347,23,RUST)
			_text(ips[ip_index],377,347,27,INK,255)
			if actions.has("next"): _button("next","›",PAPER,32)
			_button("copy","已复制" if copied>0 else "复制地址",GOLD,22)
		var leave: String="离开舞台" if room.guest else "关闭舞台"
		_button("leave","确定"+leave+"？" if confirm else leave,RED if confirm else PAPER,25)
		_button("back","取消" if confirm else "回到舞台",GOLD)

func _act(key: String) -> void:
	_save_name()
	kick=1
	room.stage.sound.cue("tap")
	match key:
		"host": room.host()
		"join": room.join(address.text.strip_edges())
		"cancel": room.leave(false)
		"close": dismiss()
		"back":
			if confirm: confirm=false
			else: dismiss()
		"leave":
			if confirm: room.depart()
			else: confirm=true
		"copy":
			DisplayServer.clipboard_set(ips[ip_index])
			copied=1.5
		"next":
			ip_index=(ip_index+1)%ips.size()
			copied=0
	_layout()
	queue_redraw()

func _inside(p: Vector2) -> bool:
	# 外框和凸出的红色招牌都属于吊牌；留少量边距给晃动中的边缘。
	return BOARD.grow(9).has_point(p) or BANNER.grow(6).has_point(p) or \
		p.distance_squared_to(Vector2(0,397))<=256 or p.distance_squared_to(Vector2(840,397))<=256

func _input(event: InputEvent) -> void:
	if not visible or closing>0: return
	if event.is_action_pressed("ui_cancel"):
		if confirm: confirm=false
		else: dismiss()
		get_viewport().set_input_as_handled()
		return
	if event.device==InputEvent.DEVICE_ID_EMULATION: return
	if not ((event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch): return
	var id: int=event.index if event is InputEventScreenTouch else -1
	var p: Vector2=get_global_transform_with_canvas().affine_inverse()*event.position
	if event.pressed:
		if age<0.42 or press_id!=-2: return
		if not _inside(p):
			outside_start=event.position
			press_id=id
			get_viewport().set_input_as_handled()
			return
		for key in actions:
			if actions[key].has_point(p):
				pressed=key
				press_id=id
				get_viewport().set_input_as_handled()
				return
	elif press_id==id:
		var key:=pressed
		press_id=-2
		pressed=""
		get_viewport().set_input_as_handled()
		if event.canceled: return
		if key.is_empty():
			# 用屏幕坐标计算位移，吊牌自己的运动不算玩家拖动。
			if not _inside(p) and outside_start.distance_to(event.position)<22: dismiss()
		elif actions.has(key) and actions[key].has_point(p): _act(key)
