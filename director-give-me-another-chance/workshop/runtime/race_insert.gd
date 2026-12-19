extends Node2D
## 仅画公开手势，不绑定交互层，不转发信件内容、候选词或输入事件。
const Letter = preload("res://props/letter.gd")
const Face = preload("res://theatre/face_view.gd")
const Mouth = preload("res://theatre/mouth_view.gd")
const Entry = preload("res://props/entry_view.gd")
const TITLES := ["", "表情", "说话", "开门", "开包", "读信"]
var mode := 0
var rig: ActorRig
var panel := Entry.new()
var lip := 0.0
var direction := 0
var age := 0.0

static func sample(detail) -> Array:
	if not detail.visible or not detail.view: return [0]
	var v=detail.view
	if v is Face: return [1]
	if v is Mouth: return [2,float(v.gap),int(sign(v.lip if v.lip else v.returning_lip))]
	if v is Entry:
		if v.kind!="door": return [4]
		return [3,v.track.step,float(v.track.progress),v.glove,v.held,v.attached]
	if detail.item is Letter: return [5]
	return [0]

static func valid(data:Array) -> bool:
	if data.is_empty() or not data[0] is int: return false
	match data[0]:
		0,1,4,5: return data.size()==1
		2: return data.size()==3 and data[1] is float and is_finite(data[1]) and data[1]>=0 and data[1]<=1 and data[2] is int and data[2] in [-1,0,1]
		3: return data.size()==6 and data[1] is int and data[1] in [0,1,2] and data[2] is float and is_finite(data[2]) and data[2]>=0 and data[2]<=1 and data[3] is Vector2 and data[3].is_finite() and data[3].length()<=1200 and data[4] is bool and data[5] is bool
	return false

func _ready() -> void:
	hide()
	panel.kind="door"
	panel.track={"step":0,"progress":0.0}
	panel.scale=Vector2.ONE*0.36
	panel.position.y=12
	add_child(panel)
	panel.hide()

func display(data:Array, actor:ActorRig) -> void:
	rig=actor
	age=0
	mode=data[0]
	visible=mode!=0
	panel.visible=mode==3
	if mode==3:
		panel.track.step=data[1]
		panel.track.progress=data[2]
		panel.glove=data[3]
		panel.held=data[4]
		panel.attached=data[5]
		panel.queue_redraw()
	elif mode==2:
		lip=data[1]
		direction=data[2]
	queue_redraw()

func _process(dt:float) -> void:
	if not visible: return
	age+=dt
	if age>0.5 or not is_instance_valid(rig):
		hide()
		return
	var extent:=get_viewport_rect().size
	var zoom:=minf(1.0,minf(extent.x/1120.0,extent.y/660.0))
	scale=Vector2.ONE*zoom
	position=Vector2(extent.x*0.5,extent.y*0.29)
	if mode==3: panel.travel_time+=dt
	if mode==1: queue_redraw()

func _draw() -> void:
	if mode==0 or not is_instance_valid(rig): return
	var small:=mode>=4
	var rect:=Rect2(-124,-40,248,60) if small else Rect2(-192,-147,384,274)
	draw_rect(rect.grow(6),Entry.Ink)
	draw_rect(rect,Entry.Blue)
	draw_rect(rect.grow(-2),Entry.Gold,false,2,true)
	draw_string(ThemeDB.fallback_font,Vector2(-120,rect.position.y+34),"对手正在"+TITLES[mode],HORIZONTAL_ALIGNMENT_CENTER,240,22,Entry.Paper)
	if mode==1 and rig.skin and rig.skin.face:
		draw_set_transform(Vector2(-101,-90))
		draw_texture_rect(rig.skin.head,Rect2(Vector2.ZERO,Face.Paint.SIZE*1.4),false)
		rig.skin.face.draw_face(self,rig.expression,1.4)
	elif mode==2:
		draw_set_transform(Vector2(0,12),0,Vector2.ONE*0.59)
		Mouth.Lips.draw(self,lip if direction<0 else 0.0,lip if direction>0 else 0.0,direction)
