extends "res://theatre/print_layer.gd"
## 台口内的纸件和票根随布景一起被幕布遮住。边角控件留在台框外。
func _draw() -> void:
	if not theatre.menu: return
	var buttons: Dictionary = theatre.buttons()
	if theatre.room.dancing() and theatre.room.dance.phase=="bill":
		_stage_program(theatre.room.dance)
		if not buttons.has("dance_home"): return
		_button("dance_home",buttons.dance_home)
		_button("dance_ready",theatre.show_run.PROGRAM_CONFIRM)
	elif theatre.show_run.state=="bill":
		_stage_program()
		for key in buttons:
			if key in ["leave_bill","perform"]: _button(key,buttons[key])
	elif theatre.show_run.state=="":
		for key in buttons:
			if key not in ["audio","exit","face","talk"]: theatre.marquee.ticket(self,key,buttons[key])
		theatre.marquee.foreground(self)


var reading := preload("res://theatre/line_reveal.gd").new()
var motion := preload("res://props/closeup_motion.gd").new()
var last_slot:=-1
var edition := ""
var turn := 0.0
var notes := PackedStringArray()

func _process(dt: float) -> void:
	var run = theatre.show_run
	var duet=theatre.room.dance if theatre.room and theatre.room.dancing() and theatre.room.dance.phase=="bill" else null
	if not theatre.menu or not run or (not duet and run.state!="bill"):
		edition = ""
		last_slot=-1
		return
	var key := "duet/%s"%duet.edition if duet else str(run.book.resource_path,"/",run.page)
	if edition!=key:
		if edition!="": theatre.sound.cue("paper")
		edition = key
		turn = 0.0
		notes=PackedStringArray(duet.notes() if duet else run.book.notes.slice(run.page*6,run.page*6+6))
		reading.start("".join(notes),3.55)
	if last_slot>=0 and last_slot!=run.catalog.first and turn>0.08: theatre.sound.cue("shelf")
	last_slot=run.catalog.first
	run.catalog.offset=move_toward(run.catalog.offset,0,dt*1200)
	motion.advance(dt)
	if theatre.get_node("House").cover<0.35:
		turn += dt
		if turn>0.10: reading.advance(dt)

func _stage_program(duet=null) -> void:
	var run = theatre.show_run
	var book = run.book
	var paper := Rect2(230,138,638,545)
	for x in [422,754]:
		draw_line(Vector2(x,0),Vector2(x,158),INK,8,true)
		draw_line(Vector2(x,0),Vector2(x,158),GOLD,3,true)
	for i in [2,1,0]:
		var leaf := Rect2(paper.position+Vector2(i*6,i*6),paper.size)
		draw_rect(leaf.grow(5),INK,true,-1,true)
		draw_rect(leaf,PAPER if i==0 else Color("d59b54"),true,-1,true)
	draw_texture_rect(preload("res://props/letter_stock.png"),paper,false,Color(1,1,1,0.66))
	draw_rect(Rect2(231,138,34,545),Color("97262a"),true,-1,true)
	for j in 5:
		var hole := Vector2(279,310+j*60)
		draw_circle(hole,9,INK,true,-1,true)
		draw_line(hole-Vector2(44,0),hole,INK,11,true)
		draw_line(hole-Vector2(44,1),hole,GOLD,5,true)
	var catalog=run.catalog
	catalog.sync(book,duet)
	var bounds:=Rect2(400,145,400,72)
	for i in range(maxi(0,catalog.first-1),mini(catalog.count,catalog.first+4)):
		var tab:Rect2=catalog.slot(i).intersection(bounds)
		if tab.size.x<20: continue
		var selected:bool=i==catalog.current
		var hot:bool=tab.has_point(get_local_mouse_position()) and not theatre.room.guest
		var item:Array=catalog.entry(i)
		var ink:=INK if hot and not selected else PAPER
		_shape(tab,RED if selected else (GOLD if hot else BLUE),6)
		if tab.size.x<90: continue
		var at:=tab.get_center()
		var size:=clampi(int((tab.size.x-14)/maxi(1,item[0].length())),12,24)
		_text(item[0],at-Vector2(0,12),size,ink)
		_text(item[1],at+Vector2(0,17),17,GOLD if ink==PAPER else BLUE)
		if selected: motion.glint(self,tab.end-Vector2(12,9),0.25,11)
	for side in [-1,1]:
		var on:bool=catalog.first>0 if side<0 else catalog.first+3<catalog.count
		if on and not theatre.room.guest:
			var mid:=Vector2(375 if side<0 else 828,181)
			draw_circle(mid,21,RED,true,-1,true)
			mid.x+=side*1.5*sin(motion.clock*4)
			draw_polyline([mid+Vector2(-side*7,-13),mid+Vector2(side*5,0),mid+Vector2(-side*7,13)],PAPER,4,true)
	var flip := 1.0-smoothstep(0,0.28,turn)
	draw_set_transform(Vector2(22*flip,0))
	draw_dashed_line(Vector2(317,295),Vector2(839,295),INK,2,8)
	if duet:
		draw_set_transform(Vector2.ZERO)
		_cast(duet)
	else:
		_text("你饰 · "+book.lead,Vector2(536,257),31,BLUE)
		if book.notes.size()>6:
			var tab: Rect2 = run.buttons().turn_page
			var over := tab.has_point(get_local_mouse_position())
			_shape(tab.grow(-6),GOLD if over else BLUE)
			_text("下页 1/2 ›" if run.page==0 else "‹ 上页 2/2",tab.get_center(),22,INK if over else PAPER)
		else: _text("第 一 场",Vector2(752,258),22,Color("994327"))
		draw_set_transform(Vector2(370+22*flip,259),-0.09+0.065*sin(motion.clock*2))
		if run.proposal(): preload("res://props/ring.gd").jewel(self,Vector2.ZERO,0.82)
		else: theatre.props.get_node("Letter").draw_badge(self,Rect2(-41,-24,82,48))
		draw_set_transform(Vector2.ZERO)
	var left := reading.count
	for i in notes.size():
		var y := 321+i*41+(7 if i>=2 else 0)+(6 if i>=4 else 0)
		var words: String = notes[i]
		var size := 31 if i==4 else (25 if i<2 else 24)
		var face := heavy if i<2 or i==4 else font
		var ink := BLUE if i<2 else (RED if i==4 else INK)
		if i in [0,2,4]:
			_shape(Rect2(307,y-17,74,34),ink)
			var tag:String="合拍" if duet and duet.program.get("silent",false) and i==4 else ["剧情","","动作","","台词"][i]
			_text(tag,Vector2(344,y),21,PAPER)
		var part := words.left(clampi(left,0,words.length()))
		var base := Vector2(393,y+(face.get_ascent(size)-face.get_descent(size))*0.5).round()
		draw_string(face,base,part,HORIZONTAL_ALIGNMENT_LEFT,-1,size,ink)
		if i==4 and part.length()>0:
			var w := face.get_string_size(part,0,-1,size).x
			draw_line(Vector2(394,y+19),Vector2(394+w,y+16),Color(RED,0.69),3,true)
		left -= words.length()
	if flip>0:
		var x := 850-525*flip
		draw_line(Vector2(x,299),Vector2(x-24,561),Color(Color.WHITE,flip*0.48),36,true)
	draw_line(Vector2(274,571),Vector2(838,571),INK,3,true)

func _cast(d) -> void:
	_text("选角",Vector2(344,255),26,BLUE)
	for role in 2:
		var r:Rect2=d.ROLE_RECTS[role]
		var owner:int=d.cast.find(role)
		var mine:bool=owner==d.player
		var hot:bool=(d.solo or mine or owner<0) and r.has_point(get_local_mouse_position())
		if hot: r.position.y-=3
		_shape(r.grow(2),INK)
		_shape(r,RED if mine else (BLUE if owner>=0 else (GOLD if hot else PAPER)))
		var at:=r.get_center()
		var icon:=at-Vector2(74,0)
		var angle:=sin(motion.clock*2.0+role)*0.13
		if role==0:
			draw_set_transform(icon,angle,Vector2.ONE*0.17)
			draw_texture(theatre.marquee.House.MOON,Vector2(-144,-144))
			draw_set_transform(Vector2.ZERO)
		else:
			theatre.marquee._star(self,icon,26,INK,angle)
			theatre.marquee._star(self,icon,20,GOLD,angle)
		var name_tag:String=d.Book.ROLES[role]
		if owner>=0 and (mine or not d.solo or not d.competitive): name_tag+=" · 你" if mine else " · "+d.partner_title()
		if not d.solo and mine and hot and not DisplayServer.is_touchscreen_available(): name_tag="让出"+name_tag.get_slice(" ",0)
		_text(name_tag,at+Vector2(20,0),23 if owner>=0 else 27,PAPER if owner>=0 else INK)

func on_shelf(p:Vector2) -> bool:
	if not theatre.menu or theatre.room.guest or theatre.detail.visible or theatre.room.panel_open or theatre._pending!="": return false
	return (theatre.show_run.state=="bill" or (theatre.room.dancing() and theatre.room.dance.phase=="bill")) and theatre.show_run.catalog.STRIP.has_point(p)
