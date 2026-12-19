extends "res://theatre/print_layer.gd"
## 舞台内的纸板，全程不接管指针。剪影和评分使用同一份标定骨架。
const Session = preload("res://actions/session.gd")
const STAIRS = preload("res://theatre/art/risers.png")
const WOOD := Color("ad6241")
const BLACK := Color("121520")
var stamp := 0.0
var stamped := -1
@onready var session: Session = $"../Tasks".actions

func _ready() -> void:
	super()
	session.completed.connect(_complete)

func _complete(event: Dictionary) -> void:
	if event.station<0: return
	stamped = event.station
	stamp = 0.65
	theatre.sound.cue("paper")
	theatre.sound.cue("bow")

func _process(dt: float) -> void:
	if not visible: return
	stamp = maxf(0,stamp-dt)
	queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2(100,590),0,Vector2(-1,1))
	draw_texture(STAIRS,Vector2.ZERO)
	for i in Session.BOARDS.size():
		var x := Session.center(i)
		if x+position.x < -520 or x+position.x > 2010: continue
		var active := session.station==i
		var rule = Session.BOARDS[i]
		var pts: PackedVector2Array = Session.Eval.mirror(rule.points) if session.mirrored(i) else rule.points
		var pivot := Vector2(x,688)
		var rocking := 0.025*stamp*sin(31*stamp) if stamped==i else 0.0
		draw_set_transform(pivot+Vector2(0,-688).rotated(rocking),rocking)
		_backdrop(active)
		_silhouette(pts,6,PAPER if active else Color("cba16c"))
		_silhouette(pts,0,Color("272535") if active else BLACK)
		if active or (session.station<0 and absf(x+position.x-752)<420): _sign(i,active)

func _backdrop(active: bool) -> void:
	var light := Color("ffc4572b") if active else Color("ffc45712")
	draw_colored_polygon([Vector2(-78,55),Vector2(78,55),Vector2(330,683),Vector2(-330,683)],light)
	for r in [224,205,190]: draw_circle(Vector2(0,452),r,light,true,-1,true)
	draw_arc(Vector2(0,452),213,0,TAU,100,Color("ffe1a48a"),2,true)
	for i in 24:
		var v := Vector2.RIGHT.rotated(i*PI/12)
		draw_line(Vector2(0,452)+v*209,Vector2(0,452)+v*221,PAPER,3,true)
	for side in [-1,1]:
		var end := Vector2(side*133,680)
		draw_line(end,Vector2(0,485),INK,16,true)
		draw_line(end,Vector2(0,485),WOOD,9,true)
	_shape(Rect2(-174,679,348,17),INK,6)
	_shape(Rect2(-171,678,341,9),WOOD,5)
	for x in [-131,131]: draw_circle(Vector2(x,683),3,GOLD,true,-1,true)

# 名牌和按钮共用同一组舞台坐标；按钮避开演员的主要操作区。
func _card_x(i: int) -> float:
	return clampf(Session.center(i)+position.x+363,1000,1150)

func mirror_rect() -> Rect2:
	return Rect2(_card_x(session.station)-111,453,222,56)

func _sign(i: int, active: bool) -> void:
	var rule = Session.BOARDS[i]
	var origin := Vector2(_card_x(i)-position.x,332)
	var angle := 0.032 + 0.015*sin(theatre.time*1.7+i)
	for x in [-95,95]:
		var knot := origin+Vector2(x,-115).rotated(angle)
		draw_line(Vector2(knot.x,0),knot,INK,7,true)
		draw_line(Vector2(knot.x,0),knot,WOOD,3,true)
	draw_set_transform(origin,angle)
	var rect := Rect2(-146,-130,292,320 if active else 260)
	_shape(Rect2(rect.position+Vector2(7,8),rect.size),BLACK,3)
	_shape(rect.grow(5),INK,3)
	_shape(rect,PAPER,3)
	draw_rect(rect.grow(-9),WOOD,false,2,true)
	for x in [-95,95]:
		draw_circle(Vector2(x,-115),8,INK,true,-1,true)
		draw_circle(Vector2(x,-115),4,GOLD,true,-1,true)
	_shape(Rect2(-82,-145,164,44),RED)
	_text("动作训练  %02d" % (i+1), Vector2(0,-124),21,PAPER)
	_text(rule.title,Vector2(0,-66),37,INK)
	for x in range(-126,126,14): draw_line(Vector2(x,-35),Vector2(x+8,-35),WOOD,2,true)
	if active:
		_text("%d%%" % floori(session.score),Vector2(-43,5),50,RED)
		_text("/ %d%%" % rule.threshold,Vector2(73,9),25,BLUE)
		draw_rect(Rect2(-120,44,240,10),INK,true,-1,true)
		StageBrush.animated_rect(self,Rect2(-119,45,238*session.progress,8),GOLD)
		var tip := session.reason
		if tip.is_empty(): tip = "稳住…" if session.progress<1 else "最佳 %d%%" % floori(session.records.get(rule.id,session.score))
		_text(tip,Vector2(0,84),20,INK)
	else:
		_text("目标 %d%%" % rule.threshold,Vector2(0,9),32,BLUE)
		_text(rule.hint,Vector2(0,80),20,INK)
	if active:
		var tab := mirror_rect()
		var hot := tab.has_point(get_local_mouse_position()+position)
		draw_set_transform(Vector2(-position.x,0))
		var r := tab.grow(-3)
		if input.command=="mirror_board": r.position.y += 3
		_shape(r.grow(3),INK,5)
		_shape(r,RED if hot else GOLD,5)
		_text("还原纸板" if session.mirrored(i) else "镜像纸板",r.get_center(),25,PAPER if hot else INK)
	if session.records.has(rule.id):
		var bump := stamp if stamped==i else 0.0
		draw_set_transform(origin+Vector2(105,-97),-0.23,Vector2.ONE*(1+maxf(0,bump-0.48)*3))
		draw_circle(Vector2.ZERO,34,PAPER,true,-1,true)
		draw_circle(Vector2.ZERO,32,RED,false,5,true)
		_text("过",Vector2.ZERO,38,RED)
