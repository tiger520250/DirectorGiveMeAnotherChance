extends RefCounted
## 单个演员的连续动作与保持计时；共享动作资源永远不写入玩家状态。
signal completed(event: Dictionary)
const Sample = preload("res://actions/pose_sample.gd")
const Eval = preload("res://actions/evaluator.gd")
const BOARDS := [preload("res://actions/wings.tres"),preload("res://actions/knight.tres"),preload("res://actions/side.tres"),preload("res://actions/invert.tres"),preload("res://actions/split.tres"),preload("res://actions/solo.tres"),
	preload("res://actions/arc.tres"),preload("res://actions/fan.tres"),preload("res://actions/salute.tres"),preload("res://actions/diagonal.tres"),
	preload("res://actions/victory.tres"),preload("res://actions/bell.tres")]
const BASICS := [&"raise",&"stride",&"kneel",&"bow"]
const FIRST := -620.0
const GAP := 820.0
static var LEFT := FIRST - (BOARDS.size()-1)*GAP - 752.0
var actor: StringName
var session := 0
var station := -1
var score := 0.0
var matched_flip := false
# 显示方向由玩家逐板选择，不随得分较高的一侧变化。
var _mirrored := {}

func mirrored(index: int) -> bool:
	return index>=0 and _mirrored.has(BOARDS[index].id)

func toggle_mirror() -> void:
	if station<0: return
	var id: StringName = BOARDS[station].id
	if mirrored(station): _mirrored.erase(id)
	else: _mirrored[id] = true

var reason := ""
var progress := 0.0
var records := {}
var _save_path := ""

func load_records(path: String) -> void:
	_save_path = path
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path)!=OK: return
	for rule in BOARDS:
		var key := "%s_v%d" % [rule.id,rule.version]
		var best = config.get_value(actor,key,0.0)
		if (best is float or best is int) and best>=rule.threshold and best<=100: records[rule.id] = best

func _record(id: StringName, version: int) -> void:
	if score <= records.get(id,0.0): return
	records[id] = score
	if _save_path.is_empty(): return
	var config := ConfigFile.new()
	if FileAccess.file_exists(_save_path) and config.load(_save_path)!=OK: return
	config.set_value(actor,"%s_v%d" % [id,version],score)
	if config.save(_save_path)!=OK: push_warning("未能保存训练成绩")

var _attempt := 0
var _timers := {}
var _bowing := false
var _side := -1
var _direction := 0
var _start := 0.0

func _init(who: StringName = &"lead") -> void:
	actor = who

static func center(index: int) -> float:
	return FIRST - GAP*index

static func nearest(x: float) -> int:
	return clampi(roundi((FIRST-x)/GAP),0,BOARDS.size()-1)

func reset() -> void:
	session += 1
	clear()

func clear() -> void:
	station = -1
	_timers.clear()
	_side = -1
	_bowing = false
	progress = 0
	matched_flip = false
	score = 0
	reason = ""

func _hold(id: StringName, valid: bool, dt: float, duration: float) -> float:
	if not valid:
		_timers.erase(id)
		return 0
	var previous: float = _timers.get(id,0.0)
	var elapsed := minf(previous+dt,duration)
	_timers[id] = elapsed
	if previous < duration and elapsed >= duration: _finish(id)
	return elapsed / duration

func _finish(id: StringName) -> void:
	_attempt += 1
	var version := 1
	if station >= 0:
		version = BOARDS[station].version
		_record(id,version)
	completed.emit({"actor":actor,"session":session,"station":station,"action":id,"version":version,"attempt":_attempt,"score":score if station>=0 else 100.0,"tick":Engine.get_physics_frames()})

func landed(i: int, old: Vector2, foot: Vector2, other_x: float, supported: bool) -> void:
	if not supported or station>=0: return
	var direction := signi(roundi(foot.x-old.x))
	if i != _side and _side != -1 and direction == _direction and absf((foot.x+other_x)/2.0-_start)>40:
		_finish(&"stride")
	_start = (old.x+other_x)/2.0
	_side = i
	_direction = direction

func observe(s: Sample, dt: float, training: bool, dragging := false) -> void:
	if s.actor != actor: return
	if training:
		_train(s,dt,dragging)
		return
	if station >= 0 or s.falling: clear()
	if s.falling: return
	var p := s.points
	_hold(&"raise",not s.busy and minf(p[0].y,p[1].y)<p[8].y-52 and s.tilt<0.55,dt,0.5)
	_hold(&"kneel",not s.busy and s.knee_ok,dt,0.5)
	if not s.planted.has(false) and s.drop<64:
		if s.tilt >= deg_to_rad(30): _bowing = true
		if _bowing and s.tilt<0.17 and not s.busy:
			_finish(&"bow")
			_bowing = false
	else: _bowing = false

func _train(s: Sample, dt: float, dragging: bool) -> void:
	var x := s.points[10].x
	if not dragging:
		if station>=0 and absf(x-center(station))>380: clear()
		var next := nearest(x)
		if station<0 and absf(x-center(next))<=300: station = next
	if station<0: return
	var rule = BOARDS[station]
	var result := Eval.evaluate(s,rule)
	if matched_flip != result.flip and progress<1: _timers.erase(rule.id)
	matched_flip = result.flip
	score = result.score
	reason = result.reason
	if absf(x-center(station))>380: reason = "回到剪影前"
	var valid: bool = not dragging and reason.is_empty() and score>=rule.threshold
	progress = _hold(rule.id,valid,dt,rule.seconds)
