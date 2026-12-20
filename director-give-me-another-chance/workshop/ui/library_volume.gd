extends PanelContainer
## 封面整本可点。由书架统一判定轻点和拖页。
const Print=preload("res://workshop/ui/ticket_print.gd")
const Motion=preload("res://theatre/house_motion.gd")
const Props=preload("res://workshop/ui/prop_print.gd")
const WIDTH:=316
const PRINT_HEIGHT:=184
var book_id:String
var builtin:bool
var held:=false
const INKS:=[Color("125451"),Color("852e2d"),Color("233e57"),Color("5e3648")]
const GOLD:=Color("ffd37c")
const ART={"last_cup":"Cup","toast":"Cup","porters":"Crate","satchel":"Letter","telegram":"Letter","last_letter":"Letter","proposal":"Ring","welcome":"Chair","doorstep":"Chair","station_message":"clock","last_train":"clock"}
var picture:String
var shade:Color
var lift:=0.0
var _tween:Tween

func _init(data:Dictionary,index:int) -> void:
	book_id=data.id
	builtin=data.builtin
	mouse_default_cursor_shape=CURSOR_POINTING_HAND
	mouse_filter=MOUSE_FILTER_PASS
	custom_minimum_size=Vector2(WIDTH,404)
	size_flags_vertical=SIZE_SHRINK_CENTER
	var margin:=StyleBoxEmpty.new()
	margin.set_content_margin_all(19)
	margin.content_margin_left=31
	margin.content_margin_top=PRINT_HEIGHT+17
	margin.content_margin_bottom=25
	add_theme_stylebox_override("panel",margin)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",9)
	column.mouse_behavior_recursive=MOUSE_BEHAVIOR_DISABLED
	add_child(column)
	var title:=_line(column,data.title,clampi(floori(235.0/maxi(1,data.title.length())),19,31),Color("231e26"))
	title.add_theme_stylebox_override("normal",Print.cut(Print.PAPER,26,9,11,9))
	tooltip_text=data.title
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.y=54
	var players:="%d 人" % data.min if data.min==data.max else "%d–%d 人" % [data.min,data.max]
	_line(column,"%s   ·   %d 幕   ·   %s" % [data.mode,data.acts,players],19,Print.CREAM)
	if not builtin:
		var version:="草稿" if data.revision<1 else "第 %d 版"%data.revision
		if data.get("modified",0)>0:
			var offset:int=Time.get_time_zone_from_system().bias
			var date:=Time.get_datetime_dict_from_unix_time(int(data.modified)+offset*60)
			version+="    %02d/%02d  %02d:%02d"%[date.month,date.day,date.hour,date.minute]
		_line(column,version,16,Color("eed9a7"))
	column.add_spacer(false)
	var open_hint:=_line(column,"翻 阅  ›",20,GOLD)
	open_hint.custom_minimum_size.y=39
	picture=data.get("cover","moon")
	if data.builtin: picture=ART.get(data.id,"masks" if data.mode=="合作" else picture)
	shade=INKS[index%INKS.size()] if data.builtin else INKS[{"rose":1,"star":0}.get(picture,2)]
	mouse_entered.connect(_hover.bind(1.0))
	mouse_exited.connect(_hover.bind(0.0))
	resized.connect(func(): pivot_offset=Vector2(size.x/2,size.y))

func hold(value:bool) -> void:
	held=value
	_hover(1.0 if held else 0.0)

func _hover(value:float) -> void:
	if held: value=1.4
	if _tween: _tween.kill()
	_tween=create_tween()
	_tween.tween_method(func(amount): lift=amount;scale=Vector2(1.0,1.0+lift*0.019);queue_redraw(),lift,value,0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _line(column:Control,text:String,px:int,ink:Color) -> Label:
	var line:=Label.new()
	line.text=text
	line.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size",px)
	line.add_theme_color_override("font_color",ink)
	column.add_child(line)
	return line

func _draw() -> void:
	var w:=size.x
	var h:=size.y
	var paper:=Rect2(0,0,w-6,h-11)
	draw_rect(Rect2(6,9,w-6,h-9),Print.INK)
	for i in 3: draw_rect(Rect2(6,h-11+i*2,w-10,2),Color("ffdf9a") if i!=1 else Color("b47041"))
	draw_rect(paper,shade)
	if lift>0.01: draw_rect(paper,Color(1.0,0.8,0.43,0.075*lift))
	draw_texture_rect_region(Print.STUB,paper,Rect2(28,25,198,70),Color(1,0.93,0.76,0.10))
	draw_rect(paper.grow(-7),GOLD.lerp(Color.WHITE,lift),false,1.6,true)
	draw_rect(Rect2(0,0,20,h-11),Color("120f1c88"))
	draw_line(Vector2(20,0),Vector2(20,h-11),GOLD,1.4,true)
	for y in [29,40,h-40,h-51]: draw_line(Vector2(1,y),Vector2(18,y),GOLD,3,true)
	for x in [31,w-24]:
		for y in [17,h-28]: draw_circle(Vector2(x,y),3,GOLD,true,-1,true)
	var center:=Vector2(w/2+6,112-3*lift)
	for i in 32:
		var d:=Vector2.from_angle(TAU*i/32)
		draw_line(center+d*69,center+d*(75+10*(i%2)+lift*4),GOLD,1.5,true)
	draw_circle(center,66,GOLD,true,-1,true)
	draw_circle(center,62,Print.INK,true,-1,true)
	for side in [-1,1]:
		var mark:=center+Vector2(106*side,0)
		draw_colored_polygon(PackedVector2Array([mark+Vector2.UP*17,mark+Vector2.RIGHT*5,mark+Vector2.DOWN*17,mark+Vector2.LEFT*5]),GOLD)
		draw_line(mark-Vector2(12,0),mark+Vector2(12,0),GOLD,2,true)
	_motif(center)
	draw_set_transform(Vector2.ZERO)
	for side in [-1,1]:
		var end:=Vector2(center.x+side*62,h-46)
		draw_line(end,end+Vector2(side*56,0),GOLD,1.3,true)
		draw_circle(end,2.4,GOLD,true,-1,true)
	if not builtin:
		var x:=w-68
		var ribbon:=PackedVector2Array([Vector2(x,0),Vector2(x+39,0),Vector2(x+39,79),Vector2(x+20,68),Vector2(x,79)])
		draw_colored_polygon(ribbon,Print.SEAL)
		draw_polyline(ribbon,GOLD,1.5,true)
		for i in 2: draw_string(get_theme_default_font(),Vector2(x+9,29+i*24),"我的"[i],HORIZONTAL_ALIGNMENT_LEFT,-1,20,Print.CREAM)

func _motif(at:Vector2) -> void:
	if picture in ["Cup","Chair","Crate","Letter","Ring"]:
		Props.icon(self,picture,at,106)
		return
	draw_set_transform(at,0,Vector2.ONE*1.08)
	var center:=Vector2.ZERO
	match picture:
		"masks": draw_texture_rect(preload("res://workshop/ui/print/masks.png"),Rect2(center-Vector2(83,50),Vector2(166,100)),false)
		"clock":
			draw_circle(center,44,Print.CREAM,true,-1,true)
			for i in 12:
				var d:=Vector2.RIGHT.rotated(TAU*i/12)
				draw_line(center+d*34,center+d*40,Print.INK,3,true)
			draw_polyline(PackedVector2Array([center+Vector2(-19,-13),center,center+Vector2(10,-28)]),Print.INK,5,true)
			draw_circle(center,5,Print.SEAL,true,-1,true)
		"moon":draw_texture_rect(Motion.MOON,Rect2(center-Vector2.ONE*58,Vector2.ONE*116),false)
		"rose":
			for i in 6: draw_circle(center+Vector2.from_angle(TAU*i/6)*23,17,Color("ef5134"),true,-1,true)
			draw_circle(center,14,GOLD,true,-1,true)
		"star":
			var pts:=PackedVector2Array()
			for i in 10: pts.append(center+Vector2.UP.rotated(i*PI/5)*(44 if i%2==0 else 20))
			draw_colored_polygon(pts,GOLD)
