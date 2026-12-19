@tool
extends RefCounted
## A library entry holds a small, self-contained source book. Only semantic ID
## fields are rewritten: a speech token equal to the name of a variable is text.
const S = preload("res://workshop/core/schema.gd")
const HOME := "user://workshop/fragments"
const LABEL := {"door":"入口门","role":"角色", "prop":"道具", "area":"区域", "variable":"变量", "exit":"出口", "event":"台词适用事件"}
const LOCAL := "@local"

static func _slot(slots: Dictionary, kind: String, id: String, bindings: Dictionary) -> String:
	if id.is_empty(): return id
	var key := kind+":"+id
	slots[key] = {"kind":kind,"id":id}
	return bindings.get(key,id)

static func _rewrite(row: Dictionary, slots: Dictionary, bind: Dictionary, media: Dictionary) -> void:
	for field in ["role","target_role","actor_role"]:
		if row.get(field) is String: row[field] = _slot(slots,"role",row[field],bind)
	for field in ["prop","area","letter"]:
		if row.get(field) is String: row[field] = _slot(slots,"area" if field=="area" else "prop",row[field],bind)
	var ref: String = row.get("ref","")
	if ref!="":
		match row.get("kind",""):
			"variable","add","set": row.ref = _slot(slots,"variable",ref,bind)
			"result":
				if media.has(ref): row.ref=media[ref]
				else: row.ref=_slot(slots,"prop",ref,bind)
			"npc","bag","take_prop","hold_prop","hand_prop","lift_prop","detail","read": row.ref = _slot(slots,"prop",ref,bind)
			"door": row.ref = _slot(slots,"door",ref,bind)
			"area","enter_area","leave_area": row.ref = _slot(slots,"area",ref,bind)
			"voice","face","action","recording":
				if not media.has(ref): media[ref]=ref
				row.ref = media[ref]
	for child in row.get("children",[]): _rewrite(child,slots,bind,media)

static func _walk(events: Array, assets: Array, ids: Dictionary, media: Dictionary, bind: Dictionary) -> Dictionary:
	var slots := {}
	# Pre-index clips before walking result conditions, which can precede their effect.
	for cue in events:
		for row in cue.effects+cue.timeline:
			var fx:Dictionary=row.get("effect",row)
			if fx.kind=="recording" and fx.get("ref","")!="" and not media.has(fx.ref): media[fx.ref]=fx.ref
	for cue in events:
		if cue.has("role_prompts"):
			var notes:={}
			for actor_id in cue.role_prompts:
				var recipient:=_slot(slots,"role",actor_id,bind)
				notes[recipient]=cue.role_prompts[actor_id]
			cue.role_prompts=notes
		for branch in cue.routes:
			if ids.has(branch.to): branch.to=ids[branch.to]
			elif branch.to not in S.EXITS: branch.to=_slot(slots,"exit",branch.to,bind)
			for i in branch.get("winners",[]).size():
				branch.winners[i]=_slot(slots,"role",branch.winners[i],bind)
			_rewrite(branch.when,slots,bind,media)
		for fx in cue.effects: _rewrite(fx,slots,bind,media)
		for track in cue.timeline: _rewrite(track.get("effect",track),slots,bind,media)
	for asset in assets:
		if not media.has(asset.id) or asset.kind!="line": continue
		var data: Dictionary = asset.data
		_rewrite(data,slots,bind,media)
		for lock in data.get("locks",{}).values(): _rewrite(lock,slots,bind,media)
		for i in data.get("events",[]).size():
			var origin: String = data.events[i]
			data.events[i] = ids[origin] if ids.has(origin) else _slot(slots,"event",origin,bind)
	return slots

static func capture(book: Dictionary, act: String, selection: Array, title: String) -> Dictionary:
	var part := S.find(book.acts,act)
	if title.strip_edges().is_empty(): return {"error":"先给片段起名"}
	if part.is_empty() or selection.is_empty(): return {"error":"在剧情图上框选要保存的事件"}
	var events := []
	var ids := {}
	for id in selection:
		var cue := S.find(part.events,id)
		if cue.is_empty() or ids.has(id): return {"error":"选区中的事件已变化，请重新选择"}
		if cue.has("link"): return {"error":"先解除引用再另存片段，避免循环引用"}
		for route in cue.routes:
			if route.to=="": return {"error":cue.name+" 有未连接的分支"}
		events.append(cue.duplicate(true))
		ids[id]=id
	var media := {}
	var catalog: Array = book.assets.duplicate(true)
	# A previously placed fragment owns its counters. Recover the declaration
	# from the events that actually reference it, not from an unrelated event.
	var local_values := {}
	var owners := {}
	for event in events:
		var used := _walk([event.duplicate(true)],[],ids,{}, {})
		for slot in used.values():
			if slot.kind!="variable": continue
			var key: String = slot.id
			var owner: String = ""
			if event.get("locals",{}).has(key):
				owner=event.get("scope",event.id)
				local_values[key]=event.locals[key]
			if owners.has(key) and owners[key]!=owner:
				return {"error":"选区内有不同来源的同名变量「"+key+"」，请分别保存片段或先改名"}
			owners[key]=owner
	var slots := _walk(events,catalog,ids,media,{})
	var assets := []
	for id in media:
		var asset := S.find(catalog,id)
		if asset.is_empty(): return {"error":"素材已移除："+id}
		assets.append(asset)
	for slot in slots.values():
		var source := {}
		match slot.kind:
			"role": source = S.find(book.roles,slot.id)
			"prop","area","door":
				source = S.find(part.opening.get(slot.kind+"s",[]),slot.id)
				slot.type=source.get("kind","")
			"variable":
				var values: Dictionary = local_values if local_values.has(slot.id) else book.variables
				if values.has(slot.id):
					source={"name":slot.id}
					slot.initial=values[slot.id]
			_:
				for p in book.acts:
					source=S.find(p.events,slot.id)
					if not source.is_empty(): break
		if source.is_empty(): return {"error":LABEL[slot.kind]+"已移除："+slot.id}
		slot.name=source.get("name",slot.id)
	return {"error":"","version":1,"id":S.uid("piece"),"title":title.strip_edges(),"book":book.id,
		"act":act,"events":events,"assets":assets,"slots":slots,"entry":part.entry if ids.has(part.entry) else selection[0]}

static func options(book: Dictionary, part: Dictionary, slot: Dictionary) -> Dictionary:
	var result := {}
	match slot.kind:
		"variable":
			result[LOCAL]="片段内独立 · "+str(slot.initial)
			for key in book.variables:
				if typeof(book.variables[key])==typeof(slot.initial) or (S.numeric(slot.initial) and S.numeric(book.variables[key])): result[key]=key
		"exit","event":
			if slot.kind=="exit": result={"@end":"演出结束","@fail":"失败结束","@return":"返回主线"}
			for p in book.acts:
				for cue in p.events: result[cue.id]=p.name+"  ›  "+cue.name
		_:
			var rows: Array = book.roles if slot.kind=="role" else part.opening.get(slot.kind+"s",[])
			for row in rows:
				if slot.kind=="prop" and slot.type!=row.kind: continue
				result[row.id]=row.get("name",row.id)
				if slot.kind=="prop": result[row.id]+=" · 舞台位置 %d"%roundi(row.x)
	return result

static func original(book: Dictionary, piece: Dictionary) -> Dictionary:
	if piece.book!=book.id: return {"error":"跨剧本请使用独立复制"}
	return capture(book,piece.act,piece.events.map(func(e): return e.id),piece.title)

static func _build(piece: Dictionary, keys: Dictionary, bind: Dictionary, scene: String, offset: Vector2, link: String) -> Dictionary:
	var events: Array = piece.events.duplicate(true)
	var assets: Array = piece.assets.duplicate(true)
	var locals := {}
	var mapped := bind.duplicate()
	for name in piece.slots:
		var slot: Dictionary = piece.slots[name]
		if slot.kind=="variable" and bind.get(name)==LOCAL:
			locals[slot.id]=slot.initial
			mapped[name]=slot.id
	_walk(events,assets,keys.events,keys.assets,mapped)
	for cue in events:
		var src: String = cue.id
		cue.id=keys.events[src]
		cue.scene=scene
		cue.pos=[cue.pos[0]+offset.x,cue.pos[1]+offset.y]
		cue.erase("scope")
		cue.erase("locals")
		if not locals.is_empty():
			cue.scope=keys.scope
			cue.locals=locals.duplicate()
		if link!="":
			cue.link=link
			cue.source=src
		for branch in cue.routes:
			if not keys.routes.has(branch.id): keys.routes[branch.id]=S.uid("branch")
			branch.id=keys.routes[branch.id]
	for asset in assets:
		asset.id=keys.assets[asset.id]
		if link!="": asset.link=link
	return {"events":events,"assets":assets,"entry":keys.events[piece.entry]}

static func _validate(book: Dictionary, part: Dictionary, piece: Dictionary, bindings: Dictionary) -> Dictionary:
	for cue in piece.events:
		var seen:={}
		for branch in cue.routes:
			var recipients:={}
			for winner in branch.get("winners",[]):
				var key:String="role:"+winner
				var actor:String=bindings.get(key,"")
				if actor=="": continue
				if recipients.has(actor) or S.find(book.roles,actor).get("control")!="player": return {"error":"获胜名单需要不同的玩家角色","slot":key}
				recipients[actor]=true
		for source in cue.get("role_prompts",{}):
			var slot_id:String="role:"+source
			var recipient:String=bindings.get(slot_id,"")
			if recipient=="": continue
			if seen.has(recipient): return {"error":"同一事件的两条个人提示不能交给同一角色","slot":slot_id}
			if S.find(book.roles,recipient).get("control")!="player": return {"error":"个人提示需要绑定玩家角色","slot":slot_id}
			seen[recipient]=true
	var private_names := {}
	for name in piece.slots:
		var slot: Dictionary = piece.slots[name]
		if slot.kind=="variable" and bindings.get(name)==LOCAL: private_names[slot.id]=true
	for name in piece.slots:
		var slot: Dictionary = piece.slots[name]
		if slot.kind=="variable" and private_names.has(bindings.get(name,"")):
			return {"error":"此变量与片段内独立变量同名，请换一个全剧变量","slot":name}
		if not options(book,part,slot).has(bindings.get(name,"")):
			return {"error":"请绑定"+LABEL[slot.kind]+"「"+slot.name+"」","slot":name}
	return {"error":""}

# Materialise links as ordinary cues so playing never requires opening the
# library. Document.commit refreshes every linked copy in the same undo step.
static func place(book: Dictionary, act: String, scene: String, piece: Dictionary, bindings: Dictionary, linked := false) -> Dictionary:
	var draft := book.duplicate(true)
	var part := S.find(draft.acts,act)
	if S.find(part.get("scenes",[]),scene).is_empty(): return {"error":"找不到目标场"}
	if linked: piece=original(book,piece)
	if piece.error!="": return piece
	var problem := _validate(book,part,piece,bindings)
	if problem.error!="": return problem
	var keys := {"events":{},"routes":{},"assets":{},"scope":S.uid("scope")}
	var left := INF
	var top := INF
	var start := 48.0
	for cue in part.events:
		if cue.scene==scene: start=maxf(start,cue.pos[1]+240.0+cue.routes.size()*34)
	for cue in piece.events:
		keys.events[cue.id]=S.uid("cue")
		left=minf(left,cue.pos[0])
		top=minf(top,cue.pos[1])
	for asset in piece.assets: keys.assets[asset.id]=S.uid(asset.kind)
	var tag := S.uid("link") if linked else ""
	var built := _build(piece,keys,bindings,scene,Vector2(48-left,start-top),tag)
	part.events.append_array(built.events)
	draft.assets.append_array(built.assets)
	if linked:
		if not draft.has("pieces"): draft.pieces={}
		draft.pieces[tag]={"name":piece.title,"act":act,"scene":scene,"source":piece.act,
			"ids":keys,"bind":bindings.duplicate(),"entry":built.entry}
	return {"error":"","book":draft,"entry":built.entry,"link":tag,"ids":keys}

static func detach(book: Dictionary, tag: String) -> void:
	if not book.get("pieces",{}).has(tag): return
	for part in book.acts:
		for cue in part.events:
			if cue.get("link")==tag:
				cue.erase("link")
				cue.erase("source")
	for asset in book.assets:
		if asset.get("link")==tag: asset.erase("link")
	book.pieces.erase(tag)

static func impact(book: Dictionary, id: String) -> Dictionary:
	var result := {}
	for record in book.get("pieces",{}).values():
		if record.ids.events.has(id) or record.ids.assets.has(id):
			result[record.entry]=S.find(book.acts,record.act).get("name","？")+"  ›  "+record.name
	return result

static func refresh(book: Dictionary) -> void:
	for tag in book.get("pieces",{}):
		var record: Dictionary=book.pieces[tag]
		var part := S.find(book.acts,record.act)
		var keys: Dictionary=record.ids
		var dest := {}
		for cue in part.get("events",[]):
			if cue.get("link")==tag: dest[cue.id]=cue
		if dest.is_empty():
			detach(book,tag)
			continue
		var piece := capture(book,record.source,keys.events.keys(),record.name)
		if piece.error!="":
			record.error=piece.error
			continue
		if not dest.has_all(keys.events.values()):
			record.error="部分引用事件已移除，解除引用后可单独编辑"
			continue
		for name in piece.slots:
			var slot: Dictionary=piece.slots[name]
			if not record.bind.has(name) and options(book,part,slot).has(slot.id): record.bind[name]=slot.id
		var problem := _validate(book,part,piece,record.bind)
		if problem.error!="":
			record.error=problem.error
			continue
		record.erase("error")
		for asset in piece.assets:
			if not keys.assets.has(asset.id): keys.assets[asset.id]=S.uid(asset.kind)
		var built := _build(piece,keys,record.bind,record.scene,Vector2.ZERO,tag)
		for cue in built.events:
			var target: Dictionary=dest[cue.id]
			cue.pos=target.pos
			target.clear()
			target.merge(cue)
		for asset in built.assets:
			var old := S.find(book.assets,asset.id)
			if old.is_empty(): book.assets.append(asset)
			elif old.get("link")==tag:
				old.clear()
				old.merge(asset)
		# Keep removed dependencies as independent assets if other scenes use them.
		for old in book.assets:
			if old.get("link")==tag and S.find(built.assets,old.id).is_empty():
				old.erase("link")
				keys.assets.erase(keys.assets.find_key(old.id))

static func save_piece(piece: Dictionary, folder := HOME) -> String:
	if piece.error!="": return piece.error
	var path := ProjectSettings.globalize_path(folder)
	if DirAccess.make_dir_recursive_absolute(path)!=OK: return "无法打开片段库"
	var file := path.path_join(S.uid("piece")+".json")
	var text := JSON.stringify(piece,"",false,true)
	if text.to_utf8_buffer().size()>S.MAX_BYTES: return "片段超过 8 MiB"
	var out := FileAccess.open(file,FileAccess.WRITE)
	if not out: return "无法写入片段库"
	out.store_string(text)
	out.close()
	return "" if FileAccess.get_sha256(file)==text.sha256_text() else "片段写入不完整"

static func library(folder := HOME) -> Array:
	var path := ProjectSettings.globalize_path(folder)
	var result := []
	if not DirAccess.dir_exists_absolute(path): return result
	for file in DirAccess.get_files_at(path):
		if file.get_extension()!="json": continue
		var stream := FileAccess.open(path.path_join(file),FileAccess.READ)
		if not stream or stream.get_length()>S.MAX_BYTES: continue
		var json := JSON.new()
		if json.parse(stream.get_as_text())!=OK: continue
		var p = json.data
		if not p is Dictionary or p.get("version")!=1 or p.get("error")!="": continue
		if not p.has_all(["id","title","book","act","entry"]) or not p.get("slots") is Dictionary: continue
		if not p.get("events") is Array or not p.get("assets") is Array: continue
		var probe := S.blank()
		probe.acts[0].events=p.events
		probe.assets=p.assets
		if S.structure(probe)!="" or S.find(p.events,p.entry).is_empty(): continue
		result.append(p)
	result.sort_custom(func(a,b): return a.title<b.title)
	return result
