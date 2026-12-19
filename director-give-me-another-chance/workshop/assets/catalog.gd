extends RefCounted
## 只交换 JSON 数据。动作 x 相对胯，y 沿用训练板的舞台坐标。
const Session = preload("res://actions/session.gd")
const Sample = preload("res://actions/pose_sample.gd")
const Face = preload("res://actions/face_rule.gd")
const Pose = preload("res://actors/face_pose.gd")
const Smile = preload("res://actions/smile.tres")
const Legacy = preload("res://plays/workshop/story.gd")
const JOINTS := ["右手","左手","右脚","左脚","右膝","左膝","右肘","左肘","头","胸","胯","右肩","左肩","右腿根","左腿根"]
const CONTACTS := [0,1,2,3,4,5,6,7,10]
const FACE_PAIRS := [1,0,3,2,5,4,7,6,8,9,11,10]

static func names(kind: String) -> Dictionary:
	var out := {}
	if kind == "action":
		out = Legacy.MOVES.duplicate()
		for rule in Session.BOARDS: out[str(rule.id)] = rule.title
	else:
		out["smile"] = "微笑 · 仿脸"
		for mood in Legacy.MOODS: out[mood] = mood
	return out

static func board(key: String):
	for rule in Session.BOARDS:
		if str(rule.id) == key: return rule
	return null

static func pack(points, x := 0.0) -> Array:
	var out := []
	for p in points: out.append([p.x-x, p.y])
	return out

static func unpack(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pair in points: out.append(Vector2(pair[0],pair[1]))
	return out

static func face_data(p: Pose) -> Dictionary:
	return {"brows":pack(p.brows), "pupils":pack(p.gaze), "jaw":p.jaw,
		"lids":[[p.upper[0],p.lower[0]],[p.upper[1],p.lower[1]]],
		"mouth":pack([p.corners[0],p.lip_mid,p.corners[1]])}

static func face_rule(ref: Dictionary, flip := false) -> Face:
	var rule := Face.new()
	rule.jaw = ref.jaw
	rule.brows = unpack(ref.brows)
	rule.pupils = unpack(ref.pupils)
	rule.lids = unpack(ref.lids)
	rule.mouth = unpack(ref.mouth)
	if flip:
		rule.lids.reverse()
		rule.mouth.reverse()
		# 嘴角的 x 本身就是向外的距离。
		rule.mouth[1].x *= -1
		for i in 2:
			rule.brows[i] = Vector2(-ref.brows[1-i][0],ref.brows[1-i][1])
			rule.pupils[i] = Vector2(-ref.pupils[1-i][0],ref.pupils[1-i][1])
	return rule

static func _example(key: String) -> Pose:
	var p := Pose.new()
	if key in ["smile","微笑","大笑","得意","俏皮眨眼","坏笑"]: p = Smile.target()
	if key in ["闭目养神","委屈","打哈欠","眨眼","俏皮眨眼"]:
		p.upper[0] = p.lower[0]
		if key not in ["眨眼","俏皮眨眼"]: p.upper[1] = p.lower[1]
	if key in ["生气","坏笑"]: p.brows = [Vector2(0.8,0),Vector2(-0.8,0)]
	if key in ["惊恐","委屈","难过"]:
		p.lip_mid.y = -0.8
		p.brows = [Vector2(-0.6,0),Vector2(0.6,0)]
	if key in ["大笑","打哈欠","惊讶","惊恐"]: p.jaw = 0.9
	if key == "得意": p.corners[0].y = -0.9
	return p

static func defaults(kind: String) -> Dictionary:
	if kind == "face":
		return {"threshold":Smile.threshold,"seconds":Smile.seconds,"mirror":false,
			"parts":range(Face.NAMES.size())}
	var weights := []
	weights.resize(15)
	weights.fill(1.0)
	return {"threshold":85,"seconds":0.5,"mirror":true,"weights":weights,
		"required":[],"allowed":CONTACTS.duplicate(),"stable":true,"relations":[]}

static func capture(kind: String, body) -> Dictionary:
	var data := defaults(kind)
	if kind == "face": data.face = face_data(body.rig.expression)
	else:
		var sample := Sample.new(body,&"model")
		data.points = pack(sample.points,sample.points[10].x)
		data.ends=[body.arms[0].end_angle,body.arms[1].end_angle,body._shoe_roll[0],body._shoe_roll[1]]
		data.kneeling=body.kneeling
	return data

# 训练板和仿脸使用原规则。基础动作和情绪用示例展示目标，仍按原语义判定。
static func official(kind: String, key: String) -> Dictionary:
	var d := defaults(kind)
	if kind == "face":
		if key != "smile" and key not in Legacy.MOODS: return {}
		d.face = face_data(_example(key))
		if key != "smile":
			d.mood = key
			d.seconds = 0.0
		return d
	var rule = board(key)
	if rule:
		d.points = pack(rule.points)
		d.required = Array(rule.required).duplicate()
		d.allowed = Array(rule.allowed).duplicate()
		d.threshold = rule.threshold
		d.seconds = rule.seconds
		d.training = key
	elif key in Legacy.MOVES:
		# 连续动作仅展示其中一拍，命中依赖 Session 完成事件。
		match key:
			"bow": d.points = [[-82,436],[13,613],[-100,667],[34,667],[-109,561],[87,585],[10,387],[104,563],[167,410],[56,475],[0,506],[82,418],[119,486],[-23,506],[23,506]]
			"stride": d.points = [[-100,492],[100,492],[-55,667],[121,590],[-55,566],[115,497],[-100,400],[100,400],[0,274],[0,404],[0,468],[-39,353],[39,353],[-23,468],[23,468]]
			_: d.points = pack(board("salute" if key=="raise" else "knight").points)
		d.stable = false
		d.weights.fill(0.0)
		if key == "raise":
			d.relations = [{"a":0,"op":"above","b":8,"gap":52}]
			d.upright = true
		elif key == "kneel": d.kneel = true
		else:
			d.event = key
			d.seconds = 0.0
	else: return {}
	return d

# JSON 数字回读为 float，Array.has / erase 按 Variant 类型区分编号。
static func _indices(data: Dictionary) -> Dictionary:
	var out := data.duplicate()
	for field in ["required","allowed","parts"]:
		if not data.get(field) is Array or data[field].size()>15: continue
		var indices := []
		for i in data[field]:
			indices.append(int(i) if i is float and i>=0 and i<15 and floor(i)==i else i)
		out[field] = indices
	return out

static func expand(asset: Dictionary) -> Dictionary:
	var data = asset.get("data")
	if not data is Dictionary or asset.get("kind") not in ["action","face"]: return {}
	if not data.has("builtin"): return _indices(data)
	if not data.builtin is String: return {}
	var copy := official(asset.kind,data.builtin)
	if copy.is_empty(): return {}
	copy.merge(data,true)
	copy.erase("builtin")
	return _indices(copy)
