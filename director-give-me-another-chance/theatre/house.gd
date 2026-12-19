@tool
extends Node2D
const InkStamp = preload("res://actors/ink.gd")
## 换景只拉内幕。外框与前排是后绘制的常驻子节点。
const INK := Color("191822")
const GOLD := Color("ffbd39")
const ROWS := 24
const FOLDS := 8
var motion := preload("res://theatre/house_motion.gd").new()
var cover := 0.0 if Engine.is_editor_hint() else 1.0
var preview:=false
var _sweep := 0.0
var _last_row_frame := -1
@onready var stage = get_parent()

# 主菜单、演出和布置预览使用同一个固定台口。只有容器变尺寸时才重算。
const DESIGN:=Vector2(1600,900)
static func projection(available:Vector2) -> Transform2D:
	var ratio:=available/DESIGN
	var factor:=maxf(0.001,minf(ratio.x,ratio.y))
	return Transform2D(0,Vector2.ONE*factor,0,(available-DESIGN*factor)*0.5)

func refresh() -> void:
	motion.response.advance(stage,motion)
	motion.response.sound_tick(stage)
	var t: float = stage.wipe
	var closing := t < 0.5
	var amount := 0.0
	if t>0 and t<1:
		# 在换景前后都留出一小段完全合拢的时间。
		amount = smoothstep(0.0,0.455,minf(t,1.0-t))
	elif stage.menu:
		amount = 1.0-smoothstep(0.0,0.69,stage.marquee.age)
		closing = false
	pull(amount,closing)

func pull(amount: float, closing: bool) -> void:
	# Only limit decorative redraws, never input, simulation or reaction timing.
	var frame := Engine.get_process_frames() if preview else floori(stage.time * 30.0)
	if not OS.has_feature("android") or frame != _last_row_frame:
		$FrontRow.queue_redraw()
		_last_row_frame = frame
	pull_cloth(amount,closing)

func pull_cloth(amount:float,closing:bool) -> void:
	if amount==0 and cover==0: return
	cover = amount
	_sweep = (1.0 if closing else -1.0)*4.0*cover*(1.0-cover)
	queue_redraw()

func _draw() -> void:
	if cover<=0: return
	for side in [1,-1]:
		draw_set_transform(Vector2(0 if side==1 else 1600,0),0,Vector2(side,1))
		_panel()
	draw_set_transform(Vector2.ZERO)

# 吊轨先行，下摆滞后。开幕时布料向两侧堆叠，收拢时逐渐抻平。
func _edge(v: float) -> float:
	return lerpf(72,802,cover)-_sweep*(115*v*v+31*sin(PI*v))

func _fold(u: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for j in ROWS+1:
		var v := float(j)/ROWS
		var sway := (12*sin(PI*v+u*4)+9*v*sin(14*u+cover*4))*sin(PI*u)
		var ripple := _sweep*11*sin(v*6+u*10)*sin(PI*u)
		points.append(Vector2(_edge(v)*u+(sway+ripple)*cover,723*v))
	return points

func _band(a: PackedVector2Array, b: PackedVector2Array, color: Color) -> void:
	var strip := a.duplicate()
	for j in range(b.size()-1,-1,-1): strip.append(b[j])
	InkStamp.fill(self, strip,color)

func _panel() -> void:
	var edge := _fold(1.0)
	var shadow := edge.duplicate()
	for j in shadow.size(): shadow[j].x += 19
	_band(edge,shadow,Color("130f1a66"))
	_band(_fold(0.0),edge,Color("681827"))
	for i in FOLDS:
		var u := float(i)/FOLDS
		var step := 1.0/FOLDS
		var ridge := _fold(u+step*0.26)
		var bright := _fold(u+step*0.68)
		_band(_fold(u+step*0.07),_fold(u+step*0.94),Color("a42024"))
		_band(ridge,bright,Color("d43424") if i%2==0 else Color("df3925"))
		_band(ridge,_fold(u+step*0.36),Color("f04a29"))
		draw_polyline(_fold(u+step*0.84),Color("821c28"),2.0,true)
	# 金线与菱形织纹随门襟弯曲，底部收在台沿背后。
	var hem := PackedVector2Array()
	for i in 97:
		var u := i/96.0
		var y := 687+8*sin(PI*u*FOLDS)*sin(PI*u*FOLDS)+18*_sweep*sin(PI*u)
		hem.append(Vector2(u*_edge(y/723.0),y))
	draw_polyline(hem,INK,16,true)
	draw_polyline(hem,GOLD,6,true)
	for j in edge.size(): edge[j].x -= 12
	draw_polyline(edge,INK,25,true)
	draw_polyline(edge,Color("982024"),17,true)
	draw_polyline(edge,GOLD,4,true)
	for j in range(4,23,3):
		var p := edge[j]
		InkStamp.fill(self, [p+Vector2(0,-13),p+Vector2(7,0),p+Vector2(0,13),p-Vector2(7,0)],GOLD)
