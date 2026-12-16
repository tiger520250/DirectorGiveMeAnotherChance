extends RefCounted
## 一份实体场景 + 一份远端只读状态。影子只进入绘制器，不进入碰撞/抓取列表。
## 关卡以稳定 ID 注册开合进度，道具以节点名注册位置、转角与持有部位。
var gates := {}
var props := {}
var remote_gates := {}
var remote_props := {}
var shadows := {}
var previous := -1

func register_gate(id:String) -> void:
	gates[id]=0.0
	remote_gates[id]=0.0

func register_prop(item:Node2D) -> void:
	var id:=str(item.name)
	props[id]=item
	remote_props[id]=_pose(item)
	shadows[id]=remote_props[id].duplicate()

func _pose(item) -> Array:
	return [item.position,item.rotation,-1 if item.grips.is_empty() else item.grips[0]]

func capture() -> Array:
	var poses:={}
	for id in props: poses[id]=_pose(props[id])
	return [gates.duplicate(),poses]

func receive(serial:int,data:Variant) -> bool:
	if serial<=previous or not data is Array or data.size()!=2 or not data[0] is Dictionary or not data[1] is Dictionary: return false
	for id in gates:
		var v=data[0].get(id)
		if not v is float or not is_finite(v) or v<0 or v>1: return false
	for id in props:
		var p=data[1].get(id)
		if not p is Array or p.size()!=3 or not p[0] is Vector2 or not p[0].is_finite() or p[0].length()>16000: return false
		if not p[1] is float or not is_finite(p[1]) or not p[2] is int or p[2]<-1 or p[2]>10: return false
	previous=serial
	for id in gates: remote_gates[id]=data[0][id]
	for id in props: remote_props[id]=data[1][id]
	return true

func advance(dt:float) -> void:
	var k:=1-exp(-26*dt)
	for id in props:
		var a:Array=shadows[id]
		var b:Array=remote_props[id]
		a[0]=a[0].lerp(b[0],k)
		a[1]=lerp_angle(a[1],b[1],k)
		a[2]=b[2]

func differs(id:String) -> bool:
	if gates.has(id): return not is_equal_approx(gates[id],remote_gates[id])
	var p:=_pose(props[id])
	var other:Array=shadows[id]
	return p[0].distance_to(other[0])>3 or absf(angle_difference(p[1],other[1]))>0.04 or p[2]!=other[2]
