extends "res://props/interactive/fly_panel.gd"
const BELL = preload("res://theatre/art/proscenium/fly_bell.png")
const AXIS := Vector2(0,-201)
const SWING := 0.65
const LENGTH := 341.0
var grabbed := false
var angle := 0.0
var beat := 0
var saved := 0
var remaining := 0.0
var overtime := false
var limit := 1.5
var offset := 0.0

func ring_at(a: float) -> Vector2:
	return AXIS+Vector2.DOWN.rotated(a)*LENGTH

func handle() -> Vector2:
	return ring_at(angle)

func hint() -> String:
	return "两声铃，得像一句话。按住金环，先甩向左边，紧接着甩向右边，响过第二声再松手。"

func press(point: Vector2) -> void:
	grabbed = payoff<0 and point.distance_to(handle())<=68
	saved=beat
	offset=point.x-handle().x

func move(point: Vector2) -> void:
	if not grabbed: return
	angle = asin(clampf((offset-point.x)/LENGTH,-sin(SWING),sin(SWING)))
	if beat==0 and angle>0.54:
		beat=1
		overtime=false
		remaining=limit
		theatre.sound.cue("chime")
	elif beat==1 and angle< -0.54:
		beat=2
		theatre.sound.cue("chime",0.7,2)

func finish(_point: Vector2) -> void:
	if not grabbed: return
	saved=beat
	if beat==2: payoff=0

func cancel() -> void:
	if grabbed: beat=saved
	grabbed=false

func advance_prop(dt: float) -> void:
	super(dt)
	if not grabbed: angle=move_toward(angle,0,dt*2.8)
	if beat==1:
		remaining-=dt
		if remaining<=0:
			beat=0
			saved=0
			overtime=true
			limit=minf(2.7,limit+0.3)
			theatre.sound.cue("slip")

func perform_step(dt: float) -> void:
	advance_prop(dt)
	if payoff>=0: return
	if not grabbed: press(handle())
	move(ring_at(move_toward(angle,SWING if beat==0 else -SWING,dt*1.65)))
	if beat==2: finish(handle())

func _draw() -> void:
	stage_set()
	draw_line(AXIS,AXIS+Vector2.UP*56,Art.INK,15,true)
	draw_line(AXIS,AXIS+Vector2.UP*56,Art.GOLD,5,true)
	for i in 2:
		var target := ring_at(SWING if i==0 else -SWING)
		var tint := Art.GOLD if beat>i else Art.PAPER
		Art.Stamp.disc(self,target,42,Art.INK)
		Art.Stamp.ring(self,target,39,tint,4)
		House.star(self,target,24,tint)
		if i==beat: glint(target,43)
	draw_set_transform(AXIS,angle)
	draw_line(Vector2(0,185),Vector2(0,LENGTH-30),Art.INK,16,true)
	draw_line(Vector2(0,185),Vector2(0,LENGTH-30),Art.GOLD,5,true)
	draw_texture_rect(BELL,Rect2(-124,-20,248,253),false)
	draw_texture_rect(GRIP,Rect2(-46,LENGTH-46,92,92),false)
	draw_set_transform(Vector2.ZERO)
	if beat<2 and not grabbed and absf(angle)<0.1:
		var side := -1 if beat==0 else 1
		arrow(Vector2(62*side,139),Vector2(146*side,114))
	caption(["这两声隔远了！往左再起个头" if overtime else "头一声，按住金环往左甩！","叮！往右，接上这一声！　%.1f 秒"%remaining,"咚！好，松手！" if payoff<0 else "好一对清脆的铃声！"][beat])
