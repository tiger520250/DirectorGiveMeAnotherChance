@tool
extends RefCounted
## 只分配空缺的玩家槽；剧情 NPC 保留自己的指令和录制。
static func solo(book:Dictionary) -> Dictionary:
	var choices:={}
	if book.min_players>1: return choices
	for candidate in book.roles:
		if candidate.control!="player": continue
		if book.get("mode","")=="race":
			choices[candidate.id]=candidate.name
			continue
		var valid:=true
		for role in book.roles:
			if role.id!=candidate.id and role.control=="player" and not role.substitute:
				valid=false
				break
		if valid: choices[candidate.id]=candidate.name
	return choices

static func vacant(book:Dictionary,local:String,remote:String,preview:bool) -> Array:
	var result:=[]
	if book.get("mode","")=="race": return result
	for role in book.roles:
		if role.control!="player" or role.id in [local,remote]: continue
		if role.substitute or preview: result.append(role.id)
	return result

## 只裁剪本次演出的副本，作者原稿与剧情中的角色引用保持完整。
static func seat_competitors(book:Dictionary,local:String,remote:String) -> void:
	if book.get("mode","")!="race": return
	var absent:={}
	for role in book.roles:
		if role.control=="player" and role.id not in [local,remote]: absent[role.id]=true
	if absent.is_empty(): return
	var scopes:=[book]
	for part in book.acts:
		scopes.append(part)
		scopes.append_array(part.events)
		var stage:Dictionary=part.opening
		stage.actors=stage.actors.filter(func(actor): return not absent.has(actor.role))
		var kept:=[]
		for item in stage.props:
			if absent.has(item.get("bag","")): continue
			var owners:=preload("res://workshop/core/opening.gd").grips(item)
			if owners.any(func(point): return absent.has(point.role)):
				# 共抬少一人时，箱子落在预设位置；缺席者随身物不出场。
				if not owners.any(func(point): return not absent.has(point.role)): continue
				preload("res://workshop/core/opening.gd")._set_grips(item,[])
			kept.append(item)
		stage.props=kept
	for scope in scopes:
		for route in scope.get("routes",scope.get("rules",[])):
			if route.has("winners"):
				route.winners=route.winners.filter(func(id): return not absent.has(id))
			_trim_personal_group(route.when,absent)

## “分别完成”只看参赛者。明确指名的其他条件不能因缺席自动成功。
static func _trim_personal_group(condition:Dictionary,absent:Dictionary) -> void:
	if condition.get("kind")=="each":
		var active:Array=condition.get("children",[]).filter(func(c): return not absent.has(c.get("role","")))
		if not active.is_empty(): condition.children=active
	for child in condition.get("children",[]): _trim_personal_group(child,absent)

## A swap is local to this act, not an accumulated change to the lobby seats.
static func on_stage(part:Dictionary,seat:String) -> String:
	var pair:Array=part.get("swap",[])
	if pair.size()==2 and seat in pair: return pair[1-pair.find(seat)]
	return seat

static func swap_problem(book:Dictionary,part:Dictionary) -> String:
	if not part.has("swap"): return ""
	var pair=part.swap
	if book.mode=="race": return "竞赛中不能对调选手"
	if not pair is Array or pair.size()!=2 or pair[0]==pair[1]: return "请选择两名不同的换角演员"
	for key in pair:
		if not key is String: return "换角对象无效"
		var found:=false
		for role in book.roles:
			if role.id==key and role.control=="player": found=true
		if not found: return "换角对象须是可由玩家扮演的角色"
		if not part.opening.actors.any(func(a): return a.role==key): return "换角角色未在本幕出场"
	return ""
