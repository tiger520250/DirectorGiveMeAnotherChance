extends Node2D
const DetailInk = preload("res://actors/ink.gd")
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
		# 下唇从闭嘴时就可抓；两端留给嘴角。松手前不会切换部位。
		if absf(t)<=0.5:
			var gap := p.distance_to(paint.lip(pose,t,true))
			if gap<distance:
				distance = gap
				best = P.JAW
	if best==P.JAW: return best
	if best==P.LIP_MID:
		if nearest < -0.5: return P.LIP_L
		if nearest > 0.5: return P.LIP_R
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


# 素材台与关卡共用逐笔对位虚影。
var reference_rule: Resource
var _face_title := ""

func _process(dt: float) -> void:
	motion.advance(dt)
	var race=stage.room.dance.race if not stage.menu and stage.room.dancing() else null
	var rule:Resource=race.next_gate.rule if race and not race.watching and race.near() and race.next_gate.kind=="face" else null
	_face_title=""
	_workshop_score={}
	if stage.get("workshop_run"):
		var challenges=stage.workshop_run.entry.challenges
		var goal:Dictionary=challenges.face_goal()
		_face_title=challenges.face_label(goal)
		_workshop_score=challenges.guide(goal)
		rule=_workshop_score.get("rule")
	elif rule:
		_face_title=rule.title
	if reference_rule: rule=reference_rule
	if rule!=_guide_rule:
		_guide_rule=rule
		_guide_pose=rule.target() if rule else null
		_strength.resize(Pose.Part.size())
		_strength.fill(0.0)
		_cache_outlines()
	if rule:
		var result:Dictionary=rule.evaluate(pose) if _workshop_score.is_empty() else _workshop_score
		for part in _strength.size():
			var diff:float=result.errors.get(part,0.0)
			var alpha:=0.0 if result.get("matched",result.score>=rule.threshold) else smoothstep(0.02,0.38,diff)
			_strength[part]=move_toward(_strength[part],alpha,dt*6.0)
	verdict_pop = maxf(0,verdict_pop-dt*3.2)
	var current := pose.expression_name()
	if current!=last_verdict:
		if last_verdict!="": verdict_pop = 1.0
		last_verdict = current

func _mirror() -> void:
	var panel := Rect2(-468,-310,936,620)
	draw_rect(Rect2(panel.position+Vector2(11,10),panel.size),INK,true,-1,true)
	draw_rect(panel, Color("12353d"), true, -1, true)
	draw_rect(panel,INK,false,8,true)
	draw_rect(panel.grow(-10),GOLD,false,3,true)
	draw_rect(panel.grow(-16),Color("977449"),false,1,true)
	for s in [-1,1]:
		for i in 12:
			var bulb := Vector2(436*s,-264+48*i)
			var wave := pow(maxf(0.0,cos(i*0.54-motion.clock*3.4)),5.0)
			DetailInk.circle(self, bulb,18+wave*7,Color(GOLD,0.22*wave),true,-1,true)
			DetailInk.circle(self, bulb,13,INK,true,-1,true)
			DetailInk.circle(self, bulb,10,GOLD,true,-1,true)
			DetailInk.circle(self, bulb+Vector2(-1,-2),5+4*wave,PAPER,true,-1,true)
		for i in 9:
			var x: int = s*(218+i*22)
			draw_line(Vector2(x,-282),Vector2(x-12*s,-259),Color("427471"),5,true)
	var hub := Vector2(0,6)
	motion.rays(self,hub,Vector2(282,282),48,Color("306065"))
	DetailInk.circle(self, hub,249,Color("da952d"),true,-1,true)
	DetailInk.circle(self, hub,243,GOLD,true,-1,true)
	DetailInk.circle(self, hub,231,Color("a44726"),false,2,true)
	for j in 108:
		DetailInk.circle(self, hub + Vector2.RIGHT.rotated(TAU*j/108)*237,2,Color("a44726"),true,-1,true)
	DetailInk.fill(self, [Vector2(-193,-366),Vector2(197,-366),Vector2(176,-291),Vector2(-210,-291)],INK)
	DetailInk.fill(self, [Vector2(-197,-371),Vector2(190,-371),Vector2(171,-299),Vector2(-214,-299)],RED)
	var target: String = {"shock":"惊讶","wink":"俏皮眨眼","offer":"微笑"}.get(stage.show_run.direction(),"")
	var dance=stage.room.dance
	if stage.room.dancing() and dance.phase=="play" and not dance.race and dance.me>=0:
		target=dance.face(dance.me)
	if _face_title!="": target=_face_title
	var title:="表 情 排 练" if target=="" else "目标 · "+target.left(8)
	label(title,Vector2(-10,-337),mini(38,int(348.0/title.length())),PAPER)


func _verdict() -> void:
	draw_rect(Rect2(-225,338,450,72),INK,true,-1,true)
	draw_rect(Rect2(-219,344,438,60),GOLD,false,2,true)
	DetailInk.fill(self, [Vector2(-218,345),Vector2(-29,345),Vector2(-45,403),Vector2(-218,403)],RED)
	label("表情检查",Vector2(-129,372),29,PAPER)
	var kick := sin(verdict_pop*PI)
	label(pose.expression_name(),Vector2(88,372-4*kick),35+int(4*kick),GOLD.lerp(PAPER,kick))


# 在玩家五官的局部坐标中描目标笔画，沿用当前皮肤的锚点。仅绘制，不参与拾取。
var _workshop_score:Dictionary={}
var _guide_rule: Resource
var _guide_pose: Pose
var _strength:=PackedFloat32Array()

# 完整轮廓是摆放参考，只有参与判定且有偏差的部位略微加深。
# 目标或最佳镜像变化时才重算曲线；移动玩家五官不必重新采样。
var _outlines:Dictionary={}
const GUIDE_BLUE:=Color("5ab3ff")

func _cache_outlines() -> void:
	_outlines.clear()
	var goal:=_guide_pose
	if not goal: return
	var zoom:=Transform2D.IDENTITY.scaled(Vector2.ONE*ZOOM)
	for i in 2:
		var brow:=paint.brow_outline(goal,i)
		brow.append(brow[0])
		_outlines[P.BROW_L+i]=zoom*brow
		var closed:=goal.opening(i)<=0.06
		for part:int in [P.UPPER_L+i,P.LOWER_L+i]:
			if closed and part==P.LOWER_L+i: continue
			var lid:=PackedVector2Array()
			for j in 33: lid.append(paint.eyelid(goal,part,(j-16)/16.0)*ZOOM)
			_outlines[part]=lid
		if not closed:
			var ring:=PackedVector2Array()
			var pupil:=paint.anchor(goal,P.EYE_L+i)
			for j in 33: ring.append((pupil+Vector2.from_angle(j*TAU/32)*4.5)*ZOOM)
			_outlines[P.EYE_L+i]=ring
	for part:int in [P.LIP_MID,P.JAW]:
		var lip:=PackedVector2Array()
		for j in 33: lip.append(paint.lip(goal,(j-16)/16.0,part==P.JAW)*ZOOM)
		_outlines[part]=lip

func _guide() -> void:
	for part:int in _outlines:
		var strength:=_strength[part]
		var width:=4.0
		if part in [P.LIP_MID,P.JAW]:
			strength=maxf(strength,maxf(_strength[P.LIP_MID],maxf(_strength[P.LIP_L],_strength[P.LIP_R])))
			width=5.0
		elif part in [P.UPPER_L,P.UPPER_R] and not _outlines.has(P.LOWER_L+part%2):
			strength=maxf(strength,_strength[P.LOWER_L+part%2])
		DetailInk.stroke(self,_outlines[part],Color(GUIDE_BLUE,lerpf(0.22,0.38,strength)),width,true)

func _draw() -> void:
	if not actor: return
	_mirror()
	draw_set_transform(ORIGIN)
	draw_texture_rect(actor.skin.head,Rect2(Vector2.ZERO,Paint.SIZE*ZOOM),false)
	paint.draw_face(self,pose,ZOOM,selected)
	if _guide_pose: _guide()
	draw_set_transform(Vector2.ZERO)
	motion.sparks(self)
	_verdict()
	if _guide_rule and not reference_rule:
		var rule=_guide_rule
		var result:Dictionary=rule.evaluate(pose) if _workshop_score.is_empty() else _workshop_score
		var icon:=Vector2(-460,-115)
		DetailInk.circle(self, icon,107,INK,true,-1,true)
		DetailInk.circle(self, icon,101,GOLD,true,-1,true)
		DetailInk.circle(self, icon,94,Color("193b43"),true,-1,true)
		draw_set_transform(icon-Vector2(86.4,87.6))
		draw_texture_rect(actor.skin.head,Rect2(Vector2.ZERO,Paint.SIZE*1.2),false)
		paint.draw_face(self,_guide_pose,1.2)
		draw_set_transform(Vector2.ZERO)
		draw_rect(Rect2(-584,1,248,86),INK)
		label("%d%% / %d%%"%[result.score,rule.threshold],Vector2(-460,22),28,GOLD)
		label(result.reason if result.reason!="" else "回舞台定格",Vector2(-460,61),25,PAPER)
