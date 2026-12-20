extends "res://theatre/actor_handles.gd"
const SLIP := preload("res://theatre/art/slip.png")
const Tasks = preload("res://theatre/tasks.gd")
var strikes := [0.0,0.0,0.0,0.0]


func _draw() -> void:
	if not is_instance_valid(body): return
	var cue=theatre.room.exit_cue
	if cue and not cue.returned and (cue.solo or cue.duet):
		_caption()
		if cue.can_leave(theatre): _button("depart",cue.BUTTON)
		return
	if not theatre.menu:
		if theatre.workshop_run:
			var play=theatre.workshop_run
			for role in play.satchel.wearers:
				var actor=play.ensemble.actors.get(role)
				if is_instance_valid(actor) and actor.is_visible_in_tree(): _costume_bag(actor)
		elif theatre.show_run.live() or theatre.curtain_call: _costume_bag(body)
	if theatre.detail.visible: return
	var buttons: Dictionary = theatre.buttons()
	if not theatre.intermission: theatre.speech_cards.draw(self,buttons)
	if theatre.room.dancing() and theatre.room.dance.phase!="opening":
		theatre.room.dance.cards.draw(self,theatre.room.dance)
		return
	if theatre.curtain_call:
		if theatre.workshop_run: theatre.workshop_run.paint(self)
		else: _bow_lights()
		if theatre.can_pose():
			draw_set_transform(body.position)
			_handles()
			draw_set_transform(Vector2.ZERO)
	elif not theatre.menu:
		if theatre.workshop_run: theatre.workshop_run.paint(self)
		elif theatre.show_run.state=="" and not theatre.training: _ticket()
		elif theatre.show_run.live(): 
			theatre.show_run.sheet.paint(self,theatre.show_run)
			theatre.show_run.sheet.pressure(self,theatre.show_run)
		draw_set_transform(body.position)
		_grab_hint()
		_handles()
		draw_set_transform(Vector2.ZERO)
		if not theatre.intermission: _prop_marks()
	if theatre.menu_active(): _handles()
	if not theatre.menu: _caption()
	if theatre.intermission:
		draw_rect(Rect2(-400,-300,2400,1500),Color("10131ddd"),true,-1,true)
		for x in [600,1000]: draw_line(Vector2(x,-300),Vector2(x,231),GOLD,5,true)
		var board := Rect2(516,206,568,486)
		draw_rect(board.grow(9),INK,true,-1,true)
		draw_rect(board,BLUE,true,-1,true)
		draw_rect(board.grow(-10),GOLD,false,4,true)
		_text("中 场 休 息",Vector2(800,275),51,PAPER)
		draw_line(Vector2(584,315),Vector2(1016,315),GOLD,2,true)
	for key in buttons:
		if key in ["mirror_board","workshop_door","workshop_bag"] or buttons.has("near:"+key): continue
		if theatre.menu:
			if key in ["audio","exit","workshop"]: theatre.marquee.ticket(self,key,buttons[key])
			elif key in ["face","talk"]: _button(key,buttons[key])
		else: _button(key,buttons[key])
	if theatre.menu:
		if theatre.show_run.state=="bill" and theatre.subtitle.is_empty():
			if theatre.workshop_bill.active():
				_text(theatre.workshop_bill.caption(),Vector2(752,828),32,PAPER)
				return
			_text("「"+theatre.show_run.book.lead+"」   ×   「"+theatre.show_run.book.partner+"」",Vector2(752,828),35,PAPER)
		else: _caption()


func ticket_transform() -> Transform2D:
	if theatre.props.room:
		return Transform2D(0.025, Vector2(0.87,0.87), 0.0, Vector2(theatre.ticket_x,56))
	return Transform2D(deg_to_rad(3 + 0.55*sin(theatre.time * 2.0)),Vector2(theatre.ticket_x,179))


func _ticket() -> void:
	if theatre.ticket_x >= 1600: return
	draw_set_transform_matrix(ticket_transform())
	if theatre.props.room:
		var slip := Rect2(0,86,305,216)
		draw_rect(Rect2(slip.position+Vector2(6,6),slip.size),INK,true,-1,true)
		draw_rect(slip,PAPER,true,-1,true)
		draw_rect(slip,INK,false,4,true)
		draw_rect(slip.grow(-8),RED,false,2,true)
	else:
		draw_texture(SLIP,Vector2(0,-100))
	for i in 4:
		var y := 123+i*48
		draw_rect(Rect2(31,y-9,19,19),INK,false,2.4,true)
		var label: String = Props.LABELS[i] if theatre.props.room else Tasks.LABELS[i]
		var len_px := heavy.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,31).x
		_text(label, Vector2(73+len_px/2,y),31,INK)
		draw_line(Vector2(24,y+24),Vector2(273,y+24),Color(INK,0.42),1.5,true)
		if strikes[i] > 0:
			InkStamp.stroke(self, [Vector2(25,y-3),Vector2(39,y+8),Vector2(63,y-20)], RED, 6, true)
			draw_line(Vector2(64,y+5), Vector2(64+(len_px+26)*strikes[i],y+5-strikes[i]*11),RED,5,true)
	draw_set_transform(Vector2.ZERO)


func _grab_hint() -> void:
	if input.body!=body: return
	var props: Props = theatre.props
	var box = props.get_node("Crate")
	if theatre.room.coop and theatre.room.coop.held:
		var at:Vector2=theatre.room.coop.held.position
		_shape(Rect2(at-Vector2(52,18),Vector2(104,36)),INK)
		_text("合抬中",at,22,GOLD)
	elif box.visible and not box.lifted() and ((props.focus==box and props.focus_part in [0,1]) or (props.candidate==box and props.hand in [0,1]) or not box.grips.is_empty()):
		var pos:Vector2=box.position+Vector2(0,16)
		_shape(Rect2(pos-Vector2(58,19),Vector2(116,38)),INK)
		_text("还需一手" if box.grips.size() else "需双手",pos,22,GOLD)
	if props.focus and not props.focus.net_taken and props.focus_part in [0,1] and props.automatic and props.focus.platform > 0:
		var p := body.controls[props.focus_part]
		InkStamp.arc(self, p, 34, -PI/2, -PI/2 + TAU*props.timer/Props.HOLD_TIME, 36, GOLD, 6, true)
		var label := "松开握住" if props.timer >= Props.HOLD_TIME else "按住抓取"
		_shape(Rect2(p-Vector2(70,93),Vector2(140,42)), INK)
		_text(label, p-Vector2(0,72), 25, PAPER)


func _caption() -> void:
	var line: String = theatre.subtitle
	if line.is_empty() or theatre.actor_speaking: return
	if theatre.offstage:
		var door=theatre.get_node("Door")
		var occupied: Array[Rect2] = []
		theatre.speech_cards.paint(self,heavy,theatre.reveal.partial(),door.position+door.KNOCKER,occupied)
		return
	draw_line(Vector2(546,790), Vector2(683,790), GOLD,2, true)
	draw_line(Vector2(824,790), Vector2(960,790), GOLD,2, true)
	_shape(Rect2(689,768,126,42),RED if not theatre.audience_speaking else BLUE)
	var who := "观 众" if theatre.audience_speaking else "导 演"
	if theatre.workshop_run and theatre.workshop_run.caption_source!="":
		who = theatre.workshop_run.caption_source
	_text(who,Vector2(752,788),27,PAPER)
	var words := "「" + line + "」"
	var size := 38
	var width := heavy.get_string_size(words,0,-1,size).x
	if width>878:
		size = maxi(1,int(size*878/width))
		width = heavy.get_string_size(words,0,-1,size).x
	var at := Vector2(752-width/2,848)
	at.y += (heavy.get_ascent(size)-heavy.get_descent(size))*0.5
	var visible_words: String = "「" + theatre.reveal.partial()
	if theatre.reveal.count==line.length(): visible_words += "」"
	draw_string_outline(heavy,at.round(),visible_words,0,-1,size,8,INK)
	draw_string(heavy,at.round(),visible_words,0,-1,size,PAPER)


func _local_bag(actor:Body) -> Vector2:
	return actor.rig.position+Vector2(-42,-12).rotated(actor.chest.rotation)

func local_clasp(actor:Body) -> Vector2:
	return _local_bag(actor)+Vector2(0,90*0.19).rotated(actor.chest.rotation+0.1)

func bag_center() -> Vector2:
	var actor:Body=get_parent().pointer.body
	return to_local(actor.to_global(_local_bag(actor)))


func bag_clasp() -> Vector2:
	var actor:Body=get_parent().pointer.body
	return to_local(actor.to_global(local_clasp(actor)))


# 金色刻线留在轮廓外，手挡住搭扣时仍然可见。
func _shine(center: Vector2, radius: float, ready: bool) -> void:
	var pulse := 0.5+0.5*sin(theatre.time*3.4)
	var tint := PAPER if ready else GOLD
	var at := center+Vector2(0.77,-0.72)*radius
	var size := 13.0+6*pulse if ready else 7.0+7*pulse
	for i in 4:
		var angle := PI*0.5*i
		var span := 0.49 if ready else 0.17+0.08*pulse
		InkStamp.arc(self, center,radius,angle-span,angle+span,18,INK,6,true)
		InkStamp.arc(self, center,radius,angle-span,angle+span,18,tint,3,true)
	for edge in [true,false]:
		var star := PackedVector2Array()
		for j in 8:
			var extent := size if j%2==0 else size*0.29
			star.append(at+Vector2.RIGHT.rotated(j*PI/4.0)*(extent+(3 if edge else 0)))
		InkStamp.fill(self, star,INK if edge else PAPER)


func _prop_marks() -> void:
	var run = theatre.show_run
	if run.state in ["door","invited"]:
		var door = theatre.get_node("Door")
		_shine(door.position+door.KNOCKER,39,run.contact_hand("enter")>=0)
	if (run.outside() or run.state=="scene") and run.bag_track.step<5:
		_shine(bag_clasp(),43,run.contact_hand("bag")>=0)
	for item in theatre.props.items:
		if item.visible and item.inspectable():
			var p: Vector2 = theatre.to_local(item.global_position)
			if not item.fixed:
				_shine(p,46,true)
				continue
			var radius: float = item.size.x*0.5+5
			_shine(p,radius,true)
			var tag: Rect2 = item.detail_tag(p,theatre.time)
			draw_rect(tag.grow(4),INK)
			draw_rect(tag,GOLD)
			_text(item.action_label(),tag.get_center(),26,INK)


func _costume_bag(actor:Body) -> void:
	var top := to_local(actor.arms[1].global_position)
	var hip := to_local(actor.to_global(_local_bag(actor)))
	draw_line(top,hip,INK,15,true)
	draw_line(top,hip,Color("aa3423"),8,true)
	draw_line(top,hip,GOLD,2,true)
	draw_set_transform(hip,actor.chest.rotation+0.1,Vector2.ONE*0.19)
	preload("res://props/entry_view.gd").satchel(self,0,0)
	draw_set_transform(Vector2.ZERO)


func _bow_lights() -> void:
	var run = theatre.show_run
	var t: float = theatre.curtain_call.elapsed
	var reveal := smoothstep(0.0,0.6,t)
	var report = run.reception
	var at := Vector2(799,122-200*(1-reveal))
	var color := BLUE if run.successful() else RED
	var card := Rect2(at-Vector2(312,48),Vector2(624,96))
	for side in [-1,1]:
		var pin := at+Vector2(side*271,-42)
		draw_line(Vector2(pin.x,0),pin,INK,7,true)
		draw_line(Vector2(pin.x,0),pin,GOLD,3,true)
	draw_rect(Rect2(card.position+Vector2(6,7),card.size),INK,true,-1,true)
	draw_rect(card.grow(4),INK,true,-1,true)
	draw_rect(card,PAPER,true,-1,true)
	draw_rect(card.grow(-6),Color("c79352"),false,2,true)
	var stamp := Rect2(card.position+Vector2(14,14),Vector2(165,68))
	_shape(stamp,color)
	_text(report.verdict,stamp.get_center(),31,PAPER)
	_text("《"+run.book.title+"》  ·  演出记录",at+Vector2(87,-20),21,BLUE)
	var length_px := heavy.get_string_size(report.reason,0,-1,26).x
	var size := mini(26,int(26*411/maxf(1,length_px)))
	_text(report.reason,at+Vector2(87,16),size,INK)
	if theatre.subtitle.is_empty():
		_text("《%s》  ·  %s"%[run.book.title,run.reception.title],Vector2(752,830),35,GOLD)
	if run.ending=="cut": return
	for i in 76:
		var u := (t-0.023*i)/3.3
		if u<0 or u>=1: continue
		var p := Vector2(182+(i*113)%1230+40*sin(i+u*9),18+686*u)
		if p.distance_to(body.controls[Body.HEAD]+body.position)<82: continue
		draw_set_transform(p,i+t*3,Vector2(0.3+absf(sin(t*5+i)),1))
		draw_rect(Rect2(-4,-8,8,16),[PAPER,RED,GOLD][i%3],true,-1,true)
	draw_set_transform(Vector2.ZERO)
