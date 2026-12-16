extends RefCounted
const DetailInk = preload("res://actors/ink.gd")
## 只记录抓住时的相对位置。手套永远指向实际输入，惯性只影响画出来的手腕。
const Art = preload("res://props/closeup_art.gd")
const INK := Color("161a21")
const PAPER := Color("fff0bf")
const GOLD := Color("ffbf39")
var offset := Vector2.ZERO
var clock := 0.0
var fist := 0.0
var tilt := 0.0
var last := Vector2.ZERO
var moving := false
var speed := Vector2.ZERO
var burst_at := Vector2.ZERO
var pulse := 0.0
var impact := false

# 只在按下的一刻取得抓点；移动经过目标不产生抓取。
func in_reach(hand: Vector2, grip: Vector2, reach: float) -> bool:
	return ((hand-grip)/Vector2(reach,34)).length_squared()<=1.0

func grip_at(hand: Vector2, grip: Vector2, reach: float) -> bool:
	if not in_reach(hand,grip,reach): return false
	offset = hand-grip
	burst(grip)
	return true

func burst(at: Vector2, heavy := false) -> void:
	burst_at = at
	pulse = 1.0
	impact = heavy

func advance(dt: float) -> void:
	clock += dt
	pulse = maxf(0,pulse-dt*3.7)

func tick(dt: float, hand: Vector2, held: bool) -> void:
	advance(dt)
	fist = move_toward(fist, float(held),dt*(14 if held else 9))
	var velocity := (hand-last)/maxf(dt,0.001) if moving and held else Vector2.ZERO
	speed = speed.lerp(velocity.limit_length(1900),1-exp(-21*dt))
	tilt = lerpf(tilt,clampf(speed.x*0.00025,-0.31,0.31),1-exp(-22*dt))
	last = hand
	moving = held

func sparks(c: Node2D) -> void:
	if pulse<=0: return
	var radius := 45.0+(1-pulse*pulse)*(58 if impact else 34)
	for j in (10 if impact else 7):
		var ray := Vector2.RIGHT.rotated(j*TAU/(10 if impact else 7)+0.28)
		var p := burst_at+ray*radius
		c.draw_line(p,p+ray*pulse*(29 if j%2==0 else 16),Color(PAPER if j%2==0 else GOLD,pulse),5,true)

func target(c: Node2D, grip: Vector2, direction: Vector2, attached: bool, progress: float, hand: Vector2) -> void:
	var close := 1.0-smoothstep(42,138,hand.distance_to(grip))
	var r := 48.0 if attached else 47.0+4*sin(clock*5)-7*close
	var col := GOLD if attached or close>0.48 else PAPER
	for j in 4:
		var a := j*PI/2+0.2+0.12*sin(clock*3)
		DetailInk.arc(c, grip,r,a,a+0.73,14,INK,8,true)
		DetailInk.arc(c, grip,r,a,a+0.73,14,col,4,true)
	if not attached: return
	DetailInk.arc(c, grip,56,-PI/2,TAU*progress-PI/2,48,INK,10,true)
	DetailInk.arc(c, grip,56,-PI/2,TAU*progress-PI/2,48,GOLD,5,true)
	var tip := grip+direction*(83+sin(clock*12)*5)
	var wing := direction.orthogonal()*11
	for width in [10,5]:
		DetailInk.stroke(c, [tip-direction*12+wing,tip,tip-direction*12-wing],INK if width==10 else PAPER,width,true)

func draw_hand(c: Node2D, hand: Vector2, attached: bool) -> void:
	if speed.length()>470:
		var ray := speed.normalized()
		for j in [-1,1]:
			var p: Vector2 = hand-ray*49+ray.orthogonal()*j*23
			c.draw_line(p,p-speed*0.028,Color(PAPER,0.56),3,true)
	var squash := (0.14*pulse if attached else 0.0)+0.09*sin(fist*PI)
	Art.glove(c,hand,fist,tilt,Vector2(1.0+squash,1.0-squash))

# 共用舞台灯纹。只改变背景，画面中可抓取的物体不跟着转。
func rays(c: Node2D, center: Vector2, radius: Vector2, count: int, color: Color, inner := 0.0) -> void:
	for i in count:
		var ray := Vector2.RIGHT.rotated(TAU*i/count+clock*0.085)
		var length := 0.94+0.06*sin(clock*2.8+i*2.4)+0.055*pulse
		var tip := center+ray*radius*length
		if inner>0:
			c.draw_line(center+ray*inner,tip,color,3,true)
		else:
			DetailInk.fill(c, [center,tip,center+ray.rotated(2.4/count)*radius*length],color)

func glint(c: Node2D, at: Vector2, delay := 0.0, size := 13.0) -> void:
	var u := fposmod(clock+delay,2.8)/0.64
	if u>=1 or u<=0.02: return
	for i in 2:
		var d := Vector2.RIGHT.rotated(i*PI/2+u*0.68)*size*sin(u*PI)
		c.draw_line(at-d,at+d,Color(PAPER,sin(u*PI)),4,true)
