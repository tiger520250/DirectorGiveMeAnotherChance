extends "res://theatre/print_layer.gd"
## 台口内的纸件和票根随布景一起被幕布遮住。边角控件留在台框外。
func _draw() -> void:
	if not theatre.menu or theatre.guide: return
	var buttons: Dictionary = theatre.buttons()
	if theatre.show_run.state=="bill":
		_stage_program()
		for key in buttons:
			if key!="turn_page": _button(key,buttons[key])
	elif theatre.show_run.state=="":
		for key in buttons:
			if key not in ["audio","exit"]: theatre.marquee.ticket(self,key,buttons[key])
		theatre.marquee.foreground(self)


var reading := preload("res://theatre/line_reveal.gd").new()
var motion := preload("res://props/closeup_motion.gd").new()
var edition := ""
var turn := 0.0

func _process(dt: float) -> void:
	var run = theatre.show_run
	if not theatre.menu or not run or run.state!="bill":
		edition = ""
		return
	var key := str(run.proposal(),"/",run.page)
	if edition!=key:
		if edition!="": theatre.sound.cue("paper")
		edition = key
		turn = 0.0
		reading.start("".join(run.book.notes.slice(run.page*6,run.page*6+6)),3.55)
	motion.advance(dt)
	if theatre.get_node("House").cover<0.35:
		turn += dt
		if turn>0.10: reading.advance(dt)

func _stage_program() -> void:
	var run = theatre.show_run
	var book = run.book
	var paper := Rect2(230,138,638,545)
	for x in [422,754]:
		draw_line(Vector2(x,0),Vector2(x,158),INK,8)
		draw_line(Vector2(x,0),Vector2(x,158),GOLD,3)
	for i in [2,1,0]:
		var leaf := Rect2(paper.position+Vector2(i*6,i*6),paper.size)
		draw_rect(leaf.grow(5),INK)
		draw_rect(leaf,PAPER if i==0 else Color("d59b54"))
	draw_texture_rect(preload("res://props/letter_stock.png"),paper,false,Color(1,1,1,0.66))
	draw_rect(Rect2(231,138,34,545),Color("97262a"))
	for j in 5:
		var hole := Vector2(279,310+j*60)
		draw_circle(hole,9,INK)
		draw_line(hole-Vector2(44,0),hole,INK,11,true)
		draw_line(hole-Vector2(44,1),hole,GOLD,5,true)
	# 左边上方被外幕遮挡，剧本书签置于幕口内侧。
	_shape(Rect2(352,147,126,67),BLUE)
	_text("剧 本",Vector2(415,181),35,PAPER)
	for i in 2:
		var r: Rect2 = run.PLAY_TABS[i]
		var selected: bool = run.proposal()==(i==1)
		var over := r.has_point(get_local_mouse_position())
		r.position.y -= 4 if over else 0
		_shape(r,RED if selected else (GOLD if over else INK))
		_text("01  最后一封信" if i==0 else "02  求婚",r.get_center(),26,INK if over and not selected else PAPER)
		if selected: motion.glint(self,r.end-Vector2(15,6),0.3,14)
	var flip := 1.0-smoothstep(0,0.28,turn)
	draw_set_transform(Vector2(22*flip,0))
	draw_dashed_line(Vector2(317,295),Vector2(839,295),INK,2,8)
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
	var first: int = run.page*6
	var left := reading.count
	for i in mini(6,book.notes.size()-first):
		var y := 321+i*41+(7 if i>=2 else 0)+(6 if i>=4 else 0)
		var words: String = book.notes[first+i]
		var size := 31 if i==4 else (25 if i<2 else 24)
		var face := heavy if i<2 or i==4 else font
		var ink := BLUE if i<2 else (RED if i==4 else INK)
		if i in [0,2,4]:
			_shape(Rect2(307,y-17,74,34),ink)
			_text(["剧情","","动作","","台词"][i],Vector2(344,y),21,PAPER)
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
	draw_line(Vector2(274,571),Vector2(838,571),INK,3)
