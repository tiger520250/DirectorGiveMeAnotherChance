@tool
extends RefCounted
## Validate portable data before calling editor diagnostics, which expect typed rows.
const Schema = preload("res://workshop/core/schema.gd")
const Diagnostics = preload("res://workshop/core/diagnostics.gd")
const Opening = preload("res://workshop/core/opening.gd")
const Catalog = preload("res://workshop/assets/catalog.gd")
const Scorer = preload("res://workshop/assets/scorer.gd")
const MAX_NODES := 100000
const MAX_DEPTH := 72 # up to 32 nested conditions, each with a children array
const DATA_MAPS := ["variables", "locals", "locks", "role_prompts", "by_act"]
const CREDITS := ["author", "authors", "author_id", "author_name", "original_author", "original_author_id",
	"creator", "creator_id", "creator_name", "original_creator", "credits", "credit", "attribution", "byline",
	"provenance", "source", "source_link", "source_url", "source_play", "source_play_id", "source_id",
	"origin_id", "origin", "original_id", "original_play_id", "forked_from", "derived_from", "credit_chain"]
var _exporting := false
var nodes := 0
var remaining := Schema.MAX_BYTES
var error := ""
var dependencies := []
var _builtins := {}

func copy_book(book: Dictionary, exporting: bool) -> Dictionary:
	_exporting = exporting
	# Linked instances are already materialized by Fragments.place/refresh. Never
	# ship the editor's source mapping or silently publish a stale broken link.
	if exporting and book.has("pieces"):
		if not book.pieces is Dictionary or book.pieces.size() > MAX_NODES:
			error = "片段引用表无效"
			return {}
		for tag in book.pieces:
			var record = book.pieces[tag]
			if not record is Dictionary or not record.get("error","") is String:
				error = "片段记录无效"
				return {}
			if record.get("error","") != "":
				error = "片段引用失效：" + record.error
				return {}
	var copy = _copy(book, 1, exporting)
	return {} if error != "" else copy

# Never duplicate(true) or stringify arbitrary input: cycles, repeated references and
# native Variants have to be handled before serialization. Normalize JSON integers.
func _copy(v: Variant, depth: int, exporting: bool, keys_are_data := false) -> Variant:
	nodes += 1
	if nodes > MAX_NODES or remaining < 0 or depth > MAX_DEPTH:
		error = "剧本嵌套、体积或数据项超限"
		return null
	if v is Dictionary:
		var out := {}
		for raw in v:
			if not (raw is String or raw is StringName) or raw.length() > 128:
				error = "字段名称无效"
				return null
			var key := str(raw)
			if exporting and depth == 1 and key == "pieces": continue
			if out.has(key):
				error = "字段名称无效"
				return null
			remaining -= key.to_utf8_buffer().size() + 3
			if exporting and not keys_are_data and key.to_snake_case() in CREDITS: continue
			out[key] = _copy(v[raw], depth+1, exporting, not keys_are_data and key in DATA_MAPS)
			if error != "": return null
		return out
	if v is Array:
		var out := []
		for child in v:
			out.append(_copy(child, depth+1, exporting))
			if error != "": return null
		return out
	if v is String:
		if v.length() > 65536:
			error = "单段文字超过 65536 字符"
			return null
		remaining -= v.to_utf8_buffer().size() + 2
		return v
	if v is bool: return v
	if Schema.numeric(v) and v >= -9007199254740991 and v <= 9007199254740991:
		if int(v) == v: return int(v)
		# Godot's JSON reader can move a full-precision decimal by one ULP.
		# Canonicalize to 13 significant figures on both ends before hashing.
		var decimals := clampi(12 - floori(log(absf(v)) / log(10.0)), 0, 32)
		var rounded := String.num(v, decimals).to_float()
		if rounded == 0.0 or absf(rounded - v) > absf(v) * 1e-12:
			error = "小数超出作品包可保存的精度范围"
			return null
		if int(rounded) == rounded: return int(rounded)
		return rounded
	error = "只允许普通 JSON 字段和安全范围内的有限数值"
	return null

static func _only(row: Variant, keys: Array) -> bool:
	if not row is Dictionary: return false
	for key in row:
		if key not in keys: return false
	return true

static func _id(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 128: return false
	return not value.strip_edges().is_empty() and ("_" + value.replace("-", "_").replace(" ", "_")).is_valid_unicode_identifier()

static func _variables(values: Variant) -> bool:
	if not values is Dictionary: return false
	for key in values:
		if key.strip_edges().is_empty() or not _scalar(values[key]): return false
	return true

static func _scalar(value: Variant) -> bool:
	return value is String or value is bool or Schema.numeric(value)

func check(book: Dictionary) -> String:
	if not Schema.numeric(book.get("version")) or book.version != Schema.VERSION: return "不支持的剧本格式版本"
	var problem := Schema.structure(book)
	if problem != "": return problem
	if _exporting:
		for asset in book.assets: asset.erase("link")
		for part in book.acts:
			for cue in part.events:
				cue.erase("link")
				cue.erase("source")
	if not _only(book, ["version","id","title","cover","revision","mode","min_players","max_players","entry","roles","acts","assets","rules","variables","dependencies","report","show_seconds"]):
		return "剧本含未开放的字段"
	if not _id(book.id) or book.revision < 0: return "作品编号或修订号无效"
	if not book.dependencies.is_empty(): return "只支持内嵌素材，不允许外部依赖"
	if book.acts.size() > 128 or book.assets.size() > 512 or book.roles.size() > 64:
		return "幕、素材或角色数量超限"
	for role in book.roles:
		if not _only(role,["id","name","control","substitute"]) or not _id(role.id) or not role.substitute is bool: return "角色资料无效"
	if not _variables(book.variables): return "变量名或初始值无效"
	for asset in book.assets:
		problem = _asset(asset)
		if problem != "": return problem
	if not _routes(book.rules,true): return "全剧规则格式无效"
	var props := {}
	for part in book.acts:
		problem = _act(part, props)
		if problem != "": return problem
	var diagnostics := Diagnostics.new()
	for row in diagnostics.scan(book):
		if not row.warning: return row.text
	if diagnostics.errors > 0: return "未通过发布检查"
	for part in book.acts:
		for rule in part.inherit:
			if rule.field == "variable":
				if not book.variables.has(rule.get("key")): return "继承的变量不存在"
			elif rule.field != "patience":
				if not diagnostics.roles.has(rule.get("role")) or not diagnostics.roles.has(rule.get("from",rule.role)): return "继承的演员不存在"
				if rule.field == "props" and rule.get("key","") != "" and not props.has(rule.key): return "继承的道具不存在"
	var keys := _builtins.keys()
	keys.sort()
	for key in keys: dependencies.append(_builtins[key])
	return ""

func _builtin(kind: String, id: String, label: String) -> void:
	_builtins[kind+":"+id] = {"storage":"builtin", "kind":kind, "id":id, "name":label, "size":0}

func _asset(asset: Dictionary) -> String:
	if not _id(asset.id) or not _only(asset,["id","name","kind","data"]): return "非法素材编号或字段"
	var d: Dictionary = asset.data
	match asset.kind:
		"recording":
			var clip_error:=preload("res://workshop/core/recording.gd").validate(d)
			if clip_error!="": return clip_error
		"line":
			if not d.get("events",[]) is Array: return "台词事件表无效"
			for id in d.get("events",[]):
				if not _id(id): return "台词事件编号无效"
			if not _only(d,["words","mode","match","keywords","events","role","locks"]): return "台词含未知字段"
			if not d.get("locks",{}) is Dictionary or not d.get("keywords",[]) is Array: return "台词解锁或关键词格式无效"
			for lock in d.get("locks",{}).values():
				if not _only(lock,["letter","clue"]): return "台词解锁字段无效"
			for word in d.get("keywords",[]):
				if not word is String: return "关键词格式无效"
		"action", "face":
			var fields := ["builtin","seconds","threshold","mirror"]
			if asset.kind == "action": fields += ["points","ends","kneeling","weights","required","allowed","stable","relations","training","event","upright","kneel"]
			else: fields += ["face","parts","mood"]
			if not _only(d,fields): return "动作或表情含未开放的字段"
			var expanded := Catalog.expand(asset)
			var issue := Scorer.validate(asset.kind, expanded)
			if issue != "": return asset.name+"："+issue
			if asset.kind == "face" and not _only(expanded.face,["jaw","brows","lids","pupils","mouth"]): return "表情参考字段无效"
			for relation in expanded.get("relations",[]):
				if not _only(relation,["a","b","gap","op"]): return "动作关系字段无效"
			for field in ["builtin","training","mood","event"]:
				if d.has(field): _builtin(asset.kind, d[field], Catalog.names(asset.kind)[d[field]])
		_: return "不支持此素材类型"
	var text := JSON.stringify(asset, "", true, true)
	dependencies.append({"storage":"embedded", "id":asset.id, "kind":asset.kind, "name":asset.name,
		"size":text.to_utf8_buffer().size(), "sha256":text.sha256_text()})
	return ""

func _act(part: Dictionary, props: Dictionary) -> String:
	if not _only(part,["id","name","entry","scenes","opening","inherit","events","rules","synopsis","bill_action","bill_line","swap"]) or not _id(part.id) or not part.get("synopsis","") is String: return "幕资料无效"
	for scene in part.scenes:
		if not _only(scene,["id","name","flats","fly_seconds","level"]) or not _id(scene.id): return "场次无效"
		for key in scene.get("flats",[]):
			if key not in ["","stage"]: _builtin("scenery",key,preload("res://workshop/core/scenery.gd").CHOICES[key])
	var stage: Dictionary = part.opening
	var limit=stage.get("patience",0)
	if typeof(limit) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(limit) or limit<0 or limit>100: return "导演耐心应在 0 到 100 之间"
	for key in stage.get("scenery",[]):
		if key!="stage": _builtin("scenery",key,preload("res://workshop/core/scenery.gd").CHOICES[key])
	if not _only(stage,["actors","props","areas","doors","beams","gates","pages","scenery","backdrop","light","patience"]) or stage.get("backdrop","stage") not in ["stage"] or stage.get("light","warm") not in ["warm","blue","dark","dim","cool"]: return "未开放的布景或灯光"
	for gate in stage.get("gates",[]):
		if not _only(gate,["id","name","x","ref","personal","extra_refs"]) or not _id(gate.id): return "挑战门字段无效"
		for id in preload("res://workshop/core/challenge_gates.gd").refs(gate):
			if not _id(id): return "挑战门要求无效"
	for beam in stage.get("beams",[]):
		if not _only(beam,["id","name","x","width","bottom"]) or not _id(beam.id): return "低梁字段无效"
	for door in stage.get("doors",[]):
		if not _only(door,["id","name","x","open","personal"]) or not _id(door.id): return "入口门字段无效"
	for area in stage.get("areas",[]):
		if not _only(area,["id","name","part","x","y","w","h","finish","count_in"]) or not _id(area.id): return "区域字段无效"
	if stage.props.size() > 256: return "本幕道具过多"
	for actor in stage.actors:
		if not _only(actor,["role","x","skin","face","action"]) or not preload("res://workshop/core/wardrobe.gd").LABELS.has(actor.get("skin","")) or not _position(actor.x): return "开场演员设置无效"
		if actor.get("skin","")!="": _builtin("costume",actor.skin,preload("res://workshop/core/wardrobe.gd").LABELS[actor.skin])
		if not actor.get("action","") is String or not actor.get("face","") is String: return "开场素材引用无效"
	for item in stage.props:
		if not _only(item,["id","kind","name","x","y","owner","hand","grips","personal","bag"]) or not _id(item.id) or not item.get("name","") is String: return "道具字段无效"
		if not _position(item.x) or not _position(item.y) or not item.get("owner","") is String or item.get("hand",0) not in [0,1]: return "道具位置或握持无效"
		if not item.get("bag","") is String: return "挎包角色无效"
		if not item.get("personal",false) is bool: return "道具共享方式无效"
		if not item.get("grips",[]) is Array: return "握持点格式无效"
		for grip in item.get("grips",[]):
			if not _only(grip,["role","hand"]) or not grip.get("role") is String or grip.get("hand") not in [0,1]: return "握持点无效"
		if not item.get("kind") is String or not Opening.Registry.lookup(item.kind) or props.get(item.id,item.kind) != item.kind: return "未知道具或同一道具跨幕类型冲突"
		props[item.id] = item.kind
		_builtin("prop", item.kind, Opening.Registry.lookup(item.kind).title)
	for rule in part.inherit:
		if not _only(rule,["field","role","from","key"]) or rule.get("field") not in ["variable","props","face","action","words","patience"]: return "继承项无效"
		for key in ["role","from","key"]:
			if not rule.get(key,"") is String or (key != "key" and rule.get(key,"") != "" and not _id(rule[key])): return "继承项引用无效"
	if not _routes(part.rules): return "幕规则无效"
	for cue in part.events:
		if not _only(cue,["id","name","scene","pos","prompt","role_prompts","seconds","effects","routes","timeline","scope","locals"]) or not _id(cue.id): return "事件字段无效"
		if not cue.get("scope","") is String or not _variables(cue.get("locals",{})): return "事件作用域或局部变量无效"
		if not _position(cue.pos[0]) or not _position(cue.pos[1]): return "事件位置无效"
		if not _routes(cue.routes): return "事件分支格式无效"
		for effect in cue.effects:
			if not _effect(effect): return "指令字段无效"
		for track in cue.timeline:
			if not track is Dictionary or not Schema.numeric(track.get("at")): return "时间轴格式无效"
			if track.has("effect") and not _only(track,["at","effect"]): return "时间轴字段无效"
			if not _effect(track.get("effect",track)): return "时间轴指令无效"
	return ""

static func _position(n: Variant) -> bool:
	return Schema.numeric(n) and absf(n) <= 1000000

func _effect(fx: Variant) -> bool:
	if fx is Dictionary and fx.get("kind")=="npc" and (not _id(fx.get("target_role")) or not preload("res://workshop/core/gestures.gd").supported(fx.get("value"))): return false
	if not _only(fx,["kind","ref","value","role","wait","at","target_role"]) or not fx.get("kind") is String: return false
	if not fx.get("role","") is String or not fx.get("wait",false) is bool or not Schema.numeric(fx.get("at",0)): return false
	if not fx.get("ref","") is String or (fx.kind not in ["add","set"] and fx.get("ref","") != "" and not _id(fx.ref)): return false
	if fx.kind == "music":
		if not fx.get("value") is String: return false
		if fx.value != "": _builtin("music",fx.value,fx.value)
	if fx.kind == "say": return fx.get("value","") is String
	return _scalar(fx.get("value",""))

static func _routes(rows: Array, global_scope:=false) -> bool:
	for route in rows:
		if not _only(route,["id","when","mode","to","priority","limit","cooldown","early","winners","by_act"]) or not _id(route.get("id")): return false
		if route.has("by_act"):
			if not global_scope or not route.by_act is Dictionary: return false
			for act in route.by_act:
				if not _id(act) or (route.by_act[act]!="" and not _id(route.by_act[act])): return false
		if not route.get("early",false) is bool or not route.get("limit",1) is int or route.get("limit",1) < 0: return false
		if not route.get("mode") is String or not route.get("to") is String: return false
		if route.has("winners"):
			if not route.winners is Array or route.to!="@end" or route.mode!="jump": return false
			var distinct:={}
			for id in route.winners:
				if not _id(id) or distinct.has(id): return false
				distinct[id]=true
		if not _condition(route.get("when")): return false
	return true

static func _condition(c: Variant) -> bool:
	if not _only(c,["kind","role","target_role","ref","game","value","seconds","children","op","early","mistakes","retry"]) or not c.get("kind") is String: return false
	if c.has("game") and (c.kind!="detail" or not c.game is String): return false
	if c.has("target_role") and (c.kind not in ["support","close_to"] or not _id(c.target_role)): return false
	if not c.get("role","") is String or not _scalar(c.get("value","")): return false
	if not c.get("ref","") is String or (c.kind != "variable" and c.get("ref","") != "" and not _id(c.ref)): return false
	if not c.get("early",false) is bool or not preload("res://workshop/core/schema.gd").valid_attempts(c): return false
	if c.kind in ["read","detail"] and not c.get("value","") is String: return false
	if c.get("op","==") not in ["==","!=",">","<",">=","<="]: return false
	if c.has("children"):
		if c.kind not in ["all","any","not","sequence","each"] or not c.children is Array: return false
		for child in c.children:
			if not _condition(child): return false
	return true
