extends "res://theatre/print_layer.gd"
const SLIP := preload("res://theatre/art/slip.png")
const Tasks = preload("res://theatre/tasks.gd")
var strikes := [0.0,0.0,0.0,0.0]


func _draw() -> void:
	if not is_instance_valid(body): return
	if not theatre.menu:
		if theatre.show_run.live() or theatre.curtain_call: _costume_bag()
	if theatre.detail.visible: return
	if theatre.show_run.state=="review":
		_bow_lights()
		if theatre.can_pose():
			draw_set_transform(body.position)
			_handles()
			draw_set_transform(Vector2.ZERO)
	elif not theatre.menu:
		if theatre.show_run.state=="": _ticket()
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
	if theatre.guide:
		_help()
	if theatre.intermission:
		draw_rect(Rect2(-400,-300,2400,1500),Color("10131ddd"))
		for x in [600,1000]: draw_line(Vector2(x,-300),Vector2(x,231),GOLD,5)
		var board := Rect2(516,206,568,486)
		draw_rect(board.grow(9),INK)
		draw_rect(board,BLUE)
		draw_rect(board.grow(-10),GOLD,false,4)
		_text("中 场 休 息",Vector2(800,275),51,PAPER)
		draw_line(Vector2(584,315),Vector2(1016,315),GOLD,2)
	var buttons: Dictionary = theatre.buttons()
	for key in buttons:
		if buttons.has("near:"+key): continue
		if theatre.menu and not theatre.guide:
			if key in ["audio","exit"]: theatre.marquee.ticket(self,key,buttons[key])
		else: _button(key,buttons[key])
	if theatre.menu and not theatre.guide:
		if theatre.show_run.state=="bill" and theatre.subtitle.is_empty():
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
		draw_rect(Rect2(slip.position+Vector2(6,6),slip.size),INK)
		draw_rect(slip,PAPER)
		draw_rect(slip,INK,false,4)
		draw_rect(slip.grow(-8),RED,false,2)
	else:
		draw_texture(SLIP,Vector2(0,-100))
	for i in 4:
		var y := 123+i*48
		draw_rect(Rect2(31,y-9,19,19),INK,false,2.4)
		var label: String = Props.LABELS[i] if theatre.props.room else Tasks.LABELS[i]
		var len_px := heavy.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,31).x
		_text(label, Vector2(73+len_px/2,y),31,INK)
		draw_line(Vector2(24,y+24),Vector2(273,y+24),Color(INK,0.42),1.5)
		if strikes[i] > 0:
			draw_polyline([Vector2(25,y-3),Vector2(39,y+8),Vector2(63,y-20)], RED, 6, true)
			draw_line(Vector2(64,y+5), Vector2(64+(len_px+26)*strikes[i],y+5-strikes[i]*11),RED,5,true)
	draw_set_transform(Vector2.ZERO)


func _grab_hint() -> void:
	var props: Props = theatre.props
	var box = props.get_node("Crate")
	if box.visible and not box.lifted() and (props.focus == box or props.candidate == box or box.grips.size() == 1 or (props.room and not props.done[2] and absf(box.position.x - body.rig.position.x) < 340)):
		var pos := Vector2(box.position.x, box.top() - 36)
		for item in props.items:
			if item != box and Rect2(pos-Vector2(78,21),Vector2(156,42)).intersects(Rect2(item.position-item.extent(),item.extent()*2)):
				pos.y = item.position.y - item.extent().y - 32
		if box.self_modulate.a < 0.99:
			pos.x += 184 if pos.x >= body.rig.position.x else -184
			pos.x = clampf(pos.x, 231 - body.position.x, 1369 - body.position.x)
			pos.y += 72
		_shape(Rect2(pos - Vector2(78,21), Vector2(156,42)), INK)
		_text("还需一手" if box.grips.size() else "需双手", pos, 25, GOLD)
	if props.focus and props.focus_part in [0,1] and props.automatic and props.focus.platform > 0:
		var p := body.controls[props.focus_part]
		draw_arc(p, 34, -PI/2, -PI/2 + TAU*props.timer/Props.HOLD_TIME, 36, GOLD, 6, true)
		var label := "松开握住" if props.timer >= Props.HOLD_TIME else "按住抓取"
		_shape(Rect2(p-Vector2(70,93),Vector2(140,42)), INK)
		_text(label, p-Vector2(0,72), 25, PAPER)


func _grip(p: Vector2, active: bool) -> void:
	# 抓住时收紧光圈。只有手指超出可达范围时才画出牵引线。
	var radius := 21.0 if active else 25.0
	var distance := p.distance_to(input.point)
	if active and not input.adjusting and body.held >= 0 and distance > 38:
		var direction := p.direction_to(input.point)
		var end := p + direction * minf(distance, 180)
		draw_dashed_line(p + direction*radius, end, INK, 4, 8)
		draw_dashed_line(p + direction*radius, end, GOLD, 2, 8)
	for j in 4:
		var a := PI*0.5*j + 0.21
		draw_arc(p, radius, a, a+1.15, 16, INK, 6, true)
		draw_arc(p, radius, a, a+1.15, 16, GOLD if active else PAPER, 3, true)


func _brace_marks() -> void:
	# 接触台面的关节下方画一道短金线，与悬空的抓取点区分。
	if body.fallen and not body.on_floor(): return
	for part in body.contacts:
		if part in [Body.FOOT, Body.FOOT+1]: continue
		var p: Vector2 = body.contacts[part] + Vector2.DOWN * 5
		var bar := Vector2(17, 0)
		draw_line(p - bar, p + bar, INK, 8, true)
		draw_line(p - bar, p + bar, GOLD, 4, true)


# 只复绘选中肢体的贴图，沿用当前皮肤、镜像与骨骼变换。完全被遮住仍能看到动作。
func _ghost(part: int) -> void:
	if part < 0: return
	var chain := body.chain_for(part)
	var bones := [chain, chain.middle, chain.tip] if chain else [body.neck if part == Body.HEAD else body.chest]
	var to_overlay := global_transform.affine_inverse()
	for bone in bones:
		var sprite: Sprite2D = bone.get_node("Art")
		if not sprite.texture: continue
		var matrix := to_overlay * sprite.global_transform
		if sprite.flip_h: matrix.x = -matrix.x
		draw_set_transform_matrix(matrix)
		draw_texture_rect(sprite.texture, sprite.get_rect(), false, Color(1,0.93,0.76,0.61))
		if bone == body.neck and body.rig.skin.face:
			draw_set_transform_matrix(to_overlay*bone.global_transform*Transform2D(0,Vector2(-72,-130)))
			body.rig.skin.face.draw_face(self,body.rig.expression)
	draw_set_transform(body.position)


func _adjuster() -> void:
	var pos := body.controls[input.focused]
	var handle := input.point if input.adjusting else input.adjuster()
	var delta := handle - pos
	draw_line(pos + delta.normalized()*25, handle, INK, 5, true)
	draw_line(pos + delta.normalized()*25, handle, GOLD, 2, true)
	draw_circle(handle, 23, INK, true, -1, true)
	draw_circle(handle, 19, GOLD, true, -1, true)
	if input.focused >= Body.KNEE:
		draw_line(handle-Vector2(13,0),handle+Vector2(13,0),INK,3,true)
		for side in [-1,1]:
			draw_polyline([handle+Vector2(side*6,-7),handle+Vector2(side*13,0),handle+Vector2(side*6,7)],INK,3,true)
	else:
		draw_arc(handle, 10, 0.1, 5.05, 30, INK, 3.5, true)
		draw_colored_polygon([handle+Vector2(9,-10),handle+Vector2(-1,-16),handle+Vector2(-1,-4)],INK)


func _handles() -> void:
	var active := input.selected
	_brace_marks()
	if not input.choices.is_empty():
		if input.candidate >= 0: _ghost(input.choices[input.candidate])
		for i in input.choices.size():
			draw_line(input.start,input.marker(i),PAPER,3,true)
		for i in input.choices.size():
			var mark := input.marker(i)
			var hot := input.candidate == i
			draw_circle(mark,Pointer.OPTION_RADIUS,INK,true,-1,true)
			if hot:
				draw_arc(mark,37,-PI/2,TAU*input.dwell/input.dwell_seconds-PI/2,48,GOLD,5,true)
			_text(Body.NAMES[input.choices[i]],mark,25,GOLD if hot else PAPER)
		return
	var focus := active if active >= 0 else input.focused
	_ghost(focus)
	if active < 0 and focus >= 0:
		var center := body.controls[focus]
		var radius := 72 if focus == Body.HEAD else 25
		draw_circle(center,radius,INK,false,6,true)
		draw_circle(center,radius,GOLD,false,3,true)
	if input.has_adjuster() and (active < 0 or input.adjusting): _adjuster()
	if body.danger > 0.68 and not body.fallen:
		var x := body.controls[8] + Vector2(80,-45)
		_text("！",x,66, RED if sin(theatre.time*24)>0 else INK)
	for i in body.controls.size():
		var p := body.controls[i]
		if i == input.focused and active < 0: continue
		if i == active:
			p = body.grip_point(i, input.start)
			_grip(p, true)
		elif active == -1 and i == input.hover and body.grip_point(i,input.point).distance_to(input.point) < 64:
			_grip(body.grip_point(i,input.point), false)
		elif focus == -1 and body.on_floor():
			if i == Body.FOOT or i == Body.FOOT+1:
				draw_circle(p,14,INK,true,-1,true)
				draw_circle(p,9,GOLD,true,-1,true)
		elif focus == -1 and theatre.assistance > 0:
			var fade := minf(1, theatre.assistance*2.0)
			if i == Body.HEAD:
				draw_circle(p,72,Color(GOLD,fade),false,3,true)
				continue
			draw_circle(p,12,Color(INK,fade),true,-1,true)
			draw_circle(p,8,Color(GOLD,fade),true,-1,true)
			draw_circle(p,18+sin(theatre.time*4)*2,Color(PAPER,fade),false,2,true)


func _caption() -> void:
	var line: String = theatre.subtitle
	if line.is_empty(): return
	if not theatre.offstage:
		draw_line(Vector2(546,790), Vector2(683,790), GOLD,2)
		draw_line(Vector2(824,790), Vector2(960,790), GOLD,2)
		_shape(Rect2(689,768,126,42),RED if not theatre.audience_speaking else BLUE)
		var who := "演 员" if theatre.actor_speaking else ("观 众" if theatre.audience_speaking else "导 演")
		_text(who,Vector2(752,788),27,PAPER)
	var words := "「" + line + "」"
	var size := 40 if theatre.offstage else 38
	var width := heavy.get_string_size(words,0,-1,size).x
	if width>878:
		size = maxi(1,int(size*878/width))
		width = heavy.get_string_size(words,0,-1,size).x
	var at := Vector2(752-width/2,820 if theatre.offstage else 848)
	at.y += (heavy.get_ascent(size)-heavy.get_descent(size))*0.5
	var visible_words: String = "「" + theatre.reveal.partial()
	if theatre.reveal.count==line.length(): visible_words += "」"
	draw_string(heavy,at.round(),visible_words,0,-1,size,PAPER)


func _help() -> void:
	draw_rect(Rect2(0,0,1600,900),Color(INK,0.81))
	_shape(Rect2(280,124,1060,670), INK,20)
	_shape(Rect2(268,109,1060,670), PAPER,20)
	_shape(Rect2(324,150,952,95),RED)
	_text("单指排练指南",Vector2(800,195),48,PAPER)
	var tips := [["手掌 · 手肘", "掌心撑地后上提解锁。选中手脚，拖弧箭头旋转。"], ["脚掌 · 膝盖", "拖膝迈步、下压跪地。选膝后拖双箭头换弯向。"], ["胸部 · 胯部", "拉胸弯腰，拉胯移重心。双手撑地、提脚后可翻胯。"], ["重叠 · 跌倒", "按住展开选项，停在名称上确认。拖金圈再调整。"], ["排练单", "点任务看提示。归位保留记录，退场后重新排练。"]]
	if theatre.props.room or theatre.props.has_items():
		tips[2] = ["抓取 · 放下", "家具轻放支撑，按住等金圈满再松手。也可点握住。"]
		tips[4] = ["书桌 · 信件", "拿起信后点左侧信封。拆到一半也能回舞台。"]
	for i in tips.size():
		var y := 297 + 70*i
		_text(tips[i][0],Vector2(455,y),31, Color("a32922"))
		_text(tips[i][1],Vector2(907,y),28,INK,false)
		draw_line(Vector2(343,y+33), Vector2(1256,y+33), Color(INK,0.27),2)


func bag_center() -> Vector2:
	return body.rig.position+body.position+Vector2(-42,-12).rotated(body.chest.rotation)


func bag_clasp() -> Vector2:
	return bag_center()+Vector2(0,90*0.19).rotated(body.chest.rotation+0.1)


# 金色刻线留在轮廓外，手挡住搭扣时仍然可见。
func _shine(center: Vector2, radius: float, ready: bool) -> void:
	var pulse := 0.5+0.5*sin(theatre.time*3.4)
	var tint := PAPER if ready else GOLD
	var at := center+Vector2(0.77,-0.72)*radius
	var size := 13.0+6*pulse if ready else 7.0+7*pulse
	for i in 4:
		var angle := PI*0.5*i
		var span := 0.49 if ready else 0.17+0.08*pulse
		draw_arc(center,radius,angle-span,angle+span,18,INK,6,true)
		draw_arc(center,radius,angle-span,angle+span,18,tint,3,true)
	for edge in [true,false]:
		var star := PackedVector2Array()
		for j in 8:
			var extent := size if j%2==0 else size*0.29
			star.append(at+Vector2.RIGHT.rotated(j*PI/4.0)*(extent+(3 if edge else 0)))
		draw_colored_polygon(star,INK if edge else PAPER)


func _prop_marks() -> void:
	var run = theatre.show_run
	if run.state in ["door","invited"]:
		var door = theatre.get_node("Door")
		_shine(door.position+door.KNOCKER,39,run.contact_hand("enter")>=0)
	if (run.outside() or run.state=="scene") and run.bag_track.step<5:
		_shine(bag_clasp(),43,run.contact_hand("bag")>=0)
	for item in theatre.props.items:
		if item.visible and item.closeup_scene and item.lifted():
			_shine(theatre.to_local(item.global_position),46,true)


func _costume_bag() -> void:
	var top := body.to_local(body.arms[1].global_position)+body.position
	var hip := bag_center()
	draw_line(top,hip,INK,15,true)
	draw_line(top,hip,Color("aa3423"),8,true)
	draw_line(top,hip,GOLD,2,true)
	draw_set_transform(hip,body.chest.rotation+0.1,Vector2.ONE*0.19)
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
		draw_line(Vector2(pin.x,0),pin,INK,7)
		draw_line(Vector2(pin.x,0),pin,GOLD,3)
	draw_rect(Rect2(card.position+Vector2(6,7),card.size),INK)
	draw_rect(card.grow(4),INK)
	draw_rect(card,PAPER)
	draw_rect(card.grow(-6),Color("c79352"),false,2)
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
		draw_rect(Rect2(-4,-8,8,16),[PAPER,RED,GOLD][i%3])
	draw_set_transform(Vector2.ZERO)
