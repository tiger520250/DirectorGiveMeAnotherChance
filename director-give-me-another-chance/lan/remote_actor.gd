extends RefCounted
## 远端只画姿态，不再跑一次物理。位置使用舞台坐标，绝不传摄像机。
const Actor = preload("res://actors/actor.tscn")
var rig: Node2D
var bones: Array = []
var target := PackedFloat32Array()
var age := 0.0
var label := ""
var origin := Vector2.ZERO

static func parts(person) -> Array:
	var result := [person,person.pelvis,person.chest,person.neck]
	for limb in person.arms+person.legs: result.append_array([limb,limb.middle,limb.tip])
	return result

static func capture(person, offset: Vector2) -> PackedFloat32Array:
	var sample := PackedFloat32Array()
	for part in parts(person):
		var pt: Vector2 = part.position
		if part==person: pt+=offset
		sample.append_array(PackedFloat32Array([pt.x,pt.y,part.rotation]))
	var f = person.expression
	for i in 2:
		sample.append_array(PackedFloat32Array([f.upper[i],f.lower[i],f.gaze[i].x,f.gaze[i].y,f.brows[i].x,f.brows[i].y,f.corners[i].x,f.corners[i].y]))
	sample.append_array(PackedFloat32Array([f.jaw,f.lip_mid.x,f.lip_mid.y]))
	return sample

func _init(stage) -> void:
	rig = Actor.instantiate()
	stage.add_child(rig)
	stage.move_child(rig,stage.body.get_index())
	bones = parts(rig)
	rig.hide()

static func valid_pose(sample: PackedFloat32Array) -> bool:
	if sample.size()!=67: return false
	for n in sample:
		if not is_finite(n) or absf(n)>16000: return false
	return true

static func apply_pose(person, sample: PackedFloat32Array) -> void:
	var joints := parts(person)
	for i in joints.size():
		joints[i].position=Vector2(sample[i*3],sample[i*3+1])
		joints[i].rotation=sample[i*3+2]
	_expression(person,sample)

static func _expression(person, sample: PackedFloat32Array) -> void:
	var f = person.expression
	for i in 2:
		var j := 48+8*i
		f.upper[i]=clampf(sample[j],0,1)
		f.lower[i]=clampf(sample[j+1],f.upper[i],1)
		f.gaze[i]=Vector2(sample[j+2],sample[j+3]).limit_length(1)
		f.brows[i]=Vector2(sample[j+4],sample[j+5]).clamp(-Vector2.ONE,Vector2.ONE)
		f.corners[i]=Vector2(sample[j+6],sample[j+7]).clamp(-Vector2.ONE,Vector2.ONE)
	f.jaw=clampf(sample[64],0,1)
	f.lip_mid=Vector2(sample[65],sample[66]).clamp(-Vector2.ONE,Vector2.ONE)
	f.changed.emit()

func receive(stage, sample: PackedFloat32Array, costume: int, nickname: String) -> void:
	if costume not in [0,1] or not valid_pose(sample): return
	if rig.skin!=stage.SKINS[costume]: rig.skin=stage.SKINS[costume]
	if label!=nickname: age = 0
	label=nickname
	var first := target.is_empty()
	target=sample
	_expression(rig,sample)
	if first: advance(stage,1.0)

func advance(stage, dt: float) -> void:
	if target.is_empty(): return
	age+=dt
	var k := 1.0-exp(-26*dt)
	var goal := Vector2(target[0],target[1])
	if origin.distance_to(goal)>500: k=1.0
	origin=origin.lerp(goal,k)
	rig.position=origin-Vector2(stage.scroll,0)
	rig.rotation=lerp_angle(rig.rotation,target[2],k)
	for i in range(1,bones.size()):
		var part: Node2D=bones[i]
		part.position=part.position.lerp(Vector2(target[3*i],target[3*i+1]),k)
		part.rotation=lerp_angle(part.rotation,target[3*i+2],k)
	rig.visible=rig.position.x>-200 and rig.position.x<1800
	rig.modulate.a=lerpf(0.46,1.0,smoothstep(40,195,rig.position.distance_to(stage.body.rig.position+stage.body.position)))
