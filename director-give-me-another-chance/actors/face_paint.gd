@tool
extends Resource
const InkStamp = preload("res://actors/ink.gd")
## 在 144 × 146 的头部画布上绘制，舞台、遮挡透视和化妆镜使用同一组坐标。
const Pose = preload("res://actors/face_pose.gd")
const P = Pose.Part
const SIZE := Vector2(144,146)
@export var ink := Color("191921")
@export var cream := Color("fff0c9")
@export var rouge := Color("e93624")
@export var masked := false
@export var eye_center := Vector2(72,77)
@export var half_spacing := 20.0
@export var mouth := Vector2(72,108)
@export var brow_art: Texture2D
@export var pupil_art: Texture2D
@export var nose_art: Texture2D
@export var cheek_art: Texture2D


# 先放大路径和笔宽，再光栅化。直接放大画布会把一像素的抗锯齿边也放大。
class Brush:
	var canvas: CanvasItem
	var zoom: float
	var scale_path: Transform2D
	var active: int

	func _init(target: CanvasItem, factor: float, part: int) -> void:
		canvas = target
		zoom = factor
		scale_path = Transform2D.IDENTITY.scaled(Vector2.ONE*zoom)
		active = part

	func fill(points: PackedVector2Array, color: Color, uv := PackedVector2Array(), texture: Texture2D = null) -> void:
		InkStamp.fill(canvas, scale_path*points,color,uv,texture)

	func pupil_piece(piece: PackedVector2Array, color: Color, art: Texture2D = null, box := Rect2()) -> void:
		# 眼睑擦过瞳孔边缘时，布尔交集可能只剩共线点或重复的首尾点。
		# 在实际绘制尺度上清理；UV 从最终保留的顶点生成，避免贴图偏移。
		var path := PackedVector2Array()
		for v in piece:
			var p := v*zoom
			if path.is_empty() or p.distance_squared_to(path[-1]) > 0.0001: path.append(p)
		if path.size()>1 and path[0].distance_squared_to(path[-1])<=0.0001:
			path.resize(path.size()-1)
		if path.size()<3 or Geometry2D.triangulate_polygon(path).is_empty(): return
		var uv := PackedVector2Array()
		if art:
			for p in path: uv.append((p/zoom-box.position)/box.size)
		InkStamp.fill(canvas, path,color,uv,art)

	func stroke(points: PackedVector2Array, color: Color, width: float, aa := true) -> void:
		InkStamp.stroke(canvas, scale_path*points,color,width*zoom,aa)

	func dot(at: Vector2, radius: float, color: Color) -> void:
		InkStamp.disc(canvas, at*zoom,radius*zoom,color)

	func shade(part: int, color: Color) -> Color:
		return color.lerp(Color("db7924"),0.68) if active == part else color


func eye(i: int) -> Vector2:
	return eye_center + Vector2((2*i-1)*half_spacing,0)


func anchor(pose: Pose, part: int) -> Vector2:
	var i := part%2
	var side := 2*i-1
	match part:
		Pose.Part.BROW_L, Pose.Part.BROW_R:
			return eye(i) + Vector2(0,-15 + pose.brows[i].y*5)
		Pose.Part.UPPER_L, Pose.Part.UPPER_R:
			return eye(i) + Vector2(0,16*pose.upper[i]-8)
		Pose.Part.LOWER_L, Pose.Part.LOWER_R:
			return eye(i) + Vector2(0,16*pose.lower[i]-8)
		Pose.Part.EYE_L, Pose.Part.EYE_R:
			return eye(i) + pose.gaze[i]*Vector2(6.5,4.2)
		Pose.Part.LIP_L, Pose.Part.LIP_R:
			return mouth + Vector2(side*(16+pose.corners[i].x*6),pose.corners[i].y*8+pose.jaw*2)
		Pose.Part.LIP_MID:
			return mouth + pose.lip_mid*Vector2(3,6) + Vector2(0,pose.jaw*2)
	return mouth + Vector2(0,21+pose.jaw*8)


func brow_angle(pose: Pose, i: int) -> float:
	return pose.brows[i].x*0.49 + (1-2*i)*0.07


func brow_outline(pose: Pose, i: int) -> PackedVector2Array:
	var center := anchor(pose,P.BROW_L+i)
	var angle := brow_angle(pose,i)
	var shape := PackedVector2Array()
	for v: Vector2 in [Vector2(-15,2),Vector2(-7,-3),Vector2(4,-3),Vector2(13,0),Vector2(12,3),Vector2(1,1)]:
		shape.append(center+(v*Vector2(1-2*i,1)).rotated(angle))
	return shape


func eyelid(pose: Pose, part: int, t: float) -> Vector2:
	var center := eye(part%2)
	return Vector2(center.x+13*t,lerpf(center.y,anchor(pose,part).y,1-t*t))


func lid_triangle(pose: Pose, part: int) -> PackedVector2Array:
	# 底边跟着对应眼睑的弧顶，不跟随眼珠或另一层眼皮。
	var upper := part in [P.UPPER_L,P.UPPER_R]
	var base := eyelid(pose,part,0)
	var half_width := Vector2(4 if upper else 5,0)
	var tip := base + Vector2(0,-4.5 if upper else 9.5)
	return PackedVector2Array([base-half_width,tip,base+half_width])


func lip(pose: Pose, t: float, bottom := false) -> Vector2:
	var mid := anchor(pose,P.LIP_MID)
	var end := anchor(pose,P.LIP_L if t<0 else P.LIP_R)
	var point := Vector2(lerpf(mid.x,end.x,absf(t)),lerpf(mid.y,end.y,t*t))
	if bottom: point.y += (2.6+pose.jaw*14)*(1-t*t)
	return point


func _stamp(c: Brush, art: Texture2D, center: Vector2, size: Vector2, angle := 0.0, mirror := false) -> void:
	var points := PackedVector2Array()
	var uv := PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
	for v in uv:
		var offset := (v-Vector2(0.5,0.5))*size
		if mirror: offset.x *= -1
		points.append(center+offset.rotated(angle))
	c.fill(points,Color.WHITE,uv,art)


func draw_face(canvas: CanvasItem, pose: Pose, zoom := 1.0, active := -1) -> void:
	var c := Brush.new(canvas,zoom,active)
	var chin := anchor(pose,Pose.Part.JAW)
	var border := PackedVector2Array([Vector2(30,95),Vector2(51,123+pose.jaw*6),chin+Vector2(6,3),Vector2(101,119+pose.jaw*5),Vector2(111,107),Vector2(115,96)])
	c.fill(border,cream)
	c.stroke(border,c.shade(P.JAW,ink),5,false)
	if masked:
		c.fill([Vector2(29,63),Vector2(71,71),Vector2(115,59),Vector2(109,85),Vector2(90,95),Vector2(72,80),Vector2(51,95),Vector2(33,82)],ink)
	for i in 2:
		var cheek := eye(i)+Vector2((2*i-1)*11,17)
		if cheek_art: _stamp(c,cheek_art,cheek,Vector2(17,17),0,i==1)
		else:
			c.dot(cheek,8,rouge)
			for j in 3:
				c.stroke([cheek+Vector2(-5+3*j,0),cheek+Vector2(-2+3*j,-4)],Color(cream,0.42),0.9)
		_draw_eye(c,pose,i)
		if brow_art:
			_stamp(c,brow_art,anchor(pose,P.BROW_L+i),Vector2(29,7),brow_angle(pose,i),i==1)
		else:
			var shape := brow_outline(pose,i)
			var rim := shape.duplicate()
			rim.append(shape[0])
			c.stroke(rim,cream,3.2)
			c.fill(shape,c.shade(P.BROW_L+i,rouge if masked else ink))
	var nose := eye_center+Vector2(0,10)
	if nose_art: _stamp(c,nose_art,nose,Vector2(16,18))
	else: c.fill([nose+Vector2(-4,-9),nose+Vector2(10,8),nose+Vector2(-6,5)],rouge)
	_draw_mouth(c,pose)


func _draw_eye(c: Brush, pose: Pose, i: int) -> void:
	var opening := pose.opening(i)
	var edge := PackedVector2Array()
	var white := PackedVector2Array()
	var tint := Color("fff9e7")
	if not masked:
		for part: int in [P.UPPER_L+i,P.LOWER_L+i]:
			c.fill(lid_triangle(pose,part),c.shade(part,ink))
	# 两条曲线共享眼角，分别控制弧顶。眼皮遮住眼珠时不改变视线。
	for j in 33:
		var t := (j-16)/16.0
		edge.append(eyelid(pose,P.UPPER_L+i,t))
		white.append(eyelid(pose,P.LOWER_L+i,-t))
	if opening > 0.06:
		var outline := edge + white.slice(1,white.size()-1)
		c.fill(outline,tint)
		c.stroke(white,c.shade(P.LOWER_L+i,ink),1.8)
		var pupil := anchor(pose,Pose.Part.EYE_L+i)
		if pupil_art:
			var box := Rect2(pupil-Vector2(4.5,4.5),Vector2(9,9))
			var quad := PackedVector2Array([box.position,box.position+Vector2(9,0),box.end,box.position+Vector2(0,9)])
			for piece in Geometry2D.intersect_polygons(outline,quad):
				c.pupil_piece(piece,Color.WHITE,pupil_art,box)
		else:
			var disk := PackedVector2Array()
			for j in 32: disk.append(pupil+Vector2.RIGHT.rotated(j*TAU/32)*4.6)
			for piece in Geometry2D.intersect_polygons(outline,disk): c.pupil_piece(piece,c.shade(P.EYE_L+i,ink))
			var glint := pupil+Vector2(1,-1)
			if opening>0.4 and Geometry2D.is_point_in_polygon(glint,outline): c.dot(glint,1.1,tint)
	c.stroke(edge,c.shade(P.UPPER_L+i,ink if not masked or opening>0.15 else cream),2.5)


func _draw_mouth(c: Brush, pose: Pose) -> void:
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for j in 33:
		var t := (j-16)/16.0
		upper.append(lip(pose,t))
		lower.append(lip(pose,-t,true))
	c.fill(upper+lower.slice(1,lower.size()-1),ink)
	c.stroke(lower,c.shade(P.JAW,rouge),3)
	c.stroke(upper,ink,2.8)
	if c.active in [P.LIP_L,P.LIP_R,P.LIP_MID]:
		var idx := 0 if c.active==P.LIP_L else 22 if c.active==P.LIP_R else 11
		c.stroke(upper.slice(idx,idx+11),c.shade(c.active,ink),2.8)
	if pose.jaw>0.28:
		var teeth := upper.slice(8,25)
		for j in range(24,7,-1): teeth.append(upper[j]+Vector2(0,pose.jaw*3.1))
		c.fill(teeth,cream)
