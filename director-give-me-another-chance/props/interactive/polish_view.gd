extends "res://props/interactive/fly_panel.gd"
## 杯底的月影上有猫爪印。按在印子上来回擦，不靠点击次数或设备帧率。
const MARKS := [Vector2(-82,-96),Vector2(80,-48),Vector2(-34,64)]
const RUB := 165.0
const PAW = preload("res://actors/skins/print/cat_paw.svg")
var dirt := [RUB,RUB,RUB]
var rubbing := false
var last := Vector2.ZERO
var clean := 0
var saved := []
var flash := 0.0
var sparkle := Vector2.ZERO

func hint() -> String:
	return "月亮上可不该长黑梅花。按住爪印来回擦，擦净一个就亮一颗星。等三颗星亮齐了再松手。"

func press(point: Vector2) -> void:
	if payoff>=0: return
	saved=dirt.duplicate()
	last=point
	rubbing=true

func move(point: Vector2) -> void:
	if not rubbing or point==last: return
	var distance := last.distance_to(point)
	for i in MARKS.size():
		if dirt[i]<=0: continue
		# 只累计落在污迹圆内的轨迹长度，跨屏甩动不能一笔抹完。
		var delta: Vector2 = MARKS[i]-last
		var along := delta.dot(last.direction_to(point))
		var span := 54*54-delta.length_squared()+along*along
		if span<=0: continue
		var half := sqrt(span)
		var rub := clampf(along+half,0,distance)-clampf(along-half,0,distance)
		if rub<=0: continue
		dirt[i]=maxf(0,dirt[i]-rub)
		if dirt[i]<=0:
			clean+=1
			flash=0.42
			sparkle=MARKS[i]
			theatre.sound.cue("chime",0.85+clean*0.17)
	last=point

func finish(_point: Vector2) -> void:
	if not rubbing: return
	rubbing=false
	if clean==MARKS.size():
		payoff=0
		theatre.sound.cue("pop")

func cancel() -> void:
	if not rubbing: return
	rubbing=false
	dirt=saved
	clean=dirt.count(0.0)

func advance_prop(dt: float) -> void:
	super(dt)
	flash=maxf(0,flash-dt)

func perform_step(dt: float) -> void:
	advance_prop(dt)
	if payoff>=0: return
	var index := clean
	var mark: Vector2=MARKS[index]
	if not rubbing: press(mark-Vector2(49,0))
	move(last.move_toward(mark+Vector2(49 if dirt[clean]>70 else -49,0),dt*410))
	if dirt[index]<=0: finish(last)

func _draw() -> void:
	stage_set()
	var center:=Vector2(0,-26)
	Art.Stamp.disc(self,center,217,Art.INK)
	Art.Stamp.ring(self,center,207,Art.GOLD,7)
	draw_texture_rect(House.MOON,Rect2(center-Vector2.ONE*198,Vector2.ONE*396),false)
	for i in MARKS.size():
		var p: Vector2=MARKS[i]
		var a: float=dirt[i]/RUB
		if a>0:
			draw_set_transform(p,0.53*i-0.65,Vector2.ONE*(0.66+a*0.34))
			var color:=Color(Art.INK,0.46+0.54*a)
			draw_circle(Vector2(0,1),51,Color(Art.PAPER,0.72*a),true,-1,true)
			Art.Stamp.ring(self,Vector2(0,1),53,Color(Art.GOLD,0.8),4)
			draw_arc(Vector2(0,1),53,-PI/2,TAU*(1.0-a)-PI/2,36,Art.PAPER,7,true)
			draw_circle(Vector2(0,14),28,color,true,-1,true)
			for j in 4: draw_circle(Vector2((j-1.5)*23,-24+absf(j-1.5)*12),11,color,true,-1,true)
			draw_set_transform(Vector2.ZERO)
		House.star(self,Vector2(263,-105+74*i),24,Art.GOLD if i<clean else Art.SEA)
	if flash>0: glint(sparkle,54-flash*55)
	if not rubbing and clean==0:
		var tip:=MARKS[0]+Vector2(sin(age*6)*48,-12)
		draw_texture_rect(PAW,Rect2(tip-Vector2(36,75),Vector2(72,84)),false)
	elif rubbing: Art.Stamp.ring(self,last,42,Art.PAPER,4)
	if payoff>=0: glint(center,214)
	caption("这才是月亮本来的模样！" if payoff>=0 else "一尘不染！松手，亮给大伙儿瞧！" if clean==3 else "按住黑爪印，来回擦个干净　%d / 3"%clean)
