@abstract
extends "res://props/core/prop_interaction.gd"
## 舞台道具共用的纸戏台。演出和替演都要完成手势，结尾留一拍看机关动作。
const Art = preload("res://props/interactive/moon_winch.gd")
const House = preload("res://theatre/house_motion.gd")
const FRAME = preload("res://theatre/art/proscenium/frame.png")
const GRIP = preload("res://theatre/art/proscenium/fly_grip.png")
var theatre: Node
var age := 0.0
var payoff := -1.0

func bind(_item, stage: Node) -> void:
	theatre = stage

func advance_prop(dt: float) -> void:
	age += dt
	if payoff >= 0: payoff = minf(1.0,payoff+dt/0.55)

func complete() -> bool:
	return payoff >= 1.0

func stage_set() -> void:
	draw_rect(Rect2(-424,-300,848,610),Art.INK)
	draw_rect(Rect2(-416,-292,832,594),Art.BRASS,false,3)
	var inside := Rect2(-409,-285,818,504)
	draw_texture_rect_region(House.NIGHT,inside,Rect2(0,0,1600,618))
	for side in [-1,1]:
		draw_texture_rect(House.CLOUD,Rect2(side*235-159,-2+side*43,318,172),false)
		for i in 3:
			House.star(self,Vector2(side*(176+i*48),-165+(i%2)*64),7+3*sin(age*3+i),Art.GOLD)
	draw_texture_rect(House.BOARDS,Rect2(-409,151,818,68),false)
	draw_texture_rect_region(FRAME,inside,Rect2(0,0,1600,730))

func caption(line: String) -> void:
	var color := Art.GOLD if payoff>=0 else Art.PAPER
	for side in [-1,1]:
		House.star(self,Vector2(side*357,262),13,Art.GOLD)
	draw_string(theatre.hud.heavy,Vector2(-345,273),line,HORIZONTAL_ALIGNMENT_CENTER,690,30,color)

func arrow(start: Vector2, end: Vector2) -> void:
	var axis := start.direction_to(end)
	var wing := axis.orthogonal()*16
	var tip := end+axis*6*sin(age*6)
	for i in 2:
		var offset := Vector2(0,4) if i==0 else Vector2.ZERO
		var tint := Art.INK if i==0 else Art.PAPER
		var base := tip+offset-axis*24
		draw_line(start+offset,base, tint,9,true)
		Art.Stamp.fill(self,[tip+offset,base-wing,base+wing],tint)

func glint(at: Vector2, radius: float) -> void:
	for side in [-1,1]:
		for i in [-1,0,1]:
			var dir := Vector2(side,0).rotated(i*0.47)
			draw_line(at+dir*(radius+4),at+dir*(radius+15+4*sin(age*6)),Art.GOLD,5,true)
