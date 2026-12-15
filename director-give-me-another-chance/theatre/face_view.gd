extends Node2D
## 特写内直接抓可见笔画，不再显示或命中独立手柄。
const Pose = preload("res://actors/face_pose.gd")
const Paint = preload("res://actors/face_paint.gd")
const INK := Color("161a21")
const GOLD := Color("ffbf39")
const RED := Color("e93624")
const PAPER := Color("fff0bf")
const ORIGIN := Vector2(-288,-288)
const ZOOM := 4.0
const P = Pose.Part
var actor: ActorRig
var pose: Pose
var paint: Paint
var stage
var motion := preload("res://props/closeup_motion.gd").new()
var last_verdict := ""
var verdict_pop := 0.0
var selected := -1
var last := Vector2.ZERO
var _closed_eye := -1
var _dragging := false
var _slop := 3.0
var _cursor := GrabCursor.new()
var _drift := Vector2.ZERO


# 只改变镜内可抓区域的系统光标，输入仍由特写容器统一接收。
class GrabCursor extends Control:
	func _has_point(point: Vector2) -> bool:
		var mirror = get_parent()
		return mirror.selected>=0 or mirror.pick(point+position)>=0


func bind(rig: ActorRig, theatre: Node) -> void:
	actor = rig
	stage = theatre
	paint = rig.skin.face
	pose = rig.expression
	_cursor.position = ORIGIN
	_cursor.size = Paint.SIZE*ZOOM
	_cursor.mouse_filter = Control.MOUSE_FILTER_PASS
	_cursor.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(_cursor)


func pick(local: Vector2, touch := false) -> int:
	var p := (local-ORIGIN)/ZOOM
	var best := -1
	var distance := 8.5 if touch else 6.5
	for i in 2:
		# 眉峰、眉梢都可以抓；命中区域随眉毛旋转。
		var q := (p-paint.anchor(pose,P.BROW_L+i)).rotated(-paint.brow_angle(pose,i))
		var d := Vector2(maxf(absf(q.x)-13,0),q.y).length()
		if d<distance:
			best = P.BROW_L+i
			distance = d
		var dx := p.x-paint.eye(i).x
		if absf(dx)>18: continue
		if not paint.masked and absf(dx)<=5:
			for part: int in [P.UPPER_L+i,P.LOWER_L+i]:
				if Geometry2D.is_point_in_polygon(p,paint.lid_triangle(pose,part)): return part
		var t := clampf(dx/13,-1,1)
		var top := paint.eyelid(pose,P.UPPER_L+i,t)
		var bottom := paint.eyelid(pose,P.LOWER_L+i,t)
		var pupil := paint.anchor(pose,P.EYE_L+i)
		if pose.opening(i)>0.1 and p.y>top.y+1 and p.y<bottom.y-1:
			if p.distance_to(pupil)<=4.9 or minf(p.y-top.y,bottom.y-p.y)>2.5:
				return P.EYE_L+i
		var upper := p.distance_to(top)
		var lower := p.distance_to(bottom)
		if minf(upper,lower)<distance:
			distance = minf(upper,lower)
			best = (P.UPPER_L if upper<=lower else P.LOWER_L)+i
	if best>=0: return best

	# 沿嘴唇曲线分成三段。嘴角收拢、嘴形歪斜时跟随真实的弧线分区。
	var nearest := 0.0
	for j in 33:
		var t := (j-16)/16.0
		var d := p.distance_to(paint.lip(pose,t))
		if d<distance:
			distance = d
			nearest = t
			best = P.LIP_MID
	if best==P.LIP_MID:
		if nearest < -0.5: return P.LIP_L
		if nearest > 0.5: return P.LIP_R
		if pose.jaw>0.35 and p.distance_to(paint.lip(pose,nearest,true))<distance: return P.JAW
		return P.LIP_MID
	var chin := p-paint.anchor(pose,P.JAW)
	if absf(chin.x)<17 and chin.y<9 and p.y>paint.anchor(pose,P.LIP_MID).y+4:
		return P.JAW
	return -1


func press(p: Vector2) -> void:
	var touch: bool = stage.detail.finger >= 0
	selected = pick(p,touch)
	if selected>=0:
		_cursor.mouse_default_cursor_shape = Control.CURSOR_DRAG
		motion.burst(p)
	_slop = 5 if touch else 3
	last = p
	if selected in [P.UPPER_L,P.UPPER_R,P.LOWER_L,P.LOWER_R] and pose.opening(selected%2)<0.12:
		_closed_eye = selected%2


func move(p: Vector2) -> void:
	if selected < 0 or p == last: return
	var delta := p-last
	if not _dragging:
		if delta.length()<_slop: return
		# 在重叠的眼缝上，上提抓上眼皮，下拉抓下眼皮。之后锁定到松手。
		if _closed_eye>=0:
			if absf(delta.y)<_slop: return
			selected = (P.UPPER_L if delta.y<0 else P.LOWER_L)+_closed_eye
		_dragging = true
	last = p
	# 主方向直接响应，眉毛和嘴唇的另一轴留少量容差；主动转向时仍可连续调整。
	if selected in [P.BROW_L,P.BROW_R,P.LIP_L,P.LIP_R,P.LIP_MID]:
		var axis := 1 if absf(delta.x)>absf(delta.y) else 0
		_drift[1-axis] = 0
		if absf(delta[axis])*3 < absf(delta[1-axis]):
			var total := _drift[axis]+delta[axis]
			_drift[axis] = clampf(total,-_slop,_slop)
			delta[axis] = total-_drift[axis]
		else:
			_drift[axis] = 0
	pose.drag(selected,delta)


func cancel() -> void:
	_cursor.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_drift = Vector2.ZERO
	selected = -1
	_dragging = false
	_closed_eye = -1


func label(words: String, at: Vector2, size: int, color: Color) -> void:
	var face: Font = stage.hud.heavy
	var offset := Vector2(-face.get_string_size(words,0,-1,size).x,face.get_ascent(size)-face.get_descent(size))*0.5
	draw_string(face, (at+offset).round(),words,0,-1,size,color)


func _process(dt: float) -> void:
	motion.advance(dt)
	verdict_pop = maxf(0,verdict_pop-dt*3.2)
	var current := pose.expression_name()
	if current!=last_verdict:
		if last_verdict!="": verdict_pop = 1.0
		last_verdict = current

func _mirror() -> void:
	var panel := Rect2(-468,-310,936,620)
	draw_rect(Rect2(panel.position+Vector2(11,10),panel.size),INK)
	draw_rect(panel, Color("12353d"))
	draw_rect(panel,INK,false,8)
	draw_rect(panel.grow(-10),GOLD,false,3)
	draw_rect(panel.grow(-16),Color("977449"),false,1)
	for s in [-1,1]:
		for i in 12:
			var bulb := Vector2(436*s,-264+48*i)
			var wave := pow(maxf(0.0,cos(i*0.54-motion.clock*3.4)),5.0)
			draw_circle(bulb,18+wave*7,Color(GOLD,0.22*wave),true,-1,true)
			draw_circle(bulb,13,INK,true,-1,true)
			draw_circle(bulb,10,GOLD,true,-1,true)
			draw_circle(bulb+Vector2(-1,-2),5+4*wave,PAPER,true,-1,true)
		for i in 9:
			var x: int = s*(218+i*22)
			draw_line(Vector2(x,-282),Vector2(x-12*s,-259),Color("427471"),5,true)
	var hub := Vector2(0,6)
	motion.rays(self,hub,Vector2(282,282),48,Color("306065"))
	draw_circle(hub,249,Color("da952d"),true,-1,true)
	draw_circle(hub,243,GOLD,true,-1,true)
	draw_circle(hub,231,Color("a44726"),false,2,true)
	for j in 108:
		draw_circle(hub + Vector2.RIGHT.rotated(TAU*j/108)*237,2,Color("a44726"))
	draw_colored_polygon([Vector2(-193,-366),Vector2(197,-366),Vector2(176,-291),Vector2(-210,-291)],INK)
	draw_colored_polygon([Vector2(-197,-371),Vector2(190,-371),Vector2(171,-299),Vector2(-214,-299)],RED)
	var target: String = {"shock":"惊讶","wink":"俏皮眨眼","offer":"微笑"}.get(stage.show_run.direction(),"")
	label("表 情 排 练" if target=="" else "目标 · "+target,Vector2(-10,-337),38,PAPER)


func _verdict() -> void:
	draw_rect(Rect2(-225,338,450,72),INK)
	draw_rect(Rect2(-219,344,438,60),GOLD,false,2)
	draw_colored_polygon([Vector2(-218,345),Vector2(-29,345),Vector2(-45,403),Vector2(-218,403)],RED)
	label("表情检查",Vector2(-129,372),29,PAPER)
	var kick := sin(verdict_pop*PI)
	label(pose.expression_name(),Vector2(88,372-4*kick),35+int(4*kick),GOLD.lerp(PAPER,kick))


func _draw() -> void:
	if not actor: return
	_mirror()
	draw_set_transform(ORIGIN)
	draw_texture_rect(actor.skin.head,Rect2(Vector2.ZERO,Paint.SIZE*ZOOM),false)
	paint.draw_face(self,pose,ZOOM,selected)
	draw_set_transform(Vector2.ZERO)
	motion.sparks(self)
	_verdict()
