@tool
extends Node2D
## 固定在画布背面的纸剧场。独立重绘，不让夜景触发节点排版或连线更新。
const House = preload("res://theatre/house_motion.gd")
const Print = preload("res://workshop/ui/stage_print.gd")
const Ink = preload("res://actors/ink.gd")
const GOLD := Color("ffbf39")
const PAPER := Color("ffefbe")
const PENDANTS := [Vector3(0.30,0.65,0.14),Vector3(0.375,1.08,0.21),Vector3(0.59,0.78,0.13),Vector3(0.69,1.12,0.18),Vector3(0.813,1.07,0.94)]
var clock := 0.0
var applause := -10.0
var look_up := false
var size := Vector2.ZERO
var _last_tick := -1

func _ready() -> void:
	show_behind_parent=true
	get_parent().resized.connect(_fit)
	visibility_changed.connect(_wake)
	_fit()
	_wake()

func _fit() -> void:
	size=get_parent().size
	queue_redraw()

func _wake() -> void:
	set_process(is_visible_in_tree() and not Engine.is_editor_hint())
	if is_visible_in_tree():
		clock=1.5 if Engine.is_editor_hint() else 0.0
		applause=-10.0
		look_up=false
		queue_redraw()

func cheer() -> void:
	applause=clock
	queue_redraw()

func _process(dt:float) -> void:
	clock+=dt
	var tick:=int(clock*24.0)
	if tick!=_last_tick:
		_last_tick=tick
		queue_redraw()

static func unit_size(area:Vector2) -> float:
	return minf(94.0,minf(area.y*0.154,area.x*0.087))

# 同一组台口尺寸同时约束绘制与 GraphEdit 的裁切区域。画布本身不伸进边幕。
static func opening(area:Vector2) -> Rect2:
	var unit:=unit_size(area)
	var side:=ceilf(unit*0.82)+1
	var top:=ceilf(unit*0.88)
	return Rect2(side,top,maxf(1,area.x-2*side),maxf(1,area.y-top-ceilf(unit*0.91)-10))

func _draw() -> void:
	if size.x<1 or size.y<1: return
	draw_texture_rect_region(Print.SKY,Rect2(Vector2.ZERO,size),Rect2(16,0,1568,590),Color("889c9b"))
	if size.x<260 or size.y<180: return
	var unit:=unit_size(size)
	var floor_y:=size.y-unit*0.59-10.0
	var beat:=clock-applause
	_sky(unit,floor_y,beat)
	_wings(unit,floor_y)
	_front_row(unit,floor_y,beat)

func _sky(unit:float, floor_y:float, beat:float) -> void:
	for i in 22:
		var u:=fposmod(i*0.317+clock*(0.042+0.009*(i%4)),1.0)
		var pos:=Vector2(size.x*(0.08+0.84*fposmod(i*0.618,1.0))+sin(clock+i)*9.0,floor_y*(1.0-u))
		Ink.disc(self,pos,1.0+i%3*0.45,Color(PAPER,0.48*sin(PI*u)))
	for i in 2:
		var at:=Vector2(size.x*(0.17 if i==0 else 0.82),floor_y-unit*(0.86 if i==0 else 1.25))
		at+=Vector2(sin(clock*0.54+i*2.6)*0.27,sin(clock*0.83+i)*0.07)*unit
		draw_texture_rect(Print.CLOUD,Rect2(at-Vector2(1.42,0.8)*unit,Vector2(2.84,1.6)*unit),false,Color(1,1,1,0.70))
	for i in PENDANTS.size():
		var spec:Vector3=PENDANTS[i]
		if size.x*spec.x<220 and i!=PENDANTS.size()-1: continue
		var pivot:=Vector2(size.x*spec.x,0)
		var age:=maxf(0.0,clock-0.052*i)
		var drop:=1.0-pow(1.0-minf(1.0,age*2.45),3.0)+0.15*sin(age*13.0)*exp(-age*3.2)
		var swing:=0.065*sin(clock*(1.4+i*0.095)+i*2.1)+0.22*sin(age*7.0)*exp(-age*2.0)
		var wave:=maxf(0,beat-i*0.055)
		swing+=0.22*sin(9.0*wave)*exp(-wave*2.6)
		var point:=pivot+Vector2(0,unit*(spec.y*drop-0.45*(1.0-drop))).rotated(swing)
		draw_line(pivot,point,Color("e5b868c5"),1.5,true)
		var radius:=unit*spec.z
		if i==PENDANTS.size()-1:
			draw_set_transform(point,swing-0.12+0.08*sin(clock))
			draw_texture_rect(Print.MOON,Rect2(-Vector2.ONE*radius/2,Vector2.ONE*radius),false)
			draw_set_transform(Vector2.ZERO)
		else:
			var shine:=0.9+0.1*sin(clock*2.8+i*1.8)+0.44*sin(PI*minf(1,wave*2.3))
			_star(point,radius*shine,swing*1.6,PAPER if i%2==0 else GOLD)

func _star(at:Vector2,r:float,angle:float,color:Color) -> void:
	var points:=PackedVector2Array()
	for j in 8:
		points.append(at+Vector2.UP.rotated(angle+j*PI/4.0)*r*(1.0 if j%2==0 else 0.28))
	Ink.fill(self,points,color)
	points.append(points[0])
	Ink.stroke(self,points,color,1.0)
	Ink.disc(self,at,r*0.15,House.INK)

func _wings(unit:float, floor_y:float) -> void:
	# 从原画台口左右各取一片，随画布宽度收拢；舞台中间的眼睛不拉伸。
	var top:=-unit*0.018
	var edge:=unit*0.82
	var cap:=unit*0.93
	var half:=size.x*0.5
	for side in [0,1]:
		var spread:=edge
		var x:=0.0 if side==0 else size.x-spread
		var from_x:=56.0 if side==0 else 1120.0
		draw_texture_rect_region(Print.FRAME,Rect2(x,top,spread,floor_y-top+1),Rect2(from_x,0,424,720))
		var span:=half-cap*0.5-spread
		var start:=spread if side==0 else half+cap*0.5
		draw_texture_rect_region(Print.FRAME,Rect2(start,top,span+0.4,unit*0.87),Rect2(480 if side==0 else 890,0,230,154))
	draw_texture_rect_region(Print.FRAME,Rect2(half-cap*0.5,top,cap,unit*0.87),Rect2(710,0,180,154))

func _front_row(unit:float, floor_y:float, beat:float) -> void:
	var rail:=Rect2(0,floor_y,size.x,size.y-floor_y)
	draw_texture_rect_region(House.RAIL,rail,Rect2(0,0,1600,181))
	var count:=clampi(roundi(size.x/(unit*0.58)),6,24)
	var gap:=size.x/count
	for i in count:
		var phase:=i*1.97
		var hop:=sin(PI*clampf((beat-0.48*i/count)/0.48,0,1))
		var turn:=0.058*sin(clock*1.8+phase)-0.12*hop
		var y:=size.y-unit*(0.39+0.041*(i%3)+0.18*hop+0.027*sin(clock*2+phase))
		var scale_at:=unit*(0.0038+0.00063*(i%2))
		var seat:=Vector2(gap*(i+0.5),y)
		draw_set_transform(seat,turn,Vector2(-scale_at if i%4==1 else scale_at,scale_at))
		draw_texture(House.VIEWER,Vector2(-67,0),Color.WHITE if i%2 else Color("bac5d4"))
		if fposmod(clock+i*1.72,4.7)<0.15: draw_rect(Rect2(-6,21,35,21),House.INK)
		draw_set_transform(Vector2.ZERO)
	if unit>=46: _director(unit,floor_y,beat)

func _director(unit:float, floor_y:float, beat:float) -> void:
	var k:=unit/302.0
	var pop:=sin(PI*minf(1.0,beat/0.55))
	var read:=smoothstep(0.2,0.82,sin(clock*1.5)) if not look_up and beat>1.1 else 0.0
	var origin:=Vector2(size.x-unit*0.93,floor_y+unit*0.08+sin(2.4*clock)*k*4)
	draw_set_transform(origin,-0.14,Vector2.ONE*k)
	draw_texture(House.COAT,House.OFFSET)
	var tilt:=-0.12-0.19*read+0.05*sin(clock*2)+0.33*sin(beat*13)*exp(-beat*2.7)
	draw_set_transform(origin+Vector2(0,read*7-pop*24)*k,tilt,Vector2.ONE*k)
	draw_texture(House.HEAD,House.OFFSET)
	for eye in [Vector2(-80,-29),Vector2(-25,-24)]:
		if fposmod(clock,3.1)<0.15: draw_line(eye-Vector2(13,0),eye+Vector2(13,0),House.INK,5,true)
		else: Ink.disc(self,eye+Vector2(-4,15*read-6),10,House.INK)
	if pop>0.01 or look_up:
		for i in 3:
			var dir:=Vector2.LEFT.rotated(0.39*i)
			var a:=Vector2(-119,-42)+dir*14
			draw_line(a,a+dir*(20+pop*21),GOLD,6,true)
	draw_set_transform(origin+Vector2(0,-read*18+pop*16+sin(clock*3)*3)*k,-0.14+read*0.07+pop*0.15,Vector2.ONE*k)
	draw_texture(House.NOTES,House.OFFSET)
	draw_set_transform(Vector2.ZERO)
