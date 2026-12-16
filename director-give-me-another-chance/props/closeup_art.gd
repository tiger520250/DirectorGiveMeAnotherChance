extends RefCounted
const DetailInk = preload("res://actors/ink.gd")
## 特写用的版画手套和眼睛。调用者传入局部坐标，绘制后还原变换。
const Letter = preload("res://props/letter.gd")
const INK := Letter.INK
const RED := Letter.RED
const GOLD := Letter.GOLD
const WHITE := Color("fffae2")


static func _patch(c: Node2D, points: PackedVector2Array, color: Color, width := 4.0) -> void:
	DetailInk.fill(c, points,color)
	points.append(points[0])
	DetailInk.stroke(c, points,INK,width,true)


static func _finger(c: Node2D, a: Vector2, b: Vector2, radius: float, color: Color) -> void:
	c.draw_line(a,b,color,2*radius,true)
	DetailInk.circle(c, a,radius,color,true,-1,true)
	DetailInk.circle(c, b,radius,color,true,-1,true)


static func glove(c: Node2D, at: Vector2, fist: float, tilt: float, stretch: Vector2) -> void:
	c.draw_set_transform(at, -0.32+0.13*fist+tilt,stretch)
	DetailInk.circle(c, Vector2(5,7),41,Color(INK,0.38),true,-1,true)
	var palm := PackedVector2Array([Vector2(-32,-12),Vector2(32,-12),Vector2(32,12),Vector2(20,37),Vector2(-18,37),Vector2(-32,13)])
	_patch(c,palm,WHITE,5)
	var tips := [Vector2(-35,-49),Vector2(-11,-61),Vector2(13,-55),Vector2(36,-40)]
	for outline in [true,false]:
		for i in 4:
			var x := -23.0+15.5*i
			var tip: Vector2 = tips[i].lerp(Vector2(x,-24+absf(i-1.4)*4),smoothstep(0.0,1.0,fist))
			_finger(c,Vector2(x,0),tip,12.0 if outline else 7.5,INK if outline else WHITE)
	if fist>0.62:
		for i in 4:
			var x := -23+15*i
			DetailInk.stroke(c, [Vector2(x-7,-12),Vector2(x-6,0),Vector2(x,5),Vector2(x+7,0)],INK,3,true)
	else:
		DetailInk.fill(c, palm,WHITE)
		for i in [-1,0,1]:
			c.draw_line(Vector2(i*11,-5),Vector2(i*7,16),INK,2.5,true)
	var thumb := Vector2(-54,-13).lerp(Vector2(1,-5),smoothstep(0.0,1.0,fist))
	_finger(c,Vector2(-27,10),thumb,14,INK)
	_finger(c,Vector2(-27,10),thumb,9,WHITE)
	_patch(c,[Vector2(-25,30),Vector2(24,30),Vector2(31,53),Vector2(-32,53)],RED,5)
	c.draw_line(Vector2(-26,45),Vector2(25,45),GOLD,3,true)
	DetailInk.circle(c, Vector2(10,41),8,INK,true,-1,true)
	DetailInk.circle(c, Vector2(10,41),5,GOLD,true,-1,true)
	c.draw_set_transform(Vector2.ZERO)


static func eye(c: Node2D, at: Vector2, on_paper: bool, held: bool, clock := 0.0) -> void:
	c.draw_set_transform(at)
	if on_paper:
		# 留空视野，眼睑与提环都在字外，手指也可以捏着下方提环拖。
		for side in [-1,1]:
			var lid := PackedVector2Array()
			for j in 33:
				var t := (j-16)/16.0
				lid.append(Vector2(110*t,side*53*(1-t*t)))
			DetailInk.stroke(c, lid,Color(INK,0.7),5,true)
			DetailInk.stroke(c, lid,GOLD,2.5,true)
		Letter.seal(c,Vector2(0,60),18 if held else 22)
	else:
		for i in 16:
			var ray := Vector2.RIGHT.rotated(i*TAU/16+clock*0.43)*Vector2(1,0.88)
			c.draw_line(ray*44, ray*(57 if i%2 == 0 else 51),GOLD,4,true)
		DetailInk.circle(c, Vector2(3,5),44,INK,true,-1,true)
		DetailInk.circle(c, Vector2.ZERO,43,RED,true,-1,true)
		DetailInk.circle(c, Vector2.ZERO,39,GOLD,false,2,true)
		var blink := 1.0-0.95*(1.0-smoothstep(0.0,0.14,absf(fmod(clock,3.1)-2.65)))
		c.draw_set_transform(at,0,Vector2(1,blink))
		_patch(c,[Vector2(-53,0),Vector2(-25,-21),Vector2(0,-26),Vector2(25,-21),Vector2(53,0),Vector2(25,21),Vector2(0,26),Vector2(-25,21)],WHITE)
		DetailInk.circle(c, Vector2.ZERO,22,INK,true,-1,true)
		DetailInk.circle(c, Vector2.ZERO,17,GOLD,true,-1,true)
		DetailInk.circle(c, Vector2(-4,0),12,INK,true,-1,true)
		DetailInk.circle(c, Vector2(0,-5),4,WHITE,true,-1,true)
	c.draw_set_transform(Vector2.ZERO)
