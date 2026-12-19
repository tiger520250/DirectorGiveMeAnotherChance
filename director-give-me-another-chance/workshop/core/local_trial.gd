@tool
extends RefCounted
## Local runs operate on an already detached rehearsal copy. Asset IDs, event
## IDs and original branch IDs stay intact for coverage and drill-down.
const Schema=preload("res://workshop/core/schema.gd")
const Opening=preload("res://workshop/core/opening.gd")
const Condition=preload("res://workshop/runtime/conditions.gd")

static func selection(part:Dictionary,start:String,selected:Array) -> Array:
	var ids:=[start]
	if selected.has(start):
		for id in selected:
			if id not in ids and not Schema.find(part.events,id).is_empty(): ids.append(id)
	return ids

static func isolate(book:Dictionary,part:Dictionary,ids:Array) -> void:
	book.rules=[]
	book.entry=part.id
	part.entry=ids[0]
	part.rules=[]
	part.events=part.events.filter(func(c):return c.id in ids)
	book.acts=[part]
	book.erase("pieces")
	for event in part.events:
		for route in event.routes:
			if route.to in ids or route.to.begins_with("@"): continue
			# Never dispatch to an external event, even through an insert.
			route.to="@end"
			if route.mode=="insert": route.mode="parallel"

static func variable_label(book:Dictionary, key:String, event:Dictionary={}) -> String:
	# A fragment's local value may shadow a score with the same storage key.
	if event.get("locals",{}).has(key) or key.is_empty(): return key
	var spec:Dictionary=book.get("report",{})
	if spec.get("score","")==key:
		var label:=str(spec.get("label","")).strip_edges()
		if not label.is_empty(): return label
	var index:int=spec.get("marks",[]).find(key)
	if index>=0: return str(spec.get("mark_label","标记"))+" · 第%d项"%(index+1)
	return key

static func display(value:Variant) -> String:
	if value is float and absf(value)<9.0e15 and value==floorf(value): return str(int(value))
	if value is bool: return "开" if value else "关"
	return str(value)

static func override_value(original:Variant,input:String) -> Dictionary:
	if original is String: return {"value":input}
	if original is bool:
		if input in ["开","关","true","false"]: return {"value":input in ["开","true"]}
	elif input.is_valid_float() and is_finite(input.to_float()): return {"value":input.to_float()}
	return {"error":"请填开或关" if original is bool else "请填有效数字"}

static func requirements(book:Dictionary,part:Dictionary,ids:Array) -> Dictionary:
	var result:={"notes":[],"fields":{},"clues":{},"items":{}}
	var actors:=Opening._actors(part.opening)
	for id in ids:
		var event:=Schema.find(part.events,id)
		if event.is_empty(): continue
		var conditions:=[]
		var actions:Array=event.effects.duplicate()
		for track in event.timeline: actions.append(track.get("effect",track))
		for route in event.routes: conditions.append(route.when)
		for action in actions:
			if action.get("kind")!="npc" or action.get("value") not in ["give","receive"]: continue
			var who:String=action.get("role","") if action.value=="give" else action.get("target_role","")
			var item:=Schema.find(part.opening.props,action.get("ref",""))
			if item.is_empty():
				result.notes.append(event.name+"：交接的道具不在本幕，检查前幕继承。")
				continue
			result.items[item.id]=true
			if not Opening.grips(item).any(func(g):return g.role==who):
				var actor:String=Schema.find(book.roles,who).get("name",who)
				result.notes.append(event.name+"："+actor+"开场没拿着"+item.name+"，交接可能失败。")
		while not conditions.is_empty():
			var spec:Dictionary=conditions.pop_back()
			if spec.get("kind")=="not": continue
			conditions.append_array(spec.get("children",[]))
			var ref:String=spec.get("ref",spec.get("key",""))
			var role:String=spec.get("role","")
			match spec.get("kind"):
				"variable":
					var source:Dictionary=event.get("locals",{}) if event.get("locals",{}).has(ref) else book.variables
					if not source.has(ref):
						result.notes.append(event.name+"：没有定义「"+ref+"」。")
						continue
					var field:String=event.id if event.get("locals",{}).has(ref) else ""
					var uid:=JSON.stringify([field,ref])
					result.fields[uid]={"event":field,"key":ref,"value":source[ref],"label":variable_label(book,ref,event) if field.is_empty() else event.name+" · "+ref}
					var goal=spec.get("value",true)
					if not Condition.new(spec,{})._compare(source[ref],goal):
						var op:String={"==":"等于","!=":"不等于",">=":"至少","<=":"至多",">":"大于","<":"小于"}.get(spec.get("op","=="),"等于")
						result.notes.append(event.name+"："+variable_label(book,ref,event)+op+display(goal)+"，开场为"+display(source[ref])+"。")
				"hold_prop","hand_prop","lift_prop","take_prop","read","detail","bag":
					result.items[ref]=true
					if Schema.find(part.opening.props,ref).is_empty(): result.notes.append(event.name+"：本幕开场缺少道具，检查前幕继承。")
				"voice":
					var asset:=Schema.find(book.assets,ref)
					if asset.is_empty(): continue
					if role=="": role=asset.data.get("role","")
					for actor in actors:
						if role!="" and role!=actor: continue
						var person:String=Schema.find(book.roles,actor).get("name",actor)
						for lock in asset.data.get("locks",{}).values():
							if actors[actor].get("words",{}).get(lock.letter,{}).get(lock.clue,false): continue
							var uid:=JSON.stringify([actor,lock.letter,lock.clue])
							result.clues[uid]={"role":actor,"letter":lock.letter,"clue":lock.clue,"label":person+"读过「"+lock.clue+"」"}
	return result

static func configure(book:Dictionary,part:Dictionary,ids:Array,options:Dictionary) -> String:
	if ids.is_empty() or Schema.find(part.events,ids[0]).is_empty(): return "选中的事件已移除"
	var needs:=requirements(book,part,ids)
	for uid in options.get("values",{}):
		if not needs.fields.has(uid): continue
		var row:Dictionary=needs.fields[uid]
		var parsed:=override_value(row.value,options.values[uid])
		if parsed.has("error"): return row.label+"："+parsed.error
		if row.event=="": book.variables[row.key]=parsed.value
		else: Schema.find(part.events,row.event).locals[row.key]=parsed.value
	var actors:=Opening._actors(part.opening)
	for uid in options.get("seen",{}):
		if not needs.clues.has(uid) or not options.seen[uid]: continue
		var row:Dictionary=needs.clues[uid]
		var actor:Dictionary=actors[row.role]
		if not actor.has("words"): actor.words={}
		if not actor.words.has(row.letter): actor.words[row.letter]={}
		actor.words[row.letter][row.clue]=true
	var start:String=options.get("local_start",ids[0])
	if start not in ids: return "试演入口不在选中的片段内"
	for id in ids:
		if Schema.find(part.events,id).is_empty(): return "有事件已移除，请重新选择片段"
	isolate(book,part,ids)
	part.entry=start
	return ""
