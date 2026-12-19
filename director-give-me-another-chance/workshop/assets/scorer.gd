extends RefCounted
## matched 是本拍命中。调用方按演员和条件分别累计 seconds，缺拍清零。
const Catalog = preload("res://workshop/assets/catalog.gd")
const Body = preload("res://theatre/body.gd")
const Eval = preload("res://actions/evaluator.gd")
const Sample = preload("res://actions/pose_sample.gd")
const Face = preload("res://actions/face_rule.gd")
const OPS := {"above":"高于","below":"低于","left":"在左","right":"在右","near":"靠近","far":"远离"}

# 旧版连续动作不能从单帧反推。随演员生灭，不写训练记录，不共享保持进度。
class Motion extends Node:
	var session := Catalog.Session.new(&"workshop")
	var hits := {}
	var last := -1
	func _ready() -> void:
		var body: Body = get_parent()
		body.landed.connect(_landed)
		body.pose_reset.connect(reset)
		body.stumbled.connect(reset)
		session.completed.connect(func(e): hits[str(e.action)] = Engine.get_physics_frames())
	func reset() -> void:
		hits.clear()
		session.reset()
	func _landed(i: int, old: Vector2, foot: Vector2) -> void:
		var body: Body = get_parent()
		session.landed(i,old,foot,body.feet[1-i].x,body.planted(1-i) and not body.fallen)
	func _physics_process(dt: float) -> void:
		if last == Engine.get_physics_frames(): return
		last = Engine.get_physics_frames()
		session.observe(Sample.new(get_parent(),session.actor),dt,false)

static func watch(body: Body) -> Motion:
	var observer := body.get_node_or_null("WorkshopMotion") as Motion
	if not observer:
		observer = Motion.new()
		observer.name = "WorkshopMotion"
		body.add_child(observer)
	return observer

static func _number(v, lo: float, hi: float) -> bool:
	return (v is float or v is int) and v >= lo and v <= hi

static func _index(v, n: int) -> bool:
	return _number(v,0,n-1) and int(v)==v

static func _points(v, n: int, bound: float) -> bool:
	if not v is Array or v.size() != n: return false
	for pair in v:
		if not pair is Array or pair.size()!=2: return false
		for x in pair:
			if not _number(x,-bound,bound): return false
	return true

static func validate(kind: String, d: Dictionary) -> String:
	if not _number(d.get("seconds"),0,600) or not _number(d.get("threshold"),0,100): return "检查分数和保持时间"
	if not d.get("mirror") is bool: return "镜像设置无效"
	if kind == "face":
		var f = d.get("face")
		if not f is Dictionary or not _number(f.get("jaw"),0,1): return "缺少表情参考"
		for k in ["brows","pupils","lids","mouth"]:
			if not _points(f.get(k),3 if k=="mouth" else 2,1): return "五官位置无效"
		for lid in f.lids:
			if lid[0]<0 or lid[0]>lid[1]: return "眼皮位置无效"
		if d.has("mood") and d.mood not in Catalog.Legacy.MOODS: return "未知情绪"
		if not d.get("parts") is Array or d.parts.is_empty() or d.parts.size()>12: return "至少选择一个部位"
		for i in d.parts:
			if not _index(i,12) or d.parts.count(i)>1: return "表情部位无效"
		return ""
	if kind != "action" or not _points(d.get("points"),15,4096): return "缺少动作参考"
	if d.has("ends"):
		if not d.ends is Array or d.ends.size()!=4: return "缺少腕踝角度"
		for angle in d.ends:
			if not _number(angle,-TAU,TAU): return "腕踝角度无效"
	var knee=d.get("kneeling",-1)
	if not _number(knee,-1,1) or int(knee)!=knee: return "跪姿支点无效"
	if not d.get("weights") is Array or d.weights.size()!=15: return "关节权重无效"
	var weighted := false
	for w in d.weights:
		if not _number(w,0,100): return "关节权重无效"
		if w>0: weighted = true
	for key in ["stable","upright","kneel"]:
		if not d.get(key,false) is bool: return "支撑设置无效"
	for key in ["allowed","required"]:
		if not d.get(key) is Array or d[key].size()>Catalog.CONTACTS.size(): return "接触设置无效"
		for i in d[key]:
			if not _index(i,11) or int(i) not in Catalog.CONTACTS: return "接触点无效"
	for i in d.required:
		if i not in d.allowed: return "同一部位不能既离地又着地"
	if d.get("stable",false) and d.allowed.is_empty(): return "稳定支撑至少需要一个接触点"
	if not d.get("relations") is Array or d.relations.size()>16: return "空间关系无效"
	for r in d.relations:
		if not r is Dictionary or not _index(r.get("a"),15) or not _index(r.get("b"),15) or r.a==r.b: return "请选择两个不同关节"
		if not r.get("op") in OPS or not _number(r.get("gap"),0,1024): return "间距无效"
	if d.has("training") and (not d.training is String or not Catalog.board(d.training)): return "未知训练动作"
	if d.has("event") and (d.event not in ["stride","bow"] or d.seconds!=0): return "连续动作在完成时触发"
	if not weighted and d.relations.is_empty() and d.required.is_empty() and d.allowed.size()==Catalog.CONTACTS.size() and not d.get("kneel",false) and not d.has("event") and not d.has("training"): return "请选择关节或添加判定关系"
	return ""

static func _result(score: float, reason: String, seconds: float, flip := false) -> Dictionary:
	return {"score":clampf(score,0,100),"matched":reason.is_empty(),"reason":reason,"seconds":seconds,"flip":flip}

static func evaluate(asset: Dictionary, body, rest_jaw:float=-1.0) -> Dictionary:
	if not is_instance_valid(body) or not body is Body or not body.is_node_ready(): return _result(0,"等待演员入场",0)
	var d := Catalog.expand(asset)
	var issue := validate(asset.get("kind","") if asset.get("kind") is String else "",d)
	if issue != "": return _result(0,issue,0)
	var is_face: bool = asset.kind == "face"
	if d.has("event") and not is_face:
		var observer := watch(body)
		observer._physics_process(0)
		var ok: bool = observer.hits.get(d.event,-1) == Engine.get_physics_frames()
		return _result(100 if ok else 0,"" if ok else Catalog.Legacy.MOVES[d.event],0)
	var sample: Sample = null if is_face else Sample.new(body,&"workshop")
	if d.has("training") and not is_face and d.mirror and d.get("stable",false) and d.relations.is_empty() and not d.get("kneel",false) and not d.get("upright",false):
		var training = Catalog.board(d.training)
		if d.allowed == training.allowed and d.required == training.required and d.threshold==training.threshold and Catalog.unpack(d.points)==training.points:
			var raw := Eval.evaluate(sample,training)
			var reason: String = raw.reason
			if raw.score<d.threshold and reason=="": reason = "调整姿势"
			return _result(raw.score,reason,d.seconds,raw.flip)
	var best := {}
	var pose=body.rig.expression
	if is_face and rest_jaw>=0:
		# 不改正在绘制的嘴，只在判定副本中去掉发音动作。
		var rest=Catalog.Pose.new()
		rest.upper=pose.upper.duplicate()
		rest.lower=pose.lower.duplicate()
		rest.gaze=pose.gaze.duplicate()
		rest.brows=pose.brows.duplicate()
		rest.corners=pose.corners.duplicate()
		rest.lip_mid=pose.lip_mid
		rest.jaw=rest_jaw
		pose=rest
	for flip in [false,true] if d.mirror else [false]:
		var res := _face(d,pose,flip) if is_face else _action(d,sample,flip)
		if best.is_empty() or (res.matched and not best.matched) or (res.matched==best.matched and res.score>best.score): best = res
	return best

static func _face(d: Dictionary, pose, flip: bool) -> Dictionary:
	if d.has("mood"):
		var ok: bool = pose.matches_expression(d.mood)
		return _result(100 if ok else 0,"" if ok else "试试"+d.mood,d.seconds)
	var rule := Catalog.face_rule(d.face,flip)
	rule.threshold = d.threshold
	var raw := rule.evaluate(pose)
	if d.parts.size() == Face.NAMES.size(): return _result(raw.score,raw.reason,d.seconds,flip)
	# 仅用启用笔画的误差重新归一化。闭眼时原判定不计瞳孔。
	var worst := 0.0
	var total := 0.0
	var count := 0
	var hint := ""
	for part in d.parts:
		var i := int(Catalog.FACE_PAIRS[int(part)]) if flip else int(part)
		if not raw.errors.has(i): continue
		var e: float = raw.errors[i]
		count += 1
		total += minf(e,1)
		if e>worst:
			worst = e
			hint = "调整"+Face.NAMES[i]
	if not count: return _result(0,"闭眼时无法比较瞳孔",d.seconds,flip)
	var score := roundi(100*(1-0.68*total/count-0.32*minf(1,worst)))
	return _result(score,hint if score<d.threshold else "",d.seconds,flip)

static func _slot(i: int, flip: bool) -> int:
	return Eval.PAIRS[i] if flip else i

static func _gate(d: Dictionary, s: Sample, flip: bool) -> String:
	if s.falling: return "先稳住身体"
	if s.busy: return "松手，保持姿势"
	if d.get("stable",false) and not s.stable: return "重心移向支撑点"
	if d.get("upright",false) and s.tilt>=0.55: return "挺直上身"
	if d.get("kneel",false) and (not s.knee_ok or s.knee!=int(flip)): return "单膝落地，另一脚踩稳"
	for i in d.required:
		var j := _slot(i,flip)
		if not s.contacts.has(j): return Catalog.JOINTS[j]+"着地"
	for i in s.contacts:
		if _slot(i,flip) not in d.allowed: return "抬起"+Catalog.JOINTS[i]
	for r in d.relations:
		var a := _slot(r.a,flip)
		var b := _slot(r.b,flip)
		var diff := s.points[a]-s.points[b]
		var op: String = r.op
		if flip and op in ["left","right"]: op = "right" if op=="left" else "left"
		var distance: float = {"above":-diff.y,"below":diff.y,"left":-diff.x,"right":diff.x,"near":-diff.length(),"far":diff.length()}[op]
		if distance <= (-r.gap if op=="near" else r.gap): return "%s %s %s · %d" % [Catalog.JOINTS[a],OPS[op],Catalog.JOINTS[b],r.gap]
	return ""

static func _action(d: Dictionary, s: Sample, flip: bool) -> Dictionary:
	var ref := Catalog.unpack(d.points)
	if flip: ref = Eval.mirror(ref)
	var reason := _gate(d,s,flip)
	var score := 100.0
	var hint := "调整关节位置"
	if d.has("training"):
		var rule = Catalog.board(d.training).duplicate()
		rule.required.assign(d.required)
		rule.allowed.assign(d.allowed)
		if reason=="": reason = Eval._support(s,rule,flip)
		if s.loaded: reason = "先放下道具"
		elif not s.flat: reason = "回到平地上"
		elif not s.clear: reason = "头、胸和胯离地"
		score = Eval._geometry(s.points,ref)
		hint = rule.hint
	else:
		var sum := 0.0
		var total := 0.0
		var worst := 0.0
		for i in 15:
			var w: float = d.weights[_slot(i,flip)]
			if w<=0: continue
			var error := w*joint_error(s.points,ref,i)
			total += w
			sum += error
			if error>worst:
				worst = error
				hint = "调整"+Catalog.JOINTS[i]
		if total>0: score = 100*(1-sum/total)
		elif reason!="": score = 0
	if reason=="" and score<d.threshold: reason = hint if hint!="" else "调整姿势"
	return _result(score,reason,d.seconds,flip)

# 与排练台共用同一容差。胯只比高度，其余关节以胯为原点。
static func joint_error(points: PackedVector2Array, ref: PackedVector2Array, i: int) -> float:
	var delta := (points[i]-points[10])-(ref[i]-ref[10])
	if i==10: delta.y = points[i].y-ref[i].y
	return clampf((delta.length()/480.0-0.04)/0.26,0,1)
