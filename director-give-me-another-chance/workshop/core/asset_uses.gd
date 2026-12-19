@tool
extends RefCounted
## 只追踪素材槽，变量名、台词正文和同名道具不能算作引用。
static func _mentions(row:Dictionary,id:String) -> bool:
	if row.get("kind","") in ["voice","action","face","recording","result"] and row.get("ref","")==id: return true
	for child in row.get("children",[]):
		if _mentions(child,id): return true
	return false

static func _rules(result:Array,rows:Array,id:String,act:Dictionary) -> void:
	for i in rows.size():
		if _mentions(rows[i].when,id):
			var caption:String="全剧" if act.is_empty() else act.name
			result.append({"act":act.get("id",""),"rule":rows[i].id,"global_rule":act.is_empty(),"event":"","label":caption+" › 规则 %d"%(i+1)})

static func collect(book:Dictionary,id:String) -> Array:
	var result:=[]
	_rules(result,book.rules,id,{})
	for act in book.acts:
		_rules(result,act.rules,id,act)
		for actor in act.opening.actors:
			if id in [actor.get("action",""),actor.get("face","")]:
				var role:=preload("res://workshop/core/schema.gd").find(book.roles,actor.role)
				result.append({"act":act.id,"object":actor.role,"label":act.name+" › 开场 · "+role.get("name",actor.role)})
		for gate in act.opening.get("gates",[]):
			if id in preload("res://workshop/core/challenge_gates.gd").refs(gate): result.append({"act":act.id,"object":gate.id,"label":act.name+" › "+gate.name})
		for cue in act.events:
			var used:bool=cue.routes.any(func(r): return _mentions(r.when,id))
			for fx in cue.effects+cue.timeline:
				if _mentions(fx.get("effect",fx),id): used=true
			if used: result.append({"act":act.id,"event":cue.id,"label":act.name+" › "+cue.name})
	return result
