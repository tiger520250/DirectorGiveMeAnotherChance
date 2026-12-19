@tool
extends RefCounted
## 门牌和选项使用相同的动作、面具数据，不另做缩略图素材。
const Catalog=preload("res://workshop/assets/catalog.gd")
const Scorer=preload("res://workshop/assets/scorer.gd")
const Mime=preload("res://actors/skins/print/mime.tres")
const Icon=preload("res://theatre/action_icon.gd")
var scale_factor:=1.0
var points:=PackedVector2Array()
var face
var label:="?"

func _init(asset:Dictionary) -> void:
	if asset.is_empty(): return
	if asset.kind=="line":
		label="口令"
		return
	var data:=Catalog.expand(asset)
	if Scorer.validate(asset.kind,data)!="": return
	if asset.kind=="action" and data.has("points"):
		points=Catalog.unpack(data.points)
		var bounds:=Rect2(points[0],Vector2.ZERO)
		for p in points: bounds=bounds.expand(p)
		scale_factor=144.0/(bounds.size.length()+65.0)
		for i in points.size(): points[i]-=bounds.get_center()
	elif asset.kind=="face": face=Catalog.face_rule(data.face).target()

func paint(canvas:Control,center:Vector2,unit:float,ink:Color) -> void:
	canvas.draw_set_transform(center,0,Vector2.ONE*unit)
	if not points.is_empty():
		# 恢复纸偶的绘制比例，让头、手和骨骼的粗细一起缩放。
		canvas.draw_set_transform(center,0,Vector2.ONE*unit*scale_factor)
		Icon.draw(canvas,points,3,ink)
	elif face:
		canvas.draw_set_transform(center-Vector2(72,73)*unit,0,Vector2.ONE*unit)
		canvas.draw_texture_rect(Mime.head,Rect2(0,0,144,146),false)
		Mime.face.draw_face(canvas,face)
	else: canvas.draw_string(canvas.get_theme_default_font(),Vector2(-81,14),label,HORIZONTAL_ALIGNMENT_CENTER,162,42,ink)
	canvas.draw_set_transform(Vector2.ZERO)

func stamp(parent:Button,active:bool) -> void:
	parent.set_meta(&"gate_stamp",self)
	parent.draw.connect(_draw_stamp.bind(parent,active))

func _draw_stamp(parent:Button,active:bool) -> void:
	var center:=Vector2(23,parent.size.y*0.5-2)
	paint(parent,center,minf(0.218,(parent.size.y-10)/150),Color("fff0bf") if active else Color("231c21"))
