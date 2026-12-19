@tool
extends RefCounted
## 从动作素材的十五个关节印制开场纸偶，不在编辑器中运行第二套物理。
const Catalog=preload("res://workshop/assets/catalog.gd")
const Scorer=preload("res://workshop/assets/scorer.gd")
const Schema=preload("res://workshop/core/schema.gd")
const Wardrobe=preload("res://workshop/core/wardrobe.gd")
const Skins=[preload("res://actors/skins/print/mime.tres"),preload("res://actors/skins/print/velvet.tres")]
var skin:ActorSkin
var face=preload("res://actors/face_pose.gd").new()
var points:=PackedVector2Array([Vector2(-118,503),Vector2(118,503),Vector2(-41,666),Vector2(41,666),Vector2(-29,567),Vector2(29,567),Vector2(-83,420),Vector2(83,420),Vector2(0,270),Vector2(0,404),Vector2(0,467),Vector2(-51,348),Vector2(51,348),Vector2(-29,467),Vector2(29,467)])
var ends:Array=[0,0,0,0]
var bounds:Rect2

func _init(actor:Dictionary,assets:Array,preferred:int) -> void:
	skin=Skins[Wardrobe.resolve([actor],actor.role,preferred)]
	for kind in ["action","face"]:
		if actor.get(kind,"")=="": continue
		var data:=Catalog.expand(Schema.find(assets,actor[kind]))
		if Scorer.validate(kind,data)!="": continue
		if kind=="face": face=Catalog.face_rule(data.face).target()
		else:
			data=preload("res://workshop/runtime/pose_bridge.gd").playback_pose(data)
			points=Catalog.unpack(data.points)
			var offset:=points[10].x
			for i in points.size(): points[i].x-=offset
			ends=data.get("ends",[0,0,0,0])
	bounds=Rect2(points[8]-Vector2(72,73),Vector2(144,146))
	for p in points: bounds=bounds.merge(Rect2(p-Vector2(23,22),Vector2(46,44)))

func _bone(c:Control,root:Transform2D,texture:Texture2D,a:Vector2,b:Vector2,width:float,side:int) -> void:
	c.draw_set_transform_matrix(root*Transform2D(Vector2.DOWN.angle_to(b-a),Vector2(-side,1),0,a))
	c.draw_texture_rect(texture,Rect2(-width/2,-width*0.44,width,a.distance_to(b)+width*0.85),false)

func paint(c:Control,root:Transform2D) -> void:
	var angle:=Vector2.UP.angle_to(points[9]-points[10])
	for i in 2:
		var side:=2*i-1
		var ankle:=points[2+i]-Vector2(12*side,12).rotated(ends[2+i])
		_bone(c,root,skin.thigh,points[13+i],points[4+i],58,side)
		_bone(c,root,skin.shin,points[4+i],ankle,50,side)
		c.draw_set_transform_matrix(root*Transform2D(ends[2+i],Vector2(-side,1),0,points[2+i]))
		c.draw_texture_rect(skin.shoe,Rect2(-44,-29,88,52),false)
	c.draw_set_transform_matrix(root*Transform2D(angle,points[10]))
	c.draw_texture_rect(skin.torso,Rect2(-62,-156,124,178),false)
	for i in 2:
		var side:=2*i-1
		var axis:=Vector2.DOWN*ActorRig.FOREARM+Vector2.DOWN.rotated(ends[i])*ActorRig.PALM
		var roll:float=axis.angle_to(points[i]-points[6+i])+ends[i]
		var wrist:=points[i]-Vector2.DOWN.rotated(roll)*ActorRig.PALM
		_bone(c,root,skin.upper_arm,points[11+i],points[6+i],48,side)
		_bone(c,root,skin.forearm,points[6+i],wrist,44,side)
		c.draw_set_transform_matrix(root*Transform2D(roll,Vector2(-side,1),0,points[i]))
		c.draw_texture_rect(skin.hand,Rect2(-32,-37,64,74),false)
	var neck:=points[10]+Vector2.UP.rotated(angle)*140.0
	c.draw_set_transform_matrix(root*Transform2D(Vector2.UP.angle_to(points[8]-neck),points[8])*Transform2D(0,Vector2(-72,-73)))
	c.draw_texture_rect(skin.head,Rect2(0,0,144,146),false)
	if skin.face: skin.face.draw_face(c,face)
