@tool
extends RefCounted
## Rehearsal options operate on a copy. Return only the selected design data,
## never a serialized actor, timeline, or running scene.
const S=preload("res://workshop/core/schema.gd")
const Opening=preload("res://workshop/core/opening.gd")
const Score=preload("res://workshop/assets/scorer.gd")
const Catalog=preload("res://workshop/assets/catalog.gd")
const FIELDS:={"x":"演员站位","action":"当前姿势","face":"当前表情","items":"道具位置与持有者","variables":"变量初值"}

static func prepare(original: Dictionary, act: String, options: Dictionary) -> Dictionary:
	var book:=original.duplicate(true)
	var part:=S.find(book.acts,act if act!="" else book.entry)
	if part.is_empty(): return {"error":"找不到试演幕"}
	var cast:=Opening._actors(part.opening)
	var key:String=options.get("role","")
	if key!="" and not cast.has(key): return {"error":"该角色未在本幕登场"}
	for item in part.opening.props:
		if not options.get("props",{}).has(item.id): continue
		var choice:Dictionary=options.props[item.id]
		item.erase("grips")
		item.erase("bag")
		item.owner=choice.owner
		item.hand=choice.hand
	var problems:=Opening.issues(part.opening)
	if not problems.is_empty(): return {"error":problems[0]}
	if options.has("local_ids"):
		var issue:=preload("res://workshop/core/local_trial.gd").configure(book,part,options.local_ids,options)
		if issue!="": return {"error":issue}
	if options.get("free",false):
		book.rules=[]
		part.rules=[]
		var empty:=S.event(part.scenes[0].id,"自由试演")
		part.events=[empty]
		part.entry=empty.id
	return {"error":"","book":book}

static func collect(play, selected: Array) -> Dictionary:
	if not play.preview: return {}
	var out:={"book":play.book.id,"act":play.act.id,"role":play.input_role(),"values":{}}
	var actor=play.stage.pointer.body
	for field in selected:
		match field:
			"x": out.values.x=actor.rig.position.x
			"action","face": out.values[field]=Catalog.capture(field,actor)
			"variables": out.values.variables=play.runner.variables.duplicate(true)
			"items":
				out.values.items=[]
				var held:Dictionary=play._capture()
				for item in play.act.opening.props:
					if not play.items.has(item.id): continue
					var prop=play.items[item.id]
					var state:=S.find(held.props,item.id)
					var points:=Opening.grips(state) if not state.is_empty() else []
					out.values.items.append({"id":item.id,"x":prop.position.x,"y":prop.position.y,"grips":points})
	return out

static func merge_into(book: Dictionary, result: Dictionary) -> Dictionary:
	if result.get("book")!=book.id or not result.get("values") is Dictionary: return {"error":"未找到对应的试演原稿"}
	var next:=book.duplicate(true)
	var part:=S.find(next.acts,result.get("act",""))
	if part.is_empty(): return {"error":"目标幕已移除"}
	var actor:Dictionary=Opening._actors(part.opening).get(result.get("role"),{})
	var values:Dictionary=result.values
	if values.is_empty(): return {"error":"请选择需要保留的项目"}
	for key in values:
		var v=values[key]
		if key in ["x","action","face"] and actor.is_empty(): return {"error":"演员未在这一幕登场"}
		match key:
			"x":
				if not S.numeric(v): return {"error":"演员站位无效"}
				actor.x=v
			"face","action":
				if not v is Dictionary: return {"error":"素材格式有误"}
				var issue:=Score.validate(key,Catalog._indices(v))
				if issue!="": return {"error":issue}
				var id:=S.uid(key)
				next.assets.append({"id":id,"name":part.name+" · "+FIELDS[key],"kind":key,"data":v.duplicate(true)})
				actor[key]=id
			"variables":
				if not v is Dictionary: return {"error":"变量格式有误"}
				for name in v:
					if not next.variables.has(name): return {"error":"原变量已移除"}
					var initial=next.variables[name]
					if typeof(initial)!=typeof(v[name]) and not (S.numeric(initial) and S.numeric(v[name])): return {"error":"变量类型已变更"}
					next.variables[name]=v[name]
			"items":
				if not v is Array: return {"error":"道具数据无效"}
				for row in v:
					if not row is Dictionary or not S.numeric(row.get("x")) or not S.numeric(row.get("y")) or not row.get("grips") is Array: return {"error":"道具位置无效"}
					var item:=S.find(part.opening.props,row.get("id",""))
					if item.is_empty(): return {"error":"道具已移除"}
					for grip in row.grips:
						if not grip is Dictionary or not grip.has_all(["role","hand"]): return {"error":"握持数据不完整"}
					Opening._set_grips(item,row.grips)
					if row.grips.is_empty():
						item.x=row.x
						item.y=row.y
			_: return {"error":"未开放的写回项目"}
	var issues:=Opening.issues(part.opening)
	if not issues.is_empty(): return {"error":issues[0]}
	return {"error":"","book":next}

static func fingerprint(book: Dictionary) -> String:
	var data:=book.duplicate()
	data.erase("revision")
	# Godot 重新打开 JSON 后会将整数读为浮点数。用保存后再读出的表示计算键。
	var normalized=JSON.parse_string(JSON.stringify(data,"",true,true))
	return JSON.stringify(normalized,"",true,true).sha256_text()
