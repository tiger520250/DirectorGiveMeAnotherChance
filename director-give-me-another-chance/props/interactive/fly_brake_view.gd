extends "res://props/interactive/fly_panel.gd"
const WHEEL = preload("res://theatre/art/proscenium/fly_valve.png")
const LIMIT := 2.25
var grace := 0.0
const OUT := 263.0
const IN := 97.0
var pins := [OUT,OUT]
var active := -1
var locked := -1
var offset := 0.0
var left := 0.0
var slipped := false

func handle(index: int) -> Vector2:
	return Vector2(pins[index]*(-1 if index==0 else 1),-8)

func hint() -> String:
	return "两头各有一根金销。先把一根往轮心推到底，松手，趁它还没弹回来，赶紧推另一根！"

func press(point: Vector2) -> void:
	if payoff>=0: return
	for i in 2:
		if i!=locked and point.distance_to(handle(i))<=66:
			active=i
			offset=point.x-handle(i).x
			slipped=false
			return

func move(point: Vector2) -> void:
	if active<0: return
	pins[active]=clampf((point.x-offset)*(-1 if active==0 else 1),IN,OUT)

func finish(_point: Vector2) -> void:
	if active<0: return
	if pins[active]>IN+20:
		theatre.sound.cue("slide",1.3,-6)
		cancel()
		return
	pins[active]=IN
	if locked>=0:
		payoff=0
		theatre.sound.cue("thud")
	else:
		locked=active
		left=LIMIT+grace
		theatre.sound.cue("latch")
	active=-1

func cancel() -> void:
	if active>=0: pins[active]=OUT
	active=-1

func advance_prop(dt: float) -> void:
	super(dt)
	if payoff>=0 or locked<0: return
	left=maxf(0,left-dt)
	if left<=0:
		pins[locked]=OUT
		locked=-1
		slipped=true
		grace=minf(1.5,grace+0.5)
		theatre.sound.cue("pop")

func perform_step(dt: float) -> void:
	advance_prop(dt)
	if payoff>=0: return
	if active<0: press(handle(1 if locked==0 else 0))
	move(handle(active).move_toward(Vector2(0,-8),dt*320))
	if pins[active]<=IN+2: finish(handle(active))

func _draw() -> void:
	stage_set()
	var axis := Vector2(0,-8)
	var spin := 0.0 if locked>=0 else sin(age*3)*0.11
	draw_set_transform(axis,spin)
	draw_texture_rect(WHEEL,Rect2(-184,-184,368,368),false)
	draw_set_transform(Vector2.ZERO)
	if locked>=0 and payoff<0:
		draw_arc(axis,192,-PI/2,TAU*left/(LIMIT+grace)-PI/2,84,Art.GOLD if left>1 else Art.RED,9,true)
	for i in 2:
		var side := -1 if i==0 else 1
		var at := handle(i)
		var end := at-Vector2(47*side,0)
		var tail := Vector2(283*side,-8)
		draw_line(tail,end,Art.INK,46,true)
		draw_line(tail,end,Art.BRASS,32,true)
		draw_line(tail-Vector2(0,8),end-Vector2(0,8),Art.GOLD,11,true)
		Art.Stamp.disc(self,at,41,Art.INK)
		draw_texture_rect(GRIP,Rect2(at-Vector2.ONE*43,Vector2.ONE*86),false)
		if locked==i or payoff>=0:
			House.star(self,at,19,Art.GOLD)
		elif i!=active:
			glint(at,42)
			arrow(at-Vector2(60*side,0),at-Vector2(137*side,0))
	var line := "左右各一根金销，挨个儿往轮心推"
	if slipped: line="哎，弹回来了！这回两头接紧些"
	if locked>=0: line="趁它没弹回来，快推另一根！ %.1f 秒"%left
	if active>=0 and pins[active]<=IN+20: line="到头了，松手让它咬住！"
	if payoff>=0: line="咔嗒！这下它可转不动了！"
	caption(line)
