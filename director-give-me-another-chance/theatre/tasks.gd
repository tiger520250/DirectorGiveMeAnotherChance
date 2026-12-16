extends Node
## 排练单只负责 UI 顺序和勾选，判定、计时、连续动作归演员自己的会话。
signal completed(index: int)
const Session = preload("res://actions/session.gd")
const Body = preload("res://theatre/body.gd")
const LABELS := ["举手示意", "交替迈两步", "单膝跪地", "鞠躬谢幕"]
const HINTS := ["拖一只手过头顶，松开，别急着放下。", "横拖脚掌或膝盖迈步，再换另一条腿跟上。", "按住一边膝盖往地上压，另一只脚踩稳。", "横拖胸口弯腰，再往回拖，站直谢幕。"]
var done := [false,false,false,false]
var enabled := true
var actions := Session.new()
var body: Body

func bind(person: Node2D) -> void:
	body = person
	body.landed.connect(_on_landed)
	body.stumbled.connect(clear_streak)
	actions.completed.connect(_mark)

func clear_streak() -> void:
	actions.clear()

func reset() -> void:
	done.fill(false)
	actions.reset()

func _mark(event: Dictionary) -> void:
	var index := Session.BASICS.find(event.action)
	if enabled and index >= 0 and not done[index]:
		done[index] = true
		completed.emit(index)

func _on_landed(i: int, old: Vector2, foot: Vector2) -> void:
	if enabled: actions.landed(i,old,foot,body.feet[1-i].x,body.planted(1-i) and not body.fallen)

func _physics_process(dt: float) -> void:
	get_parent()._observe_actions(dt)

func observe(dt: float, training := false, dragging := false) -> void:
	if enabled or training:
		actions.observe(Session.Sample.new(body,actions.actor),dt,training,dragging)
