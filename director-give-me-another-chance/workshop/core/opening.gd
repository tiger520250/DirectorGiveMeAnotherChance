@tool
extends RefCounted
## Only portable values cross the curtain. A caller can keep this result for act retry.
const TITLES := {"Cup":"水杯","Crate":"木箱","Chair":"绒椅","Desk":"书桌","Letter":"信封","Ring":"戒指"}
const SIZES := {"Cup":Vector2(84,71),"Crate":Vector2(176,156),"Chair":Vector2(156,252),"Desk":Vector2(270,186),"Letter":Vector2(108,66),"Ring":Vector2(58,75)}

static func default_item(kind: String, key: String, x: float) -> Dictionary:
	return {"id":key,"kind":kind,"name":TITLES[kind],"x":x,"y":688.0-SIZES[kind].y/2,"owner":"","hand":0}

static func grips(item: Dictionary) -> Array:
	if item.get("grips") is Array: return item.grips
	if item.get("owner","") == "": return []
	if item.kind == "Crate": return [{"role":item.owner,"hand":0},{"role":item.owner,"hand":1}]
	return [{"role":item.owner,"hand":int(item.get("hand",0))}]

static func _set_grips(item: Dictionary, owners: Array) -> void:
	item.erase("grips")
	item.owner = "" if owners.is_empty() else owners[0].role
	item.hand = 0 if owners.is_empty() else owners[0].hand
	if owners.size()>1: item.grips = owners.duplicate(true)

static func _actors(stage: Dictionary) -> Dictionary:
	var cast := {}
	for actor in stage.get("actors",[]): cast[actor.role] = actor
	return cast

static func issues(stage: Dictionary) -> Array[String]:
	var result: Array[String] = preload("res://workshop/core/beams.gd").conflicts(stage)
	var cast := _actors(stage)
	var bags:={}
	var held := {}
	var ids := {}
	if cast.size()!=stage.actors.size(): result.append("同一角色在本幕重复登场")
	for item in stage.props:
		var name: String = item.get("name",item.kind)
		if ids.has(item.id): result.append(name+"：重复的道具编号")
		ids[item.id] = true
		if not TITLES.has(item.kind): result.append(name+"：未开放的道具")
		var owners := grips(item)
		var wearer=item.get("bag","")
		if wearer!="":
			if not wearer is String or not cast.has(wearer): result.append(name+"：挎包的主人没有登场")
			elif bags.has(wearer): result.append(name+"：这个角色的挎包已装有道具")
			else: bags[wearer]=true
			if item.kind not in ["Letter","Ring"] or item.get("personal",false) or not owners.is_empty(): result.append(name+"：包内只可放未持有的共用信封或戒指")
		if not item.get("personal",false) is bool: result.append(name+"：共享方式无效")
		elif item.get("personal",false):
			if item.kind=="Desk": result.append(name+"：固定布景只能共用")
			if owners.size()>1 and owners[0].role!=owners[1].role: result.append(name+"：合抬需要全场共用的木箱")
		if owners.is_empty(): continue
		if item.kind == "Desk": result.append(name+"：固定道具不能手持")
		if owners.size() != (2 if item.kind=="Crate" else 1): result.append(name+"：握持点数量不符")
		for point in owners:
			if not cast.has(point.role) or (point.hand != 0 and point.hand != 1):
				result.append(name+"：没有可用的手")
				continue
			var slot: String = str(point.role)+":"+str(int(point.hand))
			if held.has(slot): result.append(name+" 与 "+held[slot]+" 占用同一只手")
			held[slot] = name
	return result

# Each destination sees shared items plus only the personal instances requested
# for that destination. Resolve the combined grips together to catch hand conflicts.
static func resolve_for(part:Dictionary, previous:Dictionary, destination:String) -> Dictionary:
	if previous.get("private_items",{}).is_empty(): return resolve(part,previous)
	var context:=previous.duplicate(false)
	var inventory:Array=previous.get("props",[]).duplicate(false)
	var seen:={}
	for rule in part.inherit:
		if rule.field!="props" or rule.role!=destination: continue
		var source:String=rule.get("from",destination)
		for item in previous.private_items.get(source,[]):
			if rule.get("key","") not in ["",item.id]: continue
			if seen.has(item.id):
				if seen[item.id]!=source:
					var fallback:=part.duplicate(false)
					fallback.inherit=part.inherit.filter(func(entry):return entry.field!="props")
					var report:=resolve(fallback,previous)
					report.warnings.append("同一件个人道具有多个来源，沿用默认握持："+item.id)
					return report
				continue
			seen[item.id]=source
			inventory.append(item)
	context.props=inventory
	return resolve(part,context)

static func resolve(part: Dictionary, previous := {}) -> Dictionary:
	var stage: Dictionary = part.opening.duplicate(true)
	var report := {"stage":stage,"sources":{},"warnings":[],"errors":issues(stage)}
	if not report.errors.is_empty(): return report
	var actors := _actors(stage)
	var before := _actors(previous)
	var requests := []
	for rule in part.inherit:
		var dest: String = rule.get("role","")
		var src: String = rule.get("from",dest)
		var field: String = rule.field
		var key: String = rule.get("key","")
		if field == "variable": continue # runner owns the variable defaults and receipt
		if field == "patience":
			if previous.has(field):
				stage[field] = previous[field]
				report.sources[field] = "上一幕"
			continue
		if not actors.has(dest) or not before.has(src):
			report.warnings.append("没有上幕来源，沿用默认开场："+field)
			continue
		if field == "props":
			for other in requests:
				if other.key!="" and key!="" and other.key!=key: continue
				if other.src==src and other.role!=dest:
					report.warnings.append("同一演员的道具不能复制给两个人，沿用默认握持")
					return report
			requests.append({"src":src,"role":dest,"key":key})
		elif field in ["action","face","words"] and before[src].has(field):
			var value: Variant = before[src][field]
			actors[dest][field] = value.duplicate(true) if value is Array or value is Dictionary else value
			report.sources[dest+":"+field] = "上一幕"
	if requests.is_empty(): return report
	var candidate := stage.duplicate(true)
	var props := {}
	for item in candidate.props:
		props[item.id] = item
		for point in grips(item):
			for request in requests:
				if request.role == point.role and request.key in ["",item.id]: _set_grips(item,[])
	for old in previous.get("props",[]):
		var owners := grips(old)
		var mapped := []
		for grip in owners:
			for req in requests:
				if req.src==grip.role and req.key in ["",old.id]:
					mapped.append({"role":req.role,"hand":grip.hand})
					break
		if mapped.is_empty(): continue
		if mapped.size() != owners.size() or not TITLES.has(old.kind):
			report.warnings.append("共持关系不完整或道具不可用，沿用默认握持")
			return report
		if not props.has(old.id):
			props[old.id] = default_item(old.kind,old.id,actors[mapped[0].role].x)
			if old.get("personal",false): props[old.id].personal=true
			candidate.props.append(props[old.id])
		if props[old.id].get("personal",false)!=old.get("personal",false):
			report.warnings.append("道具共享方式改变，沿用本幕配置")
			return report
		if props[old.id].kind != old.kind:
			report.warnings.append("同一道具编号对应不同种类，沿用默认握持")
			return report
		props[old.id].erase("bag")
		_set_grips(props[old.id],mapped)
	var conflicts := issues(candidate)
	if not conflicts.is_empty():
		report.warnings.append("沿用默认握持："+"；".join(conflicts))
		return report
	stage.props = candidate.props
	for req in requests: report.sources[req.role+":props"] = "上一幕"
	return report
