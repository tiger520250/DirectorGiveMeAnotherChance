extends "res://props/interactive/fly_panel.gd"
## 三次制动：金弧逐渐收窄，错过只重试当前档。按下时采样，正常抬指才提交。
const WHEEL = preload("res://theatre/art/proscenium/fly_valve.png")
const CENTER := Vector2(0,-6)
const TARGETS := [-1.45,0.3,-2.65]
var phase := 0
var misses := 0
var needle := -3.05
var spin := 0.0
var held := false
var hit := false
var notice := 0.0
var off_button := false

func width() -> float:
	return 0.65-0.10*phase+minf(misses*0.13,0.46)

func on_mark() -> bool:
	return phase<3 and absf(angle_difference(needle,TARGETS[phase]))<=width()

func hint() -> String:
	return "这红轮自己会转，咱们得叫它停！白针一进金弧，就点轮心的星。点准三回，方能刹住。"

func press(point: Vector2) -> void:
	if payoff>=0: return
	held=point.distance_to(CENTER)<=82
	off_button=not held
	hit=held and on_mark()
	if not held: notice=1.1

func move(point: Vector2) -> void:
	if held and point.distance_to(CENTER)>100: cancel()

func finish(_point: Vector2) -> void:
	if not held: return
	held=false
	if hit:
		phase+=1
		misses=0
		notice=0
		theatre.sound.cue("latch",0.83+0.18*phase)
		if phase==3:
			payoff=0
			theatre.sound.cue("thud")
	else:
		notice=0.72
		misses+=1
		theatre.sound.cue("slip",1.25,-3)

func cancel() -> void:
	held=false

func advance_prop(dt: float) -> void:
	super(dt)
	notice=maxf(0,notice-dt)
	if held or payoff>=0: return
	var was := on_mark()
	var turn := dt*(2.55+phase*0.33)/(1+0.13*mini(misses,4))
	needle=wrapf(needle+turn,-PI,PI)
	spin=wrapf(spin+turn*(0.6-0.19*phase),-PI,PI)
	if not was and on_mark(): theatre.sound.cue("tick",1.3)

func perform_step(dt: float) -> void:
	advance_prop(dt)
	if on_mark():
		press(CENTER)
		finish(CENTER)

func _draw() -> void:
	stage_set()
	# 每刹一次，右侧的纸月亮就稳一点，轮子也随之减速。
	var wobble := (3-phase)*sin(age*6)
	var moon := Vector2(268+wobble*5,-8+wobble*12)
	draw_line(Vector2(268,-207),moon,Art.INK,9,true)
	draw_line(Vector2(268,-207),moon,Art.GOLD,4,true)
	draw_texture_rect(House.MOON,Rect2(moon-Vector2.ONE*64,Vector2.ONE*128),false)
	if payoff>=0: glint(moon,66)
	draw_set_transform(CENTER,spin)
	draw_texture_rect(WHEEL,Rect2(-161,-161,322,322),false)
	draw_set_transform(Vector2.ZERO)
	var ready := on_mark()
	if phase<3:
		var mark: float = TARGETS[phase]
		draw_arc(CENTER,184,mark-width(),mark+width(),40,Art.INK,37,true)
		draw_arc(CENTER,184,mark-width(),mark+width(),40,Art.PAPER if ready else Art.GOLD,25,true)
		var axis := Vector2.from_angle(needle)
		var tip := CENTER+axis*196
		draw_line(CENTER,tip,Art.INK,19,true)
		draw_line(CENTER,tip,Art.PAPER,10,true)
		Art.Stamp.disc(self,tip,15,Art.INK)
		Art.Stamp.disc(self,tip,10,Art.PAPER)
	for i in 3:
		var at := Vector2(-254,90-i*68)
		Art.Stamp.disc(self,at,27,Art.INK)
		Art.Stamp.ring(self,at,24,Art.GOLD,3)
		House.star(self,at,18,Art.GOLD if phase>i else Art.SEA)
	Art.Stamp.disc(self,CENTER,67,Art.INK)
	Art.Stamp.disc(self,CENTER,59,Art.GOLD if ready else Art.RED)
	Art.Stamp.ring(self,CENTER,56,Art.PAPER,3)
	var star:=PackedVector2Array()
	for i in 10:
		star.append(CENTER+Vector2.UP.rotated(i*PI/5)*(48 if i%2==0 else 21))
	Art.Stamp.fill(self,star,Art.INK if ready else Art.PAPER)
	var line := "看准了！白针进金弧，就点轮心的星"
	if notice>0: line="别帮它转！要点正中那颗星" if off_button else "错过这趟，等它再转一圈"
	if ready:
		glint(CENTER,69)
		line="就是这会儿，点星星！"
	if payoff>=0: line="吁——总算刹住了！"
	caption("%d / 3    "%phase+line)
