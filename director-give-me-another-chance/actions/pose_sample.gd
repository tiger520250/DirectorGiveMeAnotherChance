extends RefCounted
## 只在这里接触演员节点。所有点都在舞台坐标系，屏幕滚动不影响取样。
const Body = preload("res://theatre/body.gd")
var actor: StringName
var tick: int
var points: PackedVector2Array
var contacts: Dictionary
var planted: Array[bool]
var knee: int
var knee_ok := false
var tilt: float
var drop: float
var busy: bool
var falling: bool
var stable: bool
var loaded: bool
var flat := true
var clear := true

func _init(body: Body, who: StringName) -> void:
	actor = who
	tick = Engine.get_physics_frames()
	points = PackedVector2Array(body.controls)
	for limb in body.arms + body.legs: points.append(body.to_local(limb.global_position))
	contacts = body.contacts.duplicate()
	planted = [body.planted(0),body.planted(1)]
	knee = body.kneeling
	if knee >= 0:
		var k := points[4+knee]
		var other := points[5-knee]
		knee_ok = planted[1-knee] and absf(k.y + Body.KNEE_RADIUS - body.surface_y(k.x)) < 9 and other.y < body.surface_y(other.x)-46
	tilt = absf(body.chest.rotation)
	drop = body.drop
	busy = body.held != -1
	falling = body.fallen or body.fall > 0
	loaded = body.carrying.has(true) or body.load_weight > 0
	stable = not contacts.is_empty() and body.danger < 0.1 and body.mass_center.x >= body.support_span.x and body.mass_center.x <= body.support_span.y
	for point in contacts.values():
		if absf(point.y - 688) > 0.5: flat = false
	for part in [8,9,10]:
		var p := points[part]
		var bottom: float = p.y + [55,43,36][part-8]
		if bottom >= body.surface_y(p.x,bottom)-0.5: clear = false
