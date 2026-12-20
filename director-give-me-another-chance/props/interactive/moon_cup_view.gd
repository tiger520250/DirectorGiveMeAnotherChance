extends "res://props/interactive/fly_panel.gd"
const CUP = preload("res://theatre/art/proscenium/fly_cup.png")
const START := -145.0
const PIVOT := Vector2(-54,50)
const HANDLE := Vector2(-98,6)
@export var pour := false
var grabbed := false
var offset := Vector2.ZERO
var x := START
var tilt := 0.0
var miss := false
var shadow := Vector2.ZERO
var caught := 0
var misses := 0

func aim() -> Vector2:
	return Vector2(190,-98+74*sin(age*2.45))

func aligned() -> bool:
	return absf(aim().y+98)<=32+mini(misses,4)*8

func center() -> Vector2:
	return PIVOT if pour else Vector2(x,97)

func handle() -> Vector2:
	return center()+HANDLE.rotated(tilt) if pour else center()+Vector2(20,0)

func moon() -> Vector2:
	return Vector2(96+81*sin(age*2.05) if caught==0 else -84+89*sin(age*2.9),-85)

func ready() -> bool:
	return tilt>=1.08 and aligned() if pour else absf(moon().x-x-18)<=36+mini(misses,3)*10

func hint() -> String:
	return "月亮可别倒偏了。往上提左边的杯把，等那颗金星钻进白圈，立刻松手！" if pour else "杯子跟着月影走。左右拖动，等月影正对杯口就松手。右边接一回，左边再接一回。"

func press(point: Vector2) -> void:
	if payoff>=0: return
	grabbed = point.distance_to(handle())<=72 if pour else Rect2(center()-Vector2(138,103),Vector2(276,206)).has_point(point)
	offset = point-handle()
	if grabbed: miss=false

func move(point: Vector2) -> void:
	if not grabbed: return
	if pour:
		var arm := point-offset-PIVOT
		tilt=clampf((HANDLE.y-arm.y)/83.0,0,1.45)
	else:
		x=clampf(point.x-offset.x-20,-179,171)

func finish(_point: Vector2) -> void:
	if not grabbed: return
	if ready():
		shadow=aim() if pour else moon()
		misses=0
		if not pour and caught==0:
			caught=1
			theatre.sound.cue("chime",1.24)
			return
		payoff=0
		theatre.sound.cue("chime" if pour else "pop")
	else:
		miss=true
		misses+=1
		theatre.sound.cue("tap")

func cancel() -> void:
	grabbed=false
	if payoff<0 and pour: tilt=0

func perform_step(dt: float) -> void:
	advance_prop(dt)
	if payoff>=0: return
	if not grabbed: press(handle())
	var target := PIVOT+HANDLE+Vector2.UP*(tilt*83+dt*180) if pour else handle().move_toward(moon()+Vector2(2,182),dt*340)
	move(target)
	if ready():
		finish(target)
		cancel()

func _draw() -> void:
	stage_set()
	var t := smoothstep(0.0,1.0,payoff)
	var lip := center()+Vector2(18,-58).rotated(tilt)
	var at := lip.lerp(shadow,t) if pour else moon() if payoff<0 else shadow.lerp(lip,t)
	var size := lerpf(69,205,t) if pour else lerpf(199,20,t)
	if pour and payoff<0:
		var mark := Vector2(190,-98)
		draw_line(mark+Vector2.UP*74,mark+Vector2.DOWN*74,Art.BRASS,4,true)
		Art.Stamp.ring(self,mark,39+mini(misses,4)*8,Art.PAPER,5)
		House.star(self,aim(),29,Art.GOLD)
		if aligned(): glint(mark,46)
	if not pour and payoff<0:
		for i in 4: House.star(self,Vector2(at.x,2+i*13),5,Art.GOLD)
	draw_set_transform(center(),tilt)
	draw_texture_rect(CUP,Rect2(-126,-106.5,252,213),false)
	draw_set_transform(Vector2.ZERO)
	if not pour or payoff>=0:
		draw_texture_rect(House.MOON,Rect2(at-Vector2.ONE*size/2,Vector2.ONE*size),false,Color(1,1,1,1-t*t if not pour else 1))
	if pour and payoff<0:
		draw_texture_rect(House.MOON,Rect2(lip-Vector2.ONE*38,Vector2.ONE*76),false)
		if tilt<1.08:
			glint(handle(),34)
			arrow(Vector2(-178,-6),Vector2(-137,-100))
	elif payoff<0:
		if ready(): glint(lip,90)
		else:
			var side := signf(at.x-lip.x)
			arrow(Vector2(x+side*38,-29),Vector2(x+side*117,-29))
	var line := "托住左边的杯把，往上提，慢着点儿！" if pour else "左右挪杯，接两回月光　%d / 2"%caught
	if miss: line = "差一点儿！等金星进白圈再松手" if pour else "月影溜了！挪准杯口再松手"
	if pour and tilt>=1.08: line="且稳住杯子，等金星进白圈"
	if grabbed and ready(): line = "松手！送月亮回天上！" if pour else "正对杯口！快松手！"
	if payoff>=0: line = "走喽，月亮！" if pour else "瞧，杯里也有一轮月亮！"
	caption(line)
