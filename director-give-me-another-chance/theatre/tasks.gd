extends Node
## 排练记录只观察求解后的姿势和着地事件，不写回身体。
signal completed(index: int)
const LABELS := ["举手示意", "交替迈两步", "单膝跪地", "鞠躬谢幕"]
const HINTS := ["拖一只手过头顶，松开，别急着放下。", "横拖脚掌或膝盖迈步，再换另一条腿跟上。", "按住一边膝盖往地上压，另一只脚踩稳。", "横拖胸口弯腰，再往回拖，站直谢幕。"]
var done := [false, false, false, false]
var enabled := true
var raised := 0.0
var kneel_time := 0.0
var bowing := false
var last_side := -1
var last_dir := 0
var start_x := 0.0
const Body = preload("res://theatre/body.gd")
var body: Body


func bind(person: Node2D) -> void:
	body = person
	body.landed.connect(_on_landed)
	body.stumbled.connect(clear_streak)


func clear_streak() -> void:
	raised = 0
	kneel_time = 0
	bowing = false
	last_side = -1


func reset() -> void:
	done.fill(false)
	clear_streak()


func _check(i: int) -> void:
	if not done[i]:
		done[i] = true
		completed.emit(i)


func _on_landed(i: int, old: Vector2, foot: Vector2) -> void:
	if not enabled or not body.planted(1-i) or body.fallen:
		return
	var direction := signi(roundi(foot.x-old.x))
	var midpoint := (foot.x + body.feet[1-i].x) / 2.0
	if i != last_side and last_side != -1 and direction == last_dir and absf(midpoint-start_x) > 40:
		_check(1)
	start_x = (old.x + body.feet[1-i].x) / 2.0
	last_side = i
	last_dir = direction


func observe(dt: float) -> void:
	if body.fallen or body.fall > 0:
		return
	var p := body.controls
	var up := minf(p[0].y, p[1].y) < p[8].y - 52 and absf(body.chest.rotation) < 0.55
	raised = raised + dt if up and body.held == -1 else 0.0
	if raised >= 0.5:
		_check(0)
	var k := body.kneeling
	var supported := k >= 0 and body.planted(1-k) and body.held == -1
	if supported:
		var knee := p[4+k]
		supported = absf(knee.y + Body.KNEE_RADIUS - body.surface_y(knee.x)) < 9 and p[5-k].y < body.surface_y(p[5-k].x)-46
	kneel_time = kneel_time + dt if supported else 0.0
	if kneel_time >= 0.5:
		_check(2)
	if body.planted(0) and body.planted(1) and body.drop < 64:
		if absf(body.chest.rotation) >= deg_to_rad(30):
			bowing = true
		if bowing and absf(body.chest.rotation) < 0.17 and body.held == -1:
			_check(3)
	else:
		bowing = false
