extends "res://props/core/prop_interaction.gd"
const Art = preload("res://props/interactive/moon_winch.gd")
const TRAVEL := TAU * 1.5
var theatre: Node
var wound := 0.0
var grabbed := false
var previous := 0.0
var latched := false
var unlocked := false
var pressing_catch := false
var slack := 0.0
var slipping := false

# 松劲后只回退到最近的棘齿，不会丢掉已解开的锁。
func advance_prop(dt: float) -> void:
	if grabbed or jammed() or latched or wound>=TRAVEL: return
	slack+=dt
	if slack<0.7: return
	var stop := floorf(wound/(PI/2)+0.001)*PI/2
	if wound>stop+0.01:
		if not slipping: theatre.sound.cue("slip",1.12,-4)
		slipping=true
		wound=move_toward(wound,stop,dt*2.3)

func jammed() -> bool:
	return not unlocked and wound>=TRAVEL/2

func bind(_item, stage: Node) -> void:
	theatre = stage

func handle() -> Vector2:
	return Art.AXLE + Vector2.from_angle(Art.START+wound)*Art.RADIUS

func hint() -> String:
	return "抓住红把手，顺时针摇一圈半。半路卡住了可别硬拧，先松手，点一下正中的金星，再接着摇。"

func press(point: Vector2) -> void:
	pressing_catch = jammed() and point.distance_to(Art.CATCH)<=60
	grabbed = not jammed() and not latched and point.distance_to(handle()) <= 58
	if grabbed:
		slack=0
		slipping=false
		theatre.sound.cue("hoist",1.16,-5)
	previous = (point-Art.AXLE).angle()

func move(point: Vector2) -> void:
	if not grabbed: return
	var axis := point-Art.AXLE
	if axis.length()<42 or axis.length()>212:
		cancel()
		return
	var step := angle_difference(previous,axis.angle())
	if absf(step)>PI/2:
		cancel()
		return
	previous = axis.angle()
	var before := wound
	wound = clampf(wound+step,0,TRAVEL if unlocked else TRAVEL/2)
	if not unlocked and wound>=TRAVEL/2-0.025:
		wound=TRAVEL/2
		grabbed=false
		theatre.sound.cue("latch")
	if wound>=TRAVEL-0.04: wound=TRAVEL
	if floori(before/(PI/2))<floori(wound/(PI/2)): theatre.sound.cue("tick",0.95+wound/20)
	queue_redraw()

func finish(point: Vector2) -> void:
	# 系统中断和手指正常抬起由特写容器分别处理。
	if pressing_catch and point.distance_to(Art.CATCH)<=60:
		unlocked=true
		theatre.sound.cue("pop")
		queue_redraw()
	if grabbed and wound>=TRAVEL:
		latched = true
		theatre.sound.cue("thud")

func cancel() -> void:
	pressing_catch=false
	grabbed = false

func complete() -> bool:
	return latched

func perform_step(dt: float) -> void:
	if jammed():
		press(Art.CATCH)
		finish(Art.CATCH)
		cancel()
		return
	if not grabbed: press(handle())
	var next := minf(TRAVEL,wound+minf(dt*4.5,0.4))
	move(Art.AXLE+Vector2.from_angle(Art.START+next)*Art.RADIUS)
	if wound>=TRAVEL: finish(handle())

func _draw() -> void:
	draw_rect(Rect2(-424,-300,848,610),Art.INK)
	draw_rect(Rect2(-413,-289,826,588),Art.NIGHT)
	draw_rect(Rect2(-408,-284,816,578),Art.BRASS,false,3)
	Art.panel(self,wound/TRAVEL,Art.START+wound,1.0)
	for i in 6:
		draw_rect(Rect2(-183+i*62,-261,56,13),Art.GOLD if wound+0.001>=(i+1)*PI/2 else Art.SEA)
	if jammed():
		Art.Stamp.disc(self,Art.CATCH,53,Art.INK)
		Art.Stamp.disc(self,Art.CATCH,46,Art.RED)
		Art.Stamp.ring(self,Art.CATCH,48,Art.PAPER,4)
		var star:=PackedVector2Array()
		for i in 10:
			star.append(Art.CATCH+Vector2.UP.rotated(i*PI/5)*(39 if i%2==0 else 17))
		Art.Stamp.fill(self,star,Art.GOLD)
	elif wound<TRAVEL:
		var end := Art.START+wound+1.45
		draw_arc(Art.AXLE,Art.RADIUS,end-1.0,end,26,Art.PAPER,7,true)
		var axis := Vector2.from_angle(end)
		var tip := Art.AXLE+axis*Art.RADIUS
		draw_colored_polygon(PackedVector2Array([tip-axis*16,tip+axis*16,tip+axis.rotated(PI/2)*24]),Art.PAPER)
	var line := "月亮要上楼喽！握住红把手，顺时针摇" if not unlocked else "开了！顺时针接着摇，送它上去"
	if slipping: line="哎，绳子往回溜了！快抓住红把手接着摇"
	if jammed(): line="卡住了？别硬拧，松手点中间的金星"
	elif wound>=TRAVEL: line="好，月亮到顶了！可以松手啦"
	draw_string(theatre.hud.heavy,Vector2(-384,271),line,HORIZONTAL_ALIGNMENT_CENTER,768,28,Art.PAPER)
