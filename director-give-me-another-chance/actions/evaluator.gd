extends RefCounted
const Sample = preload("res://actions/pose_sample.gd")
const Action = preload("res://actions/action.gd")
const PAIRS := [1,0,3,2,5,4,7,6,8,9,10,12,11,14,13]
const CHAINS := [[11,6,0],[12,7,1],[13,4,2],[14,5,3]]
const LABELS := ["右手","左手","右脚","左脚","右膝","左膝","右肘","左肘","头","胸","胯"]

static func mirror(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in PAIRS: result.append(points[i] * Vector2(-1,1))
	return result

static func _angle(error: float) -> float:
	return clampf((60.0 - absf(rad_to_deg(error))) / 52.0,0,1)

static func _geometry(p: PackedVector2Array, ref: PackedVector2Array) -> float:
	var bones := _angle((p[9]-p[10]).angle_to(ref[9]-ref[10]))
	var bends := 0.0
	for chain in CHAINS:
		var a := p[chain[1]]-p[chain[0]]
		var b := p[chain[2]]-p[chain[1]]
		var u := ref[chain[1]]-ref[chain[0]]
		var v := ref[chain[2]]-ref[chain[1]]
		bones += _angle(a.angle_to(u)) + _angle(b.angle_to(v))
		bends += _angle(absf(a.angle_to(b))-absf(u.angle_to(v)))
	var ends := 0.0
	for i in [0,1,2,3,8]:
		var distance := (p[i]-p[10]).distance_to(ref[i]-ref[10]) / 480.0
		ends += clampf((0.30-distance)/0.26,0,1)
	return bones * 50 / 9 + ends * 35 / 5 + bends * 15 / 4

static func _support(s: Sample, rule: Action, flip: bool) -> String:
	var p := s.points
	for slot in rule.required:
		if not s.contacts.has(PAIRS[slot] if flip else slot): return "双脚踩稳" if rule.id==&"arc" else rule.hint
	for slot in s.contacts:
		if not rule.allowed.has(PAIRS[slot] if flip else slot): return "抬起" + LABELS[slot]
	if rule.inverted:
		if p[10].y+32 > p[9].y or p[9].y+52 > p[8].y: return "把胯提到胸口上方"
		if maxf(p[2].y,p[3].y) > p[10].y-55: return "双脚举过胯部"
		var split := absf(rad_to_deg((p[2]-p[10]).angle_to(p[3]-p[10])))
		if split < rule.min_split: return "双腿再分开些"
		if split > rule.max_split: return "双腿再靠拢些"
	match rule.id:
		&"arc":
			# 手距已计入肩肘方向、弯曲和末端相似度；不再额外设一条隐形宽度线。
			if maxf(p[0].y,p[1].y)>p[8].y-28: return "双手再举高些"
		&"victory", &"bell":
			for j in 2:
				if (p[j].x-p[10].x)*(2*j-1)<116: return rule.hint
				if rule.id==&"victory" and p[j].y>p[8].y-16: return rule.hint
				if rule.id==&"bell" and p[j].y<p[9].y+49: return rule.hint
		&"fan":
			for j in 2:
				if absf(p[j].y-p[11+j].y)>52 or absf(p[j].x-p[10].x)<158: return rule.hint
		&"salute":
			if p[int(flip)].y>p[8].y-32 or p[1-int(flip)].y<p[9].y+36: return rule.hint
		&"diagonal":
			if p[int(flip)].y>p[8].y or p[1-int(flip)].y<p[9].y+30 or absf(p[0].x-p[1].x)<269: return rule.hint
		&"wings":
			if p[2 if flip else 3].y > 610: return "把悬空的脚再抬高些"
			if maxf(p[0].y,p[1].y) > p[9].y+10: return "双臂平展"
		&"side":
			if not (s.contacts.has(2) or s.contacts.has(3)): return "脚掌踩地"
			if absf(p[9].x-p[10].x)<32 or p[1 if flip else 0].y > p[9].y-72: return rule.hint
		&"knight":
			if p[4 if flip else 5].y > 642: return "另一膝抬高些"
	return ""

static func evaluate(s: Sample, rule: Action) -> Dictionary:
	var best := {}
	if s.points.size()!=15 or rule.points.size()!=15:
		return {"score":0.0,"flip":false,"reason":"待识别"}
	for flip in [false,true]:
		var ref := mirror(rule.points) if flip else rule.points
		var score := _geometry(s.points,ref)
		var reason := _support(s,rule,flip)
		var rank := score + (101 if reason.is_empty() else 0)
		if not best.is_empty() and rank <= best.rank: continue
		if s.loaded: reason = "先放下道具"
		elif s.falling: reason = "先稳住身体"
		elif not s.flat: reason = "回到平地上"
		elif not s.clear: reason = "头、胸和胯离地"
		elif reason.is_empty():
			if score < rule.threshold:
				var worst := 0.0
				for i in 10:
					var gap := (s.points[i]-s.points[10]).distance_to(ref[i]-ref[10])
					if gap > worst:
						worst = gap
						reason = "调整"+LABELS[i]+"的位置"
			elif s.busy: reason = "松手，保持姿势"
			elif not s.stable: reason = "重心移向支撑点"
		best = {"score":score,"rank":rank,"flip":flip,"reason":reason}
	return best
