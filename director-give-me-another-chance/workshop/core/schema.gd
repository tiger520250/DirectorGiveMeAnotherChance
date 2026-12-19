@tool
extends RefCounted
## Plain data shared by the editor and exported game. No scene or script paths in works.
const Legacy = preload("res://plays/workshop/story.gd")
const VERSION := 2
const COVERS := {"moon":"月夜蓝","rose":"蔷薇红","star":"星光绿"}
const MAX_BYTES := 8388608
const EXITS := ["@end", "@fail", "@return"]

static func uid(prefix: String) -> String:
	return prefix + "_" + Crypto.new().generate_random_bytes(10).hex_encode()

static func role(label: String, control := "player") -> Dictionary:
	return {"id":uid("role"), "name":label, "control":control, "substitute":true}

static func actor(key: String, x := 752.0) -> Dictionary:
	return {"role":key, "x":x, "skin":"", "face":"", "action":""}

static func route(condition: Dictionary, target: String, mode := "jump") -> Dictionary:
	return {"id":uid("branch"), "when":condition.duplicate(true), "to":target,
		"mode":mode, "priority":0, "limit":1, "cooldown":0.0}

static func event(scene: String, label: String, pos := Vector2(48,64)) -> Dictionary:
	return {"id":uid("cue"), "name":label, "scene":scene, "pos":[pos.x,pos.y],
		"prompt":"", "seconds":0.0, "effects":[], "routes":[], "timeline":[]}

static func act(label: String, cast: Array) -> Dictionary:
	var first := {"id":uid("scene"), "name":"第一场"}
	var cue := event(first.id, "开场")
	var actors := []
	for i in cast.size(): actors.append(actor(cast[i].id, 752 + (i-(cast.size()-1)*0.5)*240))
	return {"id":uid("act"), "name":label, "entry":cue.id, "scenes":[first],
		"opening":{"actors":actors,"props":[],"backdrop":"stage","light":"warm"},
		"inherit":[],"events":[cue],"rules":[]}

static func blank(label := "未命名剧本") -> Dictionary:
	var cast := [role("主角")]
	var first := act("第一幕",cast)
	return {"version":VERSION, "id":uid("play"), "revision":0, "title":label,
		"mode":"story", "min_players":1, "max_players":1, "roles":cast,
		"entry":first.id, "acts":[first], "assets":[], "variables":{}, "rules":[], "dependencies":[]}

static func find(rows: Array, key: String) -> Dictionary:
	for row in rows:
		if row.id == key: return row
	return {}

static func _legacy_condition(c: Dictionary, book: Dictionary) -> Dictionary:
	var condition := {"kind":c.kind,"role":book.roles[int(c.role)].id}
	if c.kind in ["action", "face", "voice"]:
		var kind := "line" if c.kind == "voice" else str(c.kind)
		var key := kind + "_" + str(c.value).sha256_text().left(16)
		if find(book.assets,key).is_empty():
			var data := {"builtin":c.value}
			if kind == "line": data = {"words":Array(str(c.value).split(" ",false)),"match":"exact"}
			book.assets.append({"id":key, "name":Legacy.MOVES.get(c.value,c.value), "kind":kind,"data":data})
		condition.ref = key
	return condition

# A v1 gate delays activation of the timed choice. Preserve that distinction in the graph.
static func upgrade(old: Dictionary) -> Dictionary:
	var book := blank(old.title)
	book.mode = old.mode
	book.max_players = old.roles.size()
	book.roles.clear()
	for label in old.roles: book.roles.append(role(label))
	var first := act("第一幕",book.roles)
	book.acts = [first]
	first.events.clear()
	var links := {}
	for item in old.events: links[item.id] = uid("cue")
	first.entry = links.get(old.start, "")
	for i in old.events.size():
		var item: Dictionary = old.events[i]
		var cue := event(first.scenes[0].id,item.title,Vector2(48,48+i*225))
		cue.id = links[item.id]
		if item.gate.kind != "auto":
			var wait := event(cue.scene,"等待入场 · "+item.title,Vector2(48,48+i*225))
			wait.id = cue.id
			cue.id = uid("cue")
			wait.routes.append(route(_legacy_condition(item.gate,book),cue.id))
			first.events.append(wait)
		cue.pos[0] = 380
		cue.prompt = item.prompt
		cue.seconds = item.seconds
		if item.reply != "": cue.effects.append({"kind":"say","value":item.reply})
		for r in item.routes:
			cue.routes.append(route(_legacy_condition(r,book),links.get(r.to,"")))
		if cue.routes.is_empty(): cue.routes.append(route({"kind":"auto"},"@end"))
		first.events.append(cue)
	return book

static func decode(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES: return {"error":"作品超过 8 MiB"}
	var json := JSON.new()
	if json.parse(text) != OK: return {"error":"第 %d 行：%s" % [json.get_error_line(),json.get_error_message()]}
	if not json.data is Dictionary: return {"error":"请选择剧本工程文件"}
	var book: Dictionary = json.data
	var legacy: bool = book.get("version") == 1
	if legacy:
		var reason := Legacy.structure(book)
		if reason != "": return {"error":reason}
		book = upgrade(book)
	if book.get("version") != VERSION: return {"error":"无法读取此剧本版本，请使用匹配的工坊"}
	var problem := structure(book)
	if problem != "": return {"error":problem}
	return {"book":book,"upgraded":legacy,"error":""}

static func _rows(rows: Variant, fields: Array) -> bool:
	if not rows is Array: return false
	for row in rows:
		if not row is Dictionary or not row.has_all(fields): return false
		for key in fields:
			if key in ["id","name","role","scene","entry","kind","to","mode","control","prompt"] and not row[key] is String: return false
		if "id" in fields and (row.id.is_empty() or row.id.begins_with("@")): return false
	return true

static func numeric(n: Variant) -> bool:
	return (n is int or n is float) and is_finite(n)

static func valid_attempts(guard:Dictionary) -> bool:
	if not guard.get("retry",true) is bool: return false
	var n=guard.get("mistakes",0)
	return numeric(n) and n>=0 and n<=999 and n==floorf(n)

static func _guard_shape(guard:Variant,depth:=0) -> bool:
	if depth>31 or not guard is Dictionary or not guard.get("kind") is String: return false
	if guard.kind in ["not","all","any","sequence","each"] and not guard.has("children"): return false
	if not guard.get("children",[]) is Array or not valid_attempts(guard): return false
	for child in guard.get("children",[]):
		if not _guard_shape(child,depth+1): return false
	return true

static func _rule_shape(rows:Variant,whole:bool) -> bool:
	if not _rows(rows,["id","when","to","mode"]): return false
	for row in rows:
		if not _guard_shape(row.when): return false
		for key in ["priority","limit","cooldown"]:
			if row.has(key) and not numeric(row[key]): return false
		if row.has("by_act"):
			if not whole or not row.by_act is Dictionary: return false
			for key in row.by_act:
				if not key is String or not row.by_act[key] is String: return false
	return true

# Accept disconnected drafts; only malformed data prevents opening and editing them.
static func structure(book: Dictionary) -> String:
	if not book.get("cover","moon") is String or not COVERS.has(book.get("cover","moon")): return "请选择内置剧本封面"
	var duration=book.get("show_seconds",0)
	if not numeric(duration) or duration<0 or duration>86400 or int(duration)!=duration: return "整场限时应为 0 到 86400 之间的整数秒"
	for field in ["id","title","mode","entry"]:
		if not book.get(field) is String: return "剧本缺少字段："+field
	for field in ["revision","min_players","max_players"]:
		if not numeric(book.get(field)) or int(book[field]) != book[field]: return "数值无效："+field
	if not book.get("variables") is Dictionary or not book.get("dependencies") is Array or not book.get("rules") is Array: return "剧本资料不完整"
	if not _rule_shape(book.rules,true): return "全剧规则格式有误，请检查条件与逐幕去向"
	if book.has("report") and not book.report is Dictionary: return "谢幕单格式有误"
	if not _rows(book.get("roles"),["id","name","control","substitute"]) or book.roles.is_empty(): return "角色资料不完整"
	if not _rows(book.get("assets"),["id","kind","name","data"]): return "素材表无效"
	for asset in book.assets:
		if not asset.data is Dictionary: return "素材内容无效："+asset.name
	if not _rows(book.get("acts"),["id","name","entry","opening","inherit","scenes","events","rules"]) or book.acts.is_empty(): return "至少需要一幕及完整的开场资料"
	for part in book.acts:
		for field in ["synopsis","bill_action","bill_line"]:
			if not part.get(field,"") is String: return part.name+"：开演戏单须填写文字"
		if not part.opening is Dictionary or not part.inherit is Array or not part.rules is Array: return part.name+"：开场格式有误"
		if not _rule_shape(part.rules,false): return part.name+"：本幕规则格式有误"
		var patience=part.opening.get("patience",0)
		if not numeric(patience) or patience<0 or patience>100: return part.name+"：导演耐心应在 0 到 100 之间"
		var pages=part.opening.get("pages",1)
		if not numeric(pages) or pages<1 or pages>preload("res://workshop/core/stage_span.gd").MAX_PAGES or pages!=int(pages): return part.name+"：舞台长度应为 1 到 8 屏"
		var scenery_issue:=preload("res://workshop/core/scenery.gd").problem(part.opening)
		if scenery_issue!="": return part.name+"："+scenery_issue
		var span:=preload("res://workshop/core/stage_span.gd").width(part.opening)
		var challenge_issue:=preload("res://workshop/core/challenge_gates.gd").problem(part.opening.get("gates",[]),span)
		if challenge_issue!="": return part.name+"："+challenge_issue
		var beam_issue:=preload("res://workshop/core/beams.gd").problem(part.opening.get("beams",[]),span)
		if beam_issue!="": return part.name+"："+beam_issue
		var doors=part.opening.get("doors",[])
		if not doors is Array or doors.size()>1: return "每幕只能布置一扇入口门"
		for door in doors:
			if not door is Dictionary or not door.get("id") is String or door.id=="" or not door.get("name") is String or not numeric(door.get("x")) or door.x<510 or door.x>span-294 or not door.get("open",false) is bool or not door.get("personal",false) is bool: return "入口门配置无效"
		if not preload("res://workshop/core/areas.gd").valid(part.opening.get("areas",[]),span): return part.name+"：区域格式、位置或大小无效"
		if not _rows(part.opening.get("actors"),["role","x"]) or not _rows(part.opening.get("props"),["id","kind","x","y"]): return part.name+"：舞台对象无效"
		var casting_issue:=preload("res://workshop/core/casting.gd").swap_problem(book,part)
		if casting_issue!="": return part.name+"："+casting_issue
		for area in part.opening.get("areas",[]):
			if not area.get("finish",false): continue
			if book.mode!="race" or duration<=0: return part.name+"：终点需要竞技类型和整场限时"
			var line:float=area.x-area.w*0.5
			if line>span-190 or line<190: return part.name+"：请把终点线放在演员能走到的位置"
			for actor in part.opening.actors:
				if actor.role is String and numeric(actor.x) and actor.x>=line and find(book.roles,actor.role).get("control")=="player": return part.name+"：参赛者应在终点左侧出发"
		if not _rows(part.scenes,["id","name"]) or part.scenes.is_empty(): return part.name+"：至少需要一场"
		for scene in part.scenes:
			var flat_issue:=preload("res://workshop/core/scenery.gd").scene_problem(scene,int(pages))
			if flat_issue!="": return part.name+" / "+scene.name+"："+flat_issue
		if not _rows(part.events,["id","name","scene","pos","prompt","seconds","effects","routes","timeline"]): return part.name+"：事件资料无效"
		for cue in part.events:
			var hint_error:=preload("res://workshop/core/prompts.gd").issue(cue)
			if hint_error!="": return cue.name+"："+hint_error
			if not numeric(cue.seconds) or not cue.pos is Array or cue.pos.size()!=2 or not numeric(cue.pos[0]) or not numeric(cue.pos[1]): return cue.name+"：位置或时间有误"
			if not _rows(cue.effects,["kind"]) or not cue.timeline is Array or not _rows(cue.routes,["id","when","to","mode"]): return cue.name+"：分支或效果格式无效"
			for branch in cue.routes:
				if not _guard_shape(branch.when): return cue.name+"：条件结构或重试设置无效"
	return ""
