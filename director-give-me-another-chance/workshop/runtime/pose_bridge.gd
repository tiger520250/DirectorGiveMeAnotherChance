@tool
extends RefCounted
## Reconstitute targets in the performer's own space, then let its usual IK,
## support and balance rules take over. Nothing here runs per frame.
const Catalog = preload("res://workshop/assets/catalog.gd")
const Body = preload("res://theatre/body.gd")
const Scorer = preload("res://workshop/assets/scorer.gd")

static func pole(base: Vector2, tip: Vector2, joint: Vector2, fallback: float) -> float:
	var area := (tip-base).cross(joint-base)
	return signf(area) if absf(area)>1.0 else fallback

# 部分早期纸板保存的是脚踝，其余纸板和演员录制保存的是鞋掌中心。
# 只转换未改过的原版站姿，原始评分板及录制数据保持原样。
static func playback_pose(data:Dictionary) -> Dictionary:
	if not data.has("training") or data.has("ends"): return data
	var board=Catalog.board(data.training)
	if not board or Catalog.unpack(data.points)!=board.points: return data
	var out:=data.duplicate(true)
	for i in 2:
		var foot:=Body.FOOT+i
		if foot in board.required and is_equal_approx(board.points[foot].y,688.0-Body.SOLE):
			out.points[foot]=[board.points[foot].x+12*(2*i-1),board.points[foot].y+12]
		if Body.KNEE+i in board.required: out.kneeling=i
	return out

static func apply(body: Body, data: Dictionary, x: float) -> String:
	var issue := Scorer.validate("action",data)
	if issue!="": return issue
	data=playback_pose(data)
	var p := Catalog.unpack(data.points)
	var shift := x-p[Body.HIP].x
	for i in p.size(): p[i].x+=shift
	var hips:=p[Body.HIP]
	var angle:=Vector2.UP.angle_to(p[Body.CHEST]-hips)
	var rotations: Array=data.get("ends",[0.0,0.0,0.0,0.0])
	body._release_poses()
	body._step_time=0.0
	body.rig.position=hips
	body._pose_hips=hips
	body._pose_angle=angle
	body._free_pose=true
	body._roll=angle
	body.lean=angle
	body.chest.rotation=angle
	body.chest.position.y=0.0
	body.nod=wrapf(Vector2.UP.angle_to(p[Body.HEAD]-body._local(body.neck))-angle,-PI,PI)+0.09*angle
	body.kneeling=-1
	for i in 2:
		var side:=2*i-1
		body.arms[i].set_end_angle(rotations[i])
		body._shoe_roll[i]=rotations[2+i]
		var ankle:=p[Body.FOOT+i]-Vector2(12*side,12).rotated(rotations[2+i])
		var floor_y:=body.surface_y(ankle.x,ankle.y+body.shoe_depth(i))
		ankle.y=minf(ankle.y,floor_y-body.shoe_depth(i))
		body.feet[i]=ankle
		var shoulder:=body._local(body.arms[i])
		body.hands[i]=(p[i]-shoulder).rotated(-angle)
		body.elbow_sign[i]=pole(shoulder,p[i],p[Body.ELBOW+i],body.elbow_sign[i])
		body._knee_side[i]=pole(body._local(body.legs[i]),ankle,p[Body.KNEE+i],body._knee_side[i])
		body.pinned[i]=false
		if p[i].y+Body.HAND_RADIUS>=body.surface_y(p[i].x,p[i].y+Body.HAND_RADIUS)-0.5 and not body.carrying[i]:
			body.pinned[i]=true
			body.braces[i]=p[i]
		if data.get("kneeling",-1)==i or (data.get("kneel",false) and p[Body.KNEE+i].y>650): body.kneeling=i
	body._limbs(1.0)
	body._read_contacts()
	if data.has("training") and not data.has("ends"): center_support(body,data)
	return ""

# 以真实身体的配重为准，单脚训练板的鞋跟可能落在平衡区外。
static func center_support(body:Body,target:Dictionary) -> void:
	if not target.has("training") or target.required.size()!=1 or body.carrying.has(true): return
	var part:=int(target.required[0])
	if part not in [Body.FOOT,Body.FOOT+1] or not body.contacts.has(part): return
	var index:=part-Body.FOOT
	body._weigh_pose()
	var ankle:Vector2=body.feet[index]
	var dx:=clampf(body.mass_center.x-ankle.x,-24.0,24.0)
	if absf(dx)<1.0: return
	if absf(body.surface_y(ankle.x+dx)-body.surface_y(ankle.x))>0.5: return
	var hip:=body._local(body.legs[index])
	var reach:float=body.rig.THIGH+body.rig.SHIN-1.5
	var sideways:=ankle.x+dx-hip.x
	var drop:=maxf(0.0,ankle.y-hip.y-sqrt(maxf(0.0,reach*reach-sideways*sideways)))
	if drop>12.0: return
	body.rig.position.y+=drop
	body._pose_hips=body.rig.position
	body.feet[index].x+=dx
	body._limbs(1.0)
	body._read_contacts()
	body._weigh_pose()
