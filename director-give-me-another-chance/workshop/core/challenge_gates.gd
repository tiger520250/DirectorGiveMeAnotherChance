@tool
extends RefCounted
## 机关只引用素材；动作、表情和台词的实际判定属于演出运行器。
const LABELS:={"action":"动作门","face":"表情门","line":"口令门"}
const LIMIT:=16
const MIN_X:=245.0
const MAX_X:=1259.0
const RADIUS:=355.0
# 首步仍用旧版 ref；单步剧本不写额外字段。
const MAX_STEPS:=12
static func refs(row:Dictionary) -> Array:
	return [row.ref]+row.get("extra_refs",[])

static func set_refs(row:Dictionary,ids:Array) -> void:
	row.ref=ids[0]
	if ids.size()==1: row.erase("extra_refs")
	else: row.extra_refs=ids.slice(1)

static func problem(rows:Variant,span:=1504.0) -> String:
	if not rows is Array or rows.size()>LIMIT: return "挑战门数量无效"
	var ids:={}
	for row in rows:
		if not row is Dictionary or not row.get("id") is String or row.id.is_empty() or row.id.length()>128 or ids.has(row.id): return "挑战门编号无效或重复"
		ids[row.id]=true
		if not row.get("name") is String or row.name.length()>64 or not row.get("ref") is String or not row.get("personal") is bool: return "挑战门资料不完整"
		if not row.get("extra_refs",[]) is Array or row.get("extra_refs",[]).size()>=MAX_STEPS: return "每扇门最多 %d 步"%MAX_STEPS
		for id in row.get("extra_refs",[]):
			if not id is String or id.is_empty() or id.length()>128: return "挑战门后续要求无效"
		if typeof(row.get("x")) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(row.x) or row.x<MIN_X or row.x>span-MIN_X: return "挑战门超出舞台"
	return ""

static func asset_issue(asset:Dictionary) -> String:
	if not LABELS.has(asset.get("kind")): return "请选择动作、表情或台词素材"
	if not asset.get("data") is Dictionary: return "素材数据无效"
	var data:Dictionary=asset.data
	if asset.kind=="line":
		var issue:=preload("res://workshop/core/lines.gd").issue(data)
		if issue!="": return issue
		if data.get("role","")!="" or not data.get("events",[]).is_empty(): return "口令需选择全场都能说的台词"
		if not data.get("locks",{}).is_empty(): return "口令不能包含未读的线索词"
		if data.get("mode","path")!="path" or data.get("match","exact")!="exact": return "口令需使用完整匹配的固定词序"
		if data.get("words",[]).size()>6 or "".join(data.get("words",[])).length()>12: return "口令最多 6 个词、12 个字"
	return ""

static func caption(asset:Dictionary) -> String:
	if asset.kind=="line": return "说出「"+"".join(asset.data.words)+"」"
	return ("做出动作：" if asset.kind=="action" else "表情：")+asset.name
