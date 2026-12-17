@tool
extends RefCounted
## The book is inert JSON. Each run keeps its own clock, actor inputs and trace.
const MODES := {"story":"单人剧情", "coop":"双人合作", "race":"双人对抗"}
const TYPES := {"action":"动作", "face":"表情", "voice":"台词", "fall":"摔倒", "timeout":"超时"}
const MOVES := {"raise":"举手示意", "stride":"交替迈两步", "kneel":"单膝跪地", "bow":"鞠躬谢幕"}
const MOODS := ["微笑","惊讶","难过","大笑","俏皮眨眼","生气","得意","坏笑","委屈","打哈欠","惊恐","闭目养神","眨眼"]
const LIMIT := 524288
const SAMPLE := "res://plays/workshop/last_train.json"
const PREVIEW := "user://director_preview_v1.json"
var book: Dictionary
var current := ""
var active := false
var elapsed := 0.0
var trace: Array[String] = []

static func read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>LIMIT: return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary: return {}
	return parser.data

static func write_file(path: String, data: Dictionary) -> Error:
	var text := JSON.stringify(data,"  ",false)
	if text.to_utf8_buffer().size()>LIMIT: return ERR_OUT_OF_MEMORY
	var temp := path+".writing"
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if not file: return FileAccess.get_open_error()
	file.store_string(text)
	file.flush()
	var err := file.get_error()
	file.close()
	if err!=OK: return err
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))

static func condition(kind := "action", value := "raise", role := 0) -> Dictionary:
	return {"kind":kind,"value":value,"role":role}

static func event(id: String, title: String) -> Dictionary:
	return {"id":id,"title":title,"prompt":"","reply":"","gate":condition("auto",""),"seconds":0,"routes":[]}

static func clean(text: String) -> String:
	return text.strip_edges().replace(" ","")

static func _text(value: Variant, cap: int) -> bool:
	return value is String and value.length()<=cap

static func _valid_condition(c: Variant, n: int, gate: bool) -> bool:
	if not c is Dictionary or not _text(c.get("kind"),16) or not _text(c.get("value"),60): return false
	if not (c.get("role") is int or c.get("role") is float) or c.role not in [0,1] or c.role>=n: return false
	match c.kind:
		"auto": return gate
		"timeout": return not gate
		"fall": return true
		"action": return c.value in MOVES
		"face": return c.value in MOODS
		"voice": return not clean(c.value).is_empty() and c.value.split(" ",false).size()<=8
	return false

# Validate shape separately: unfinished drafts may have an unconnected branch.
static func structure(d: Dictionary) -> String:
	if d.get("version")!=1 or not _text(d.get("mode"),16) or d.mode not in MODES: return "无法识别的剧本类型或版本"
	if not _text(d.get("title"),60) or not _text(d.get("start"),64) or not d.get("roles") is Array: return "剧本资料不完整"
	if d.roles.size()!=(1 if d.mode=="story" else 2): return "人数与剧本类型不符"
	for role in d.roles:
		if not _text(role,20): return "角色名过长"
	if not d.get("events") is Array or d.events.size() not in range(1,129): return "每本限 1 至 128 个事件"
	var ids := {}
	for e in d.events:
		if not e is Dictionary or not _text(e.get("id"),64) or e.id.is_empty() or ids.has(e.id): return "事件编号缺失或重复"
		ids[e.id]=true
		if not _text(e.get("title"),40) or not _text(e.get("prompt"),120) or not _text(e.get("reply"),100): return "事件标题、提示或搭档台词无效"
		if not (e.get("seconds") is int or e.get("seconds") is float) or not is_finite(e.seconds) or e.seconds<0 or e.seconds>600 or int(e.seconds)!=e.seconds: return "时限须为 0 到 600 的整数"
		if not _valid_condition(e.get("gate"),d.roles.size(),true) or not e.get("routes") is Array or e.routes.size()>16: return "事件触发条件无效或分支超过 16 条"
		for r in e.routes:
			if not _valid_condition(r,d.roles.size(),false) or not _text(r.get("to"),64): return "分支或角色无效"
	return ""

static func validate(d: Dictionary) -> String:
	var problem := structure(d)
	if problem!="": return problem
	if d.title.strip_edges()=="": return "请填写剧名"
	for role in d.roles:
		if role.strip_edges()=="" or d.roles.count(role)>1: return "角色名不能为空或重复"
	var index := {}
	for e in d.events:
		index[e.id]=e
		if e.title.strip_edges()=="": return "请填写事件名"
	if not index.has(d.start): return "请指定开场事件"
	var can_finish := {}
	for e in d.events:
		var seen := {}
		if e.routes.is_empty(): can_finish[e.id]=true
		for r in e.routes:
			if not index.has(r.to): return e.title+"：分支缺少目标"
			var key := str(int(r.role),"/",r.kind,"/",clean(r.value)) if r.kind!="timeout" else "timeout"
			if seen.has(key): return e.title+"：重复的分支条件"
			if r.kind=="voice":
				for other in seen:
					if key.begins_with(other) or other.begins_with(key): return e.title+"：两句台词不能互为前缀"
			seen[key]=true
		if (e.seconds>0)!=seen.has("timeout"): return e.title+"：时限和超时分支需同时设置"
	var reachable := {d.start:true}
	for i in index.size():
		var changed := false
		for e in d.events:
			for r in e.routes:
				if reachable.has(e.id) and not reachable.has(r.to):
					reachable[r.to]=true
					changed=true
				if can_finish.has(r.to) and not can_finish.has(e.id):
					can_finish[e.id]=true
					changed=true
		if not changed: break
	for e in d.events:
		if not reachable.has(e.id): return e.title+"：从开场走不到这里"
		if not can_finish.has(e.id): return e.title+"：没有通往结局的路线"
	return ""

func begin(data: Dictionary) -> String:
	var problem := validate(data)
	if problem!="": return problem
	book=data.duplicate(true)
	trace.clear()
	_enter(book.start)
	return ""

func node() -> Dictionary:
	for e in book.events:
		if e.id==current: return e
	return {}

func _enter(id: String) -> void:
	current=id
	active=node().gate.kind=="auto"
	elapsed=0.0
	if trace.size()>=64: trace.pop_front()
	trace.append(node().title)

func ended() -> bool:
	return active and node().routes.is_empty()

func choices() -> Array:
	return node().routes if active else [node().gate]

func describe(c: Dictionary) -> String:
	if c.kind=="timeout": return "超时"
	if c.kind=="auto": return "立即开始"
	var value: String = MOVES.get(c.value,c.value) if c.kind=="action" else c.value
	if c.kind=="fall": value="摔倒"
	if c.kind=="voice": value="说「"+clean(value)+"」"
	return str(book.roles[int(c.role)]," · ",value)

func accept(role: int, kind: String, value: String) -> bool:
	if kind in ["timeout","auto"]: return false
	for c in choices():
		if int(c.role)!=role or c.kind!=kind or clean(c.value)!=clean(value): continue
		if active: _enter(c.to)
		else: active=true
		return true
	return false

func advance(dt: float) -> bool:
	if not active or node().seconds<=0: return false
	elapsed+=maxf(0,dt)
	if elapsed<node().seconds: return false
	for route in node().routes:
		if route.kind=="timeout":
			_enter(route.to)
			return true
	return false
