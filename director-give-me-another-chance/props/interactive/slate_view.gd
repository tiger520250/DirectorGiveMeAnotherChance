extends "res://props/core/prop_interaction.gd"
const Art = preload("res://props/interactive/slate.gd")
const ZOOM := 4.35
const OPEN := -0.43
const PIVOT := Art.PIVOT * ZOOM
var theatre: Node
var angle := OPEN
var grabbed := false
var clapped := false
var contact_offset := Vector2.ZERO

func bind(_item, stage: Node) -> void:
	theatre = stage

func handle() -> Vector2:
	return PIVOT + Vector2.RIGHT.rotated(angle)*Art.LENGTH*ZOOM

func hint() -> String:
	return "按住金圈，把上面的拍板往下压，听到响声就完成了。"

func press(point: Vector2) -> void:
	grabbed = point.distance_to(handle()) <= 58
	contact_offset = handle() - point

func move(point: Vector2) -> void:
	if not grabbed or clapped: return
	var axis := point + contact_offset - PIVOT
	if axis.x < 80: return
	angle = clampf(axis.angle(), OPEN, 0.0)
	if angle >= -0.025:
		angle = 0
		clapped = true
		theatre.sound.cue("thud")
	queue_redraw()

func cancel() -> void:
	grabbed = false

func complete() -> bool:
	return clapped

func perform_step(dt: float) -> void:
	if not grabbed: press(handle())
	move(handle()+Vector2.DOWN*dt*370)

func paint_slate() -> void:
	draw_rect(Rect2(-424,-300,848,610),Art.INK)
	draw_rect(Rect2(-418,-294,836,598),Color("1b383e"))
	draw_rect(Rect2(-406,-282,812,574),Art.GOLD,false,2)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*ZOOM)
	Art.paint_board(self,angle)
	draw_set_transform(Vector2.ZERO)
	var end := handle()
	draw_arc(end,40,0,TAU,48,Art.GOLD,5,true)
	if not clapped and angle < -0.2:
		draw_dashed_line(end+Vector2.DOWN*48,end+Vector2.DOWN*93,Art.GOLD,4,9)
		draw_polyline(PackedVector2Array([end+Vector2(-15,79),end+Vector2(0,96),end+Vector2(15,79)]),Art.GOLD,5,true)

func _draw() -> void:
	paint_slate()
	draw_string(theatre.hud.heavy,Vector2(-123,271),"按住金圈，向下打板",HORIZONTAL_ALIGNMENT_LEFT,-1,29,Art.PAPER)
