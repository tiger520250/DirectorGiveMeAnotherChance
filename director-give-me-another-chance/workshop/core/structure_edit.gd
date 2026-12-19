@tool
extends RefCounted
## 大纲编辑只返回独立草稿。调用方预览影响后用一次 commit 提交。
const S=preload("res://workshop/core/schema.gd")
const D=preload("res://workshop/core/diagnostics.gd")
const Pieces=preload("res://workshop/core/fragments.gd")

static func rows(book:Dictionary,kind:String,part:String) -> Array:
	match kind:
		"role": return book.roles
		"act": return book.acts
		"scene": return S.find(book.acts,part).get("scenes",[])
	return []

static func reorder(book:Dictionary,kind:String,part:String,id:String,step:int) -> Dictionary:
	var draft:=book.duplicate(true)
	var list:=rows(draft,kind,part)
	var at:=list.find(S.find(list,id))
	if at<0 or abs(step)!=1 or at+step<0 or at+step>=list.size(): return {}
	var entry=list.pop_at(at)
	list.insert(at+step,entry)
	return draft

static func _result(old:Dictionary,draft:Dictionary,note:String) -> Dictionary:
	var issue:=S.structure(draft)
	if issue!="": return {"error":issue}
	Pieces.refresh(draft)
	for item in draft.get("pieces",{}).values():
		if item.has("error"): return {"error":item.name+"："+item.error}
	var scan:=D.new()
	var known:={}
	for row in scan.scan(old):
		if not row.warning:
			var k:String=str([row.act,row.event,row.text])
			known[k]=known.get(k,0)+1
	for row in scan.scan(draft):
		if row.warning: continue
		var k:String=str([row.act,row.event,row.text])
		if known.get(k,0)>0:
			known[k]-=1
			continue
		var act:=S.find(draft.acts,row.act)
		var target:=S.find(act.get("events",[]),row.event)
		return {"error":"请先处理「%s」：%s"%[target.get("name",act.get("name","剧本资料")),row.text],"location":row}
	return {"book":draft,"error":"","note":note}

static func _uses_actor(c:Dictionary,id:String) -> bool:
	if c.get("role")==id or c.get("target_role")==id: return true
	for child in c.get("children",[]):
		if _uses_actor(child,id): return true
	return false

static func attendance(book:Dictionary,part:String,id:String,on:bool) -> Dictionary:
	var draft:=book.duplicate(true)
	var act:=S.find(draft.acts,part)
	var person:=S.find(draft.roles,id)
	if act.is_empty() or person.is_empty(): return {"error":"请重新选择幕与角色"}
	var cast:Array=act.opening.actors
	var present:=cast.filter(func(a):return a.role==id)
	if on==(not present.is_empty()): return {"error":"登场状态没有变化"}
	if on:
		var limit:=preload("res://workshop/core/stage_span.gd").width(act.opening)-190
		for area in act.opening.get("areas",[]):
			if area.get("finish",false) and person.control=="player": limit=minf(limit,area.x-area.w/2-1)
		var place:=minf(752,limit)
		for offset in range(0,int(limit),24):
			var candidate:=190.0+offset
			if candidate>limit: break
			if not cast.any(func(a):return absf(candidate-a.x)<190):
				place=candidate
				break
		cast.append(S.actor(id,place))
		return _result(book,draft,"已安排「%s」登场。"%person.name)
	if id in act.get("swap",[]): return {"error":"请先修改本幕换角。"}
	for event in act.events:
		var used:bool=event.get("role_prompts",{}).has(id)
		for branch in event.routes:
			if _uses_actor(branch.when,id): used=true
		for fx in event.effects+event.timeline:
			if _uses_actor(fx.get("effect",fx),id): used=true
		if used: return {"error":"「%s」仍需要这名演员，请先改指派。"%event.name,"location":{"act":part,"event":event.id}}
	for obj in act.opening.props:
		if obj.get("bag")==id or preload("res://workshop/core/opening.gd").grips(obj).any(func(g):return g.role==id): return {"error":"先把「%s」移交或放回舞台。"%obj.get("name",obj.kind)}
	act.inherit=act.inherit.filter(func(r):return r.get("role")!=id)
	cast.erase(present.front())
	return _result(book,draft,"「%s」本幕不出场。移除本幕的站位、戏服、姿势和接续设置，其他幕保留。"%person.name)

static func merge_scene(book:Dictionary,part:String,id:String,target:String) -> Dictionary:
	var draft:=book.duplicate(true)
	var act:=S.find(draft.acts,part)
	var source:=S.find(act.get("scenes",[]),id)
	var dest:=S.find(act.get("scenes",[]),target)
	if source.is_empty() or dest.is_empty() or id==target: return {"error":"本幕至少要保留一场"}
	var moved:=[]
	var top:=INF
	var bottom:=0.0
	for event in act.events:
		if event.scene==target: bottom=maxf(bottom,event.pos[1]+200+event.routes.size()*40)
		if event.scene==id:
			top=minf(top,event.pos[1])
			moved.append(event)
	for event in moved:
		event.scene=target
		event.pos[1]+=maxf(0,bottom-top)
	for link in draft.get("pieces",{}).values():
		if link.act==part and link.scene==id: link.scene=target
	act.scenes.erase(source)
	return _result(book,draft,"移除「%s」，将 %d 个事件并入「%s」。使用目标场布景，保留原有连线。"%[source.name,moved.size(),dest.name])

static func drop_act(book:Dictionary,id:String,target:String) -> Dictionary:
	var draft:=book.duplicate(true)
	var source:=S.find(draft.acts,id)
	var dest:=S.find(draft.acts,target)
	if source.is_empty() or dest.is_empty() or id==target: return {"error":"请选择要保留的幕"}
	var removed:={}
	for ev in source.events: removed[ev.id]=true
	for link in draft.get("pieces",{}).values():
		if link.source==id or link.act==id: return {"error":"请先解除片段关联：「"+link.name+"」"}
	draft.acts.erase(source)
	var intro:bool=draft.entry==id
	if intro: draft.entry=target
	var routes:Array=draft.rules.duplicate()
	for act in draft.acts:
		routes.append_array(act.rules)
		for event in act.events: routes.append_array(event.routes)
	var incoming:=0
	for row in routes:
		if row.has("by_act"): row.by_act.erase(id)
		if not removed.has(row.to): continue
		if dest.entry=="": return {"error":"请先给目标幕设置入口事件"}
		row.to=dest.entry
		incoming+=1
	for asset in draft.assets:
		if asset.kind!="line" or asset.data.get("events",[]).is_empty(): continue
		var keep:Array=asset.data.events.filter(func(e):return not removed.has(e))
		if keep.is_empty(): return {"error":"「%s」只在待删幕可说。请先重新指定台词时机，避免变成全剧可用。"%asset.name}
		asset.data.events=keep
	var note:="删除「%s」及其中 %d 场、%d 个事件。"%[source.name,source.scenes.size(),source.events.size()]
	if intro: note+="改从「%s」开演。"%dest.name
	if incoming: note+="%d 条指向本幕的分支将改连「%s」的入口。"%[incoming,dest.name]
	return _result(book,draft,note)

# 只写有身份语义的槽。绝不替换台词正文、变量或同名资产。
static func _role_fields(row:Dictionary,id:String,target:String) -> int:
	var edits:=0
	for field in ["role","target_role","actor_role"]:
		if row.get(field)==id:
			row[field]=target
			edits+=1
	for child in row.get("children",[]): edits+=_role_fields(child,id,target)
	return edits

static func drop_role(book:Dictionary,id:String,target:String) -> Dictionary:
	var draft:=book.duplicate(true)
	var role:=S.find(draft.roles,id)
	var dest:=S.find(draft.roles,target)
	if role.is_empty() or id==target or draft.roles.size()<=1: return {"error":"至少保留一名玩家角色"}
	if target!="" and (dest.is_empty() or dest.control!=role.control): return {"error":"请指定同类角色来接替"}
	draft.roles.erase(role)
	var people:int=draft.roles.filter(func(r):return r.control=="player").size()
	if people==0: return {"error":"至少保留一名玩家角色"}
	var edits:=0
	var routes:Array=draft.rules.duplicate()
	for act in draft.acts:
		if id in act.get("swap",[]): return {"error":act.name+"：请先取消或修改换角"}
		var stage:Dictionary=act.opening
		var has_other:bool=stage.actors.any(func(a):return a.role==target)
		for actor in stage.actors.duplicate():
			if actor.role==id:
				if has_other or target=="": stage.actors.erase(actor)
				else: actor.role=target
		for item in stage.props:
			for field in ["owner","bag"]:
				if item.get(field)==id:
					item[field]=target
					edits+=1
			for grip in item.get("grips",[]): edits+=_role_fields(grip,id,target)
		var inherited:={}
		for rule in act.inherit:
			if rule.field in ["action","face","props","words"]:
				edits+=_role_fields(rule,id,target)
				if rule.get("from")==id:
					rule.from=target
					edits+=1
				var slot:=[rule.field,rule.get("role",""),rule.get("key","")]
				if inherited.has(slot): return {"error":act.name+"：接替后继承设置冲突，请先调整接续上一幕"}
				inherited[slot]=true
		routes.append_array(act.rules)
		for cue in act.events:
			var notes:Dictionary=cue.get("role_prompts",{})
			if notes.has(id):
				if notes.has(target) and notes[target]!=notes[id]: return {"error":cue.name+"：两人的专属提示不同，请先修改"}
				notes[target]=notes[id]
				notes.erase(id)
				edits+=1
			for fx in cue.effects+cue.timeline: edits+=_role_fields(fx.get("effect",fx),id,target)
			routes.append_array(cue.routes)
	for route in routes:
		edits+=_role_fields(route.when,id,target)
		if id in route.get("winners",[]):
			route.winners.erase(id)
			if target not in route.winners: route.winners.append(target)
			edits+=1
	for asset in draft.assets:
		if asset.kind=="line": edits+=_role_fields(asset.data,id,target)
	for link in draft.get("pieces",{}).values():
		for slot in link.bind:
			if str(slot).begins_with("role:") and (link.bind[slot]==id or slot=="role:"+id): return {"error":"先修改片段绑定或解除关联：「"+link.name+"」"}
	if edits>0 and target=="": return {"error":"还有 %d 处使用「%s」，请指定接替者或先解除引用。"%[edits,role.name]}
	var note:="移除「%s」的角色与出场配置。"%role.name
	if edits: note+="%d 处指派改由「%s」接替，优先保留接替者的开场设置。"%[edits,dest.name]
	if draft.max_players>people:
		draft.max_players=people
		draft.min_players=mini(draft.min_players,people)
		note+="真人上限改为 %d。"%people
	return _result(book,draft,note)
