@tool
extends Node2D
## 与主菜单共用 House、吊景和舞台灯。固定后景在布置层之前，台口在布置层之后。
const House=preload("res://theatre/house.gd")
const Motion=preload("res://theatre/house_motion.gd")
const Scenery=preload("res://workshop/core/scenery.gd")
const SUN:=Color("ffbe32")
const CREAM:=Color("fff0c7")
const CENTER:=Vector2(1100,421)
var house:House
var clock:=0.0
var flats:=[]
var camera:=Transform2D(0,Vector2(48,0))
var tint:=Color.TRANSPARENT
var _last_tick:=-1

func install(canvas:Control) -> void:
	house=preload("res://theatre/house.tscn").instantiate()
	house.preview=true
	house.cover=0
	show_behind_parent=true
	canvas.add_child(self)
	canvas.add_child(house)
	visibility_changed.connect(_wake)
	_wake()

func _wake() -> void:
	set_process(is_visible_in_tree())
	if is_visible_in_tree(): _advance()

func fit_stage(available:Vector2,crop:=true) -> void:
	# 窄栏允许裁去两翼外沿，保留幕结和完整观众席，避免把顶幕拉成一条色带。
	var width:=maxf(available.x,minf(available.y*House.DESIGN.aspect(),available.x*1600.0/1376.0))
	if not crop: width=available.x
	transform=House.projection(Vector2(width,available.y))
	position.x-=(width-available.x)*0.5
	house.transform=transform
	house.get_node("OuterDrape").fit((position/scale).max(Vector2.ZERO))

func set_scene(layout:Dictionary,scene:Dictionary) -> void:
	flats=Scenery.resolve(layout,scene)
	tint={"blue":Color("19449255"),"dark":Color("150a1c99"),"dim":Color("150a1c66"),"cool":Color("19449255")}.get(layout.get("light","warm"),Color.TRANSPARENT)
	queue_redraw()

func cheer() -> void:
	house.motion.nod_at=clock
	house.motion.cheer_at=clock
	house.motion.fan=6

func _process(dt:float) -> void:
	clock+=dt
	var tick:=floori(clock*24)
	if tick!=_last_tick:
		_last_tick=tick
		_advance()

func _advance() -> void:
	house.motion.update_hangers(clock,true)
	house.get_node("FrontRow").queue_redraw()
	queue_redraw()

func _draw() -> void:
	draw_texture(Motion.NIGHT,Vector2.ZERO)
	if not flats.is_empty():
		draw_set_transform_matrix(camera)
		Scenery.paint(self,flats)
		draw_set_transform(Vector2.ZERO)
	var custom:=Scenery.custom_sky(flats)
	if not custom: house.motion.decorations(self,clock)
	var pulse:=0.012*sin(clock*2.3)
	var view:=camera.translated_local(Vector2(-48,0))
	house.motion.stage_lights(self,clock,CENTER,clock,Vector2.ONE*(1+pulse),Color.TRANSPARENT if custom else Color.WHITE,Vector2(CENTER.x,675),Vector2(1+pulse,1),view)
	if tint.a>0: draw_rect(Rect2(0,0,1600,719),tint)
