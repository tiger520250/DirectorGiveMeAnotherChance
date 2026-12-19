extends "res://theatre/print_layer.gd"
## 同一套关节、牵引线、遮挡透视、驻留选择及调节器。坐标均相对演员。
const InkStamp = preload("res://actors/ink.gd")

func _draw() -> void:
	if is_instance_valid(body):
		draw_set_transform(body.position)
		_handles()

func _grip(p: Vector2, active: bool) -> void:
	# 抓住时收紧光圈。只有手指超出可达范围时才画出牵引线。
	var radius := 21.0 if active else 25.0
	var distance := p.distance_to(input.point)
	if active and not input.adjusting and input.body.held >= 0 and distance > 38:
		var direction := p.direction_to(input.point)
		var end := p + direction * minf(distance, 180)
		draw_dashed_line(p + direction*radius, end, INK, 4, 8)
		draw_dashed_line(p + direction*radius, end, GOLD, 2, 8)
	if OS.has_feature("android"):
		var marker := preload("res://theatre/art/grip_active.png") if active else preload("res://theatre/art/grip_idle.png")
		draw_texture_rect(marker,Rect2(p - Vector2(32,32),Vector2(64,64)),false)
		return
	for j in 4:
		var a := PI*0.5*j + 0.21
		InkStamp.arc(self, p, radius, a, a+1.15, 16, INK, 6, true)
		InkStamp.arc(self, p, radius, a, a+1.15, 16, GOLD if active else PAPER, 3, true)


func _brace_marks() -> void:
	# 接触台面的关节下方画一道短金线，与悬空的抓取点区分。
	if input.body.fallen and not input.body.on_floor(): return
	for part in input.body.contacts:
		if part in [Body.FOOT, Body.FOOT+1]: continue
		var p: Vector2 = input.body.contacts[part] + Vector2.DOWN * 5
		var bar := Vector2(17, 0)
		draw_line(p - bar, p + bar, INK, 8, true)
		draw_line(p - bar, p + bar, GOLD, 4, true)


# 只复绘选中肢体的贴图，沿用当前皮肤、镜像与骨骼变换。完全被遮住仍能看到动作。
func _ghost(part: int) -> void:
	if part < 0: return
	var chain := input.body.chain_for(part)
	var bones := [chain, chain.middle, chain.tip] if chain else [input.body.neck if part == Body.HEAD else input.body.chest]
	var to_overlay := global_transform.affine_inverse()
	for bone in bones:
		var sprite: Sprite2D = bone.get_node("Art")
		if not sprite.texture: continue
		var matrix := to_overlay * sprite.global_transform
		if sprite.flip_h: matrix.x = -matrix.x
		draw_set_transform_matrix(matrix)
		draw_texture_rect(sprite.texture, sprite.get_rect(), false, Color(1,0.93,0.76,0.61))
		if bone == input.body.neck and input.body.rig.skin.face:
			draw_set_transform_matrix(to_overlay*bone.global_transform*Transform2D(0,Vector2(-72,-130)))
			input.body.rig.skin.face.draw_face(self,input.body.rig.expression)
	draw_set_transform(body.position)


func _adjuster() -> void:
	var pos := input.body.controls[input.focused]
	var handle := input.point if input.adjusting else input.adjuster()
	var delta := handle - pos
	draw_line(pos + delta.normalized()*25, handle, INK, 5, true)
	draw_line(pos + delta.normalized()*25, handle, GOLD, 2, true)
	InkStamp.disc(self, handle, 23, INK)
	InkStamp.disc(self, handle, 19, GOLD)
	if input.focused >= Body.KNEE:
		draw_line(handle-Vector2(13,0),handle+Vector2(13,0),INK,3,true)
		for side in [-1,1]:
			InkStamp.stroke(self, [handle+Vector2(side*6,-7),handle+Vector2(side*13,0),handle+Vector2(side*6,7)],INK,3,true)
	else:
		InkStamp.arc(self, handle, 10, 0.1, 5.05, 30, INK, 3.5, true)
		InkStamp.fill(self, [handle+Vector2(9,-10),handle+Vector2(-1,-16),handle+Vector2(-1,-4)],INK)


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
			InkStamp.disc(self, mark,Pointer.OPTION_RADIUS,INK)
			if hot:
				InkStamp.arc(self, mark,37,-PI/2,TAU*input.dwell/input.dwell_seconds-PI/2,48,GOLD,5,true)
			_text(Body.NAMES[input.choices[i]],mark,25,GOLD if hot else PAPER)
		return
	var focus := active if active >= 0 else input.focused
	_ghost(focus)
	if active < 0 and focus >= 0:
		var center := input.body.controls[focus]
		var radius := 72 if focus == Body.HEAD else 25
		InkStamp.ring(self, center,radius,INK, 6)
		InkStamp.ring(self, center,radius,GOLD, 3)
	if input.has_adjuster() and (active < 0 or input.adjusting): _adjuster()
	if input.body.danger > 0.68 and not input.body.fallen:
		var x := input.body.controls[8] + Vector2(80,-45)
		_text("！",x,66, RED if sin(theatre.time*24)>0 else INK)
	for i in input.body.controls.size():
		var p := input.body.controls[i]
		if i == input.focused and active < 0: continue
		if i == active:
			p = input.body.grip_point(i, input.start)
			_grip(p, true)
		elif active == -1 and i == input.hover and input.body.grip_point(i,input.point).distance_to(input.point) < 64:
			_grip(input.body.grip_point(i,input.point), false)
		elif focus == -1 and input.body.on_floor():
			if i == Body.FOOT or i == Body.FOOT+1:
				InkStamp.disc(self, p,14,INK)
				InkStamp.disc(self, p,9,GOLD)
		elif focus == -1 and theatre.assistance > 0:
			var fade := minf(1, theatre.assistance*2.0)
			if i == Body.HEAD:
				InkStamp.ring(self, p,72,Color(GOLD,fade), 3)
				continue
			InkStamp.disc(self, p,12,Color(INK,fade))
			InkStamp.disc(self, p,8,Color(GOLD,fade))
			InkStamp.ring(self, p,18+sin(theatre.time*4)*2,Color(PAPER,fade), 2)


