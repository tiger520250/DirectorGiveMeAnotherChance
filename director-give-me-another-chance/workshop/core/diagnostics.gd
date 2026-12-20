@tool
extends RefCounted
## Errors carry stable IDs, so diagnostics can open a card even after a reorder.
const Lines = preload("res://workshop/core/lines.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Opening = preload("res://workshop/core/opening.gd")
var rows := []
var roles := {}
var items := {}
var assets := {}
var events := {}
var owners := {}
var variables := {}
var acts := {}
var branches := {}
var here := ""
var cue := ""
var links := {}
var has_end := false
var timed_show := false
var errors := 0
var scope_rule:=""
var _editor:=""
var global_rule:=false
var rule_targets:={}

func issue(text: String, warning := false) -> void:
	if not warning: errors+=1
	if rows.size()>=256: return
	var row:={"act":here,"event":cue,"warning":warning,"text":text}
	if _editor!="": row.editor=_editor
	if scope_rule!="":
		row.rule=scope_rule
		row.global_rule=global_rule
	rows.append(row)

func _register(index: Dictionary, data: Dictionary, label: String) -> void:
	if index.has(data.id): issue(label+"编号重复："+str(data.get("name",data.id)))
	index[data.id] = data

func _inherit_issue(part:Dictionary, target:String, detail:String) -> void:
	var count:=rows.size()
	var person:String=roles.get(target,{}).get("name",target)
	issue(part.name+" · "+person+" · 接续上一幕："+detail)
	if rows.size()>count and Opening._actors(part.opening).has(target): rows.back().opening_actor=target

func _check_inheritance(part:Dictionary) -> void:
	var assigned:={}
	var requested:={}
	var cast:=Opening._actors(part.opening)
	for rule in part.inherit:
		if not rule is Dictionary or rule.get("field") not in ["variable","patience","props","action","words","face"]:
			issue(part.name+"：接续设置无效")
			continue
		if rule.field=="patience": continue
		var key:String=str(rule.get("key",""))
		if rule.field=="variable":
			if not variables.has(key): issue(part.name+"：接续的剧本变量不存在："+key)
			continue
		var target:String=str(rule.get("role",""))
		var source:String=str(rule.get("from",target))
		if not cast.has(target) or not roles.has(target):
			_inherit_issue(part,target,"本幕没有这个演员")
			continue
		if not roles.has(source):
			_inherit_issue(part,target,"请重新选择上幕角色")
			continue
		if rule.field!="props": continue
		if key!="" and (not items.has(key) or not Opening.Registry.lookup(items[key].kind) or not Opening.Registry.lookup(items[key].kind).portable()):
			_inherit_issue(part,target,"请重新选择接续的道具："+key)
			continue
		var chosen:Dictionary=assigned.get(target,{})
		var claims:Dictionary=requested.get(source,{})
		if chosen.has(key) or chosen.has("") or (key=="" and not chosen.is_empty()):
			_inherit_issue(part,target,"接续范围重复，请为每件道具只保留一条设置")
		elif claims.has(key) or claims.has("") or (key=="" and not claims.is_empty()):
			_inherit_issue(part,target,"上幕角色「"+roles[source].name+"」的同一件道具不能交给两人")
		chosen[key]=true
		claims[key]=true
		assigned[target]=chosen
		requested[source]=claims

func scan(book: Dictionary) -> Array:
	rule_targets.clear()
	scope_rule=""
	global_rule=false
	rows = []
	roles = {}
	items = {}
	assets = {}
	events = {}
	owners = {}
	branches = {}
	acts = {}
	links = {}
	here = ""
	cue = ""
	has_end = false
	errors = 0
	var problem := Schema.structure(book)
	if problem!="":
		issue(problem)
		return rows
	variables = book.variables
	timed_show=book.get("show_seconds",0)>0
	var report_error:=preload("res://workshop/core/curtain_report.gd").validate(book.get("report",{}),variables)
	if report_error!="": issue(report_error)
	if book.title.strip_edges()=="": issue("请填写剧名")
	if book.mode not in ["story","coop","race"]: issue("不认识的剧本类型")
	var players := 0
	for actor in book.roles:
		_register(roles,actor,"角色")
		if actor.control=="player": players+=1
		elif actor.control!="npc": issue("未知的角色控制方式："+actor.name)
	if book.min_players<1 or book.min_players>book.max_players or book.max_players>players: issue("真人数与可选角色数量不符")
	for asset in book.assets: _register(assets,asset,"素材")
	for part in book.acts:
		here = part.id
		_register(acts,part,"幕")
		var scenes := {}
		for scene in part.scenes: _register(scenes,scene,"场")
		for event in part.events:
			cue = event.id
			_register(events,event,"事件")
			owners[cue] = here
			links[cue] = []
			if not scenes.has(event.scene): issue("所属场次不存在")
			if event.seconds<0: issue("演出时限不能为负数")
			for recipient in event.get("role_prompts",{}):
				if roles.get(recipient,{}).get("control")!="player": issue("个人提示没有对应的玩家角色，请修改或删除")
		cue = ""
		if owners.get(part.entry)!=part.id: issue("本幕缺少有效的入口事件")
		for actor in part.opening.actors:
			if not roles.has(actor.role): issue("开场演员未绑定："+str(actor.role))
			for kind in ["action","face"]:
				if actor.get(kind,"")!="" and assets.get(actor[kind],{}).get("kind")!=kind: issue("开场动作或表情不存在")
		for prop in part.opening.props:
			items[prop.id]=prop
			if prop.get("bag","")!="" and roles.get(prop.bag,{}).get("control")!="player": issue("挎包需要绑定玩家角色")
			if prop.get("personal",false):
				for grip in Opening.grips(prop):
					if roles.get(grip.role,{}).get("control")!="player": issue("个人道具的开场持有者必须是玩家角色")
		for gate in part.opening.get("gates",[]):
			if gate.name.strip_edges()=="": issue("请给挑战门命名")
			if roles.has(gate.id) or items.has(gate.id) or not Schema.find(part.opening.get("areas",[])+part.opening.get("doors",[])+part.opening.get("beams",[]),gate.id).is_empty(): issue("挑战门编号与舞台对象冲突")
			var goals:=preload("res://workshop/core/challenge_gates.gd").refs(gate)
			for i in goals.size():
				var gate_issue:=preload("res://workshop/core/challenge_gates.gd").asset_issue(assets.get(goals[i],{}))
				if gate_issue!="":
					var count:=rows.size()
					issue("%s · 第 %d 步：%s"%[gate.name,i+1,gate_issue])
					if rows.size()>count: rows.back().opening_gate=gate.id
		for beam in part.opening.get("beams",[]):
			if beam.name.strip_edges()=="": issue("请给低梁命名")
			if roles.has(beam.id) or items.has(beam.id) or not Schema.find(part.opening.get("areas",[])+part.opening.get("doors",[]),beam.id).is_empty(): issue("低梁编号与舞台对象冲突")
		for door in part.opening.get("doors",[]):
			if door.name.strip_edges()=="" or roles.has(door.id) or items.has(door.id) or not Schema.find(part.opening.get("areas",[]),door.id).is_empty(): issue("入口门缺少名称或编号重复")
			for actor in part.opening.actors:
				if not door.get("open",false) and absf(actor.x-door.x-24.5)<60: issue("请把「%s」移到门框两侧，别站在门中间"%roles.get(actor.role,{}).get("name",actor.role))
		for area in part.opening.get("areas",[]):
			if area.name.strip_edges()=="": issue("请给判定区域命名")
			if roles.has(area.id) or items.has(area.id): issue("区域编号和演员或道具冲突")
		var patience=part.opening.get("patience",0)
		if typeof(patience) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(patience) or patience<0 or patience>100: issue("导演耐心应在 0 到 100 之间")
		for message in Opening.issues(part.opening): issue(message)
	# Collect all props before validating references: a branch may loop back to an earlier act.
	for part in book.acts:
		here=part.id
		_check_inheritance(part)
	here = ""
	for asset in assets.values():
		if asset.kind=="recording":
			var clip_problem:=preload("res://workshop/core/recording.gd").validate(asset.data)
			if clip_problem!="": issue(asset.name+"："+clip_problem)
		if asset.kind!="line": continue
		var data: Dictionary = asset.data
		var failure := Lines.issue(data)
		if failure!="":
			issue(asset.name+"："+failure)
			continue
		if data.get("role","")!="" and not roles.has(data.role): issue(asset.name+"：没有对应演员")
		for event in data.get("events",[]):
			if not events.has(event): issue(asset.name+"：事件已删除")
		for rule in data.get("locks",{}).values():
			if items.get(rule.letter,{}).get("kind")!="Letter": issue(asset.name+"：未找到解锁用的信件")
			else: _check_clue(rule.clue)
	if not acts.has(book.entry): issue("请指定有效的开演幕")
	for route in book.rules: _rule(route,true)
	for part in book.acts:
		here = part.id
		for route in part.rules: _rule(route,false)
		for event in part.events:
			cue = event.id
			variables = book.variables.duplicate()
			variables.merge(event.get("locals",{}),true)
			if event.routes.is_empty(): issue("没有后续分支，演出可能停在这里",true)
			_games.clear()
			for branch in event.routes:
				_editor=str(branch.get("id","")) if branch is Dictionary else ""
				_branch(branch,event.seconds)
			_editor="effects"
			for effect in event.effects: _effect(effect)
			_editor="timeline"
			for track in event.timeline:
				if not track is Dictionary or not Schema.numeric(track.get("at")) or track.at<0: issue("时间轴缺少有效时间")
				else: _effect(track.get("effect",track))
			_editor=""
		variables = book.variables
		cue = ""
	for record in book.get("pieces",{}).values():
		if record.has("error"):
			here = record.act
			cue = record.entry
			issue(record.name+"："+record.error)
	cue = ""
	here = ""
	if not has_end: issue("未设置谢幕或失败出口",true)
	if acts.has(book.entry):
		var todo := [acts[book.entry].entry]
		var reached := {}
		var visited_acts:={}
		while not todo.is_empty():
			var key: String = todo.pop_back()
			if reached.has(key): continue
			reached[key] = true
			var owner:String=owners.get(key,"")
			if not visited_acts.has(owner):
				visited_acts[owner]=true
				todo.append_array(rule_targets.get(owner,[]))
			todo.append_array(links.get(key,[]))
		for key in events:
			if reached.has(key): continue
			here = owners[key]
			cue = key
			issue("主线未连到「"+events[key].name+"」，请检查是否由额外规则触发",true)
	return rows

func _rule(route:Variant,whole:bool) -> void:
	_games.clear()
	var saved:=here
	global_rule=whole
	scope_rule=str(route.get("id","")) if route is Dictionary else ""
	_branch(route,0)
	if route is Dictionary and route.get("to") is String and route.get("when") is Dictionary:
		var mapping=route.get("by_act",{})
		if not mapping is Dictionary or (not whole and route.has("by_act")):
			issue("只有全剧规则可以逐幕指定去向")
		else:
			for id in mapping:
				if not acts.has(id): issue("逐幕去向引用了已删除的幕")
			for id in (acts.keys() if whole else [saved]):
				here=id
				var dest=mapping.get(id,route.to)
				if dest=="": continue
				if mapping.has(id) and (not dest is String or owners.get(dest)!=id):
					issue("请选择本幕的反应事件，或将本幕停用")
					continue
				if mapping.has(id) and (route.has("winners") or route.when.get("kind")=="show_timeout"): issue("整场超时或胜负出口不能改连幕内事件")
				if route.get("mode")!="jump" and (dest in ["@end","@fail","@return"] or owners.get(dest)!=id):
					issue("插入和并行需要本幕的反应事件，请逐幕指定或停用")
				if events.has(dest):
					if not rule_targets.has(id): rule_targets[id]=[]
					rule_targets[id].append(dest)
				_check_presence(route.when,acts[id].opening,0)
	here=saved
	scope_rule=""
	global_rule=false

func _check_presence(test:Variant,layout:Dictionary,depth:int) -> void:
	if depth>31 or not test is Dictionary: return
	for field in ["role","target_role"]:
		var actor=test.get(field,"")
		if actor!="" and roles.has(actor) and not layout.actors.any(func(a):return a.role==actor):
			issue("本幕缺少演员「%s」，请安排出场或停用规则"%roles[actor].name)
	var kind=test.get("kind","")
	var table:String=""
	if kind in ["take_prop","hold_prop","lift_prop","detail","read","bag","hand_prop"]: table="props"
	elif kind=="door": table="doors"
	elif kind=="area": table="areas"
	var ref=test.get("ref","")
	if table!="" and ref is String and ref!="" and Schema.find(layout.get(table,[]),ref).is_empty(): issue("本幕没有规则所需的舞台对象，请重新绑定或停用规则")
	if test.get("children") is Array:
		for sub in test.children: _check_presence(sub,layout,depth+1)

func _branch(route: Variant, limit: float) -> void:
	if route is Dictionary and route.get("when") is Dictionary and route.when.get("kind")=="show_timeout":
		if route.get("to") not in ["@end","@fail"] or route.get("mode","jump")!="jump": issue("整场时间到时请直接连接谢幕或失败出口")
	if not route is Dictionary or not route.has_all(["id","when","mode","to"]) or not route.to is String:
		issue("分支资料不完整")
		return
	_register(branches,route,"分支")
	if route.mode not in ["jump","insert","parallel"]: issue("未知的分支处理方式")
	if route.has("winners"):
		if route.to!="@end" or route.mode!="jump": issue("获胜名单只能用于跳转到谢幕的分支")
		if not route.winners is Array: issue("获胜名单格式不正确")
		else:
			for id in route.winners:
				if not id is String or roles.get(id,{}).get("control")!="player": issue("获胜名单中有无效的玩家角色")
				elif route.winners.count(id)>1: issue("同一位角色不能重复获胜")
	if route.to in ["@end","@fail"]: has_end=true
	elif route.to!="@return":
		if not events.has(route.to): issue("分支没有连到有效事件")
		elif here!="" and owners[route.to]!=here and route.mode!="jump": issue("跨幕分支只能跳转")
		elif cue!="": links[cue].append(route.to)
	for field in ["priority","cooldown","limit"]:
		if route.has(field) and not Schema.numeric(route[field]): issue("分支优先级、冷却或次数无效")
	_condition(route.when,limit,0)

func _check_clue(clue: Variant) -> void:
	if not clue is String:
		issue("阅读目标应为文字")
		return
	var letter := preload("res://props/letter.gd").new()
	var found := false
	for line in letter.lines:
		if line.contains(clue): found = true
	letter.free()
	if not found: issue("信件正文没有「"+clue+"」")

var _games := {}

func _condition(test: Variant, limit: float, depth: int) -> void:
	if depth>31 or not test is Dictionary or not test.get("kind") is String:
		issue("条件格式不完整或嵌套太深")
		return
	if test.get("role","")!="" and not roles.has(test.role): issue("条件没有有效演员")
	var ref = test.get("ref","")
	var seconds = test.get("seconds",0)
	if not Schema.numeric(seconds) or seconds<0:
		issue("条件保持时间无效")
		return
	match test.kind:
		"all","any","not","sequence","each":
			if test.kind=="sequence" and not Schema.valid_attempts(test): issue("允许失误次数需为 0 到 999 的整数，请检查重试选项")
			if not test.get("children") is Array or test.children.is_empty() or (test.kind=="not" and test.children.size()!=1): issue("组合条件缺少有效子条件")
			else:
				for sub in test.children: _condition(sub,limit,depth+1)
		"bag":
			if test.get("value","completed") not in ["opened","completed","cancelled"]: issue("请选择挎包交互结果")
			var stored=false
			for act in acts.values():
				if here!="" and act.id!=here: continue
				for prop in act.opening.props:
					if prop.id==ref and prop.get("bag","")!="" and test.get("role","") in ["",prop.bag]: stored=true
			if not stored: issue("未在指定角色的挎包中找到道具，请检查开场位置")
		"door":
			if test.get("value","completed") not in ["opened","completed","cancelled"]: issue("请选择门的交互结果")
			if not ref is String or not acts.values().any(func(p): return (here=="" or p.id==here) and not Schema.find(p.opening.get("doors",[]),ref).is_empty()): issue("请在开场布置中添加对应的入口门")
		"support","close_to":
			if not roles.has(test.get("target_role","")) or test.get("role","")==test.get("target_role"): issue("请选择另一位演员作为目标")
		"area":
			if not ref is String or ref=="": issue("请选择判定区域")
			elif here!="" and Schema.find(acts[here].opening.get("areas",[]),ref).is_empty(): issue("本幕没有这个区域，请重新选择")
			elif here=="" and not acts.values().any(func(part): return not Schema.find(part.opening.get("areas",[]),ref).is_empty()): issue("全剧找不到目标区域")
		"hand_prop":
			if not preload("res://workshop/core/hand_pose.gd").NAMES.has(test.get("value")): issue("请选择持物手势")
			if not items.has(ref) or not Opening.Registry.lookup(items[ref].kind) or not Opening.Registry.lookup(items[ref].kind).one_hand() or (here!="" and Schema.find(acts[here].opening.props,ref).is_empty()): issue("本幕未布置对应的单手道具")
		"take_prop","hold_prop","lift_prop","read","detail":
			if test.kind=="read" and test.get("value","")!="": _check_clue(test.value)
			if test.kind=="read" and items.get(ref,{}).get("kind")!="Letter": issue("目标道具没有读信特写")
			if items.has(ref):
				var data := Opening.Registry.lookup(items[ref].kind)
				if test.kind=="detail":
					var game = test.get("game","")
					if not data or not data.closeup_scene: issue("目标道具没有特写")
					elif not game is String or not data.scene_for(game): issue("这个道具不支持所选的特写玩法")
					elif _games.has(ref) and _games[ref]!=game: issue("同一事件的同一道具只能选一种玩法。请分成两个事件。")
					else: _games[ref] = game
				if test.kind in ["take_prop","hold_prop","lift_prop"] and data and not data.portable(): issue("目标道具不能拿起")
			if not items.has(ref): issue("请选择存在的道具")
			elif here!="" and Schema.find(acts[here].opening.props,ref).is_empty(): issue("本幕未布置目标道具，请检查继承或添加缺少道具的分支",true)
		"action","face","voice":
			if assets.get(ref,{}).get("kind")!=("line" if test.kind=="voice" else test.kind): issue("分支未引用有效的动作、表情或台词")
			elif test.kind in ["action","face"]:
				var asset:Dictionary=assets[ref]
				var data:=preload("res://workshop/assets/catalog.gd").expand(asset)
				var duration=test.get("seconds",data.get("seconds",0))
				if Schema.numeric(duration) and limit>0 and duration>limit:
					issue("「%s」要保持 %s 秒，超过事件的 %s 秒时限。请检查超时分支或缩短保持时间。"%[asset.name,str(duration),str(limit)],true)
				elif Schema.numeric(data.get("threshold")) and data.threshold>=98:
					issue("「%s」要求至少 %s 分，容错很小。建议先亲自试演。"%[asset.name,str(data.threshold)],true)
		"variable":
			if not variables.has(ref): issue("未定义变量："+str(ref))
		"timeout":
			if limit<=0 and seconds<=0: issue("超时分支没有设置时限",true)
		"show_timeout":
			if not timed_show: issue("请在剧本资料设置整场限时")
		"auto","fall","result","aside","noise": pass
		_: issue("不支持的触发条件："+str(test.kind))

func _effect(effect: Variant) -> void:
	if not effect is Dictionary or not effect.get("kind") is String:
		issue("演出指令无效")
		return
	if effect.get("role","")!="" and not roles.has(effect.role): issue("指令没有有效演员")
	if effect.kind in ["add","set"] and not variables.has(effect.get("ref")): issue("指令引用了未定义的变量")
	if effect.kind=="music" and effect.get("value") not in ["overture","practice","score","score_b",""]: issue("请使用内置舞台配乐")
	if effect.kind=="light" and effect.get("value") not in ["warm","blue","dark","dim","cool"]: issue("未选择有效灯光")
	if effect.kind=="add" and (not Schema.numeric(effect.get("value")) or not Schema.numeric(variables.get(effect.get("ref")))): issue("只能对数值变量增减")
	if effect.kind=="set" and variables.has(effect.get("ref")):
		var initial = variables[effect.ref]
		var value = effect.get("value")
		if typeof(initial)!=typeof(value) and not (Schema.numeric(initial) and Schema.numeric(value)): issue("变量和目标值类型不符")
	if effect.kind=="npc":
		var actor: String=effect.get("role","")
		var target: String=effect.get("target_role","")
		if roles.get(actor,{}).get("control")!="npc": issue("请选择执行任务的 NPC")
		if not roles.has(target) or actor==target: issue("请选择另一位演员作为目标")
		if not preload("res://workshop/core/gestures.gd").supported(effect.get("value")): issue("未知的演员任务")
		if effect.get("value") in ["give","receive"]:
			var source:String=target if effect.value=="receive" else actor
			var prop := Schema.find(acts[here].opening.props,effect.get("ref",""))
			if prop.is_empty() or not Opening.Registry.lookup(prop.kind) or not Opening.Registry.lookup(prop.kind).one_hand(): issue("请指定本幕的一件单手道具")
			elif prop.get("personal",false): issue("NPC 交接需要全场共用的道具")
			elif prop.get("bag","")!=source and not Opening.grips(prop).any(func(p): return p.role==source): issue("开场未持有这件道具，记得先安排交接或无法交付的分支",true)
	if effect.kind=="recording":
		if not roles.has(effect.get("role")): issue("请指定回放演员")
		if assets.get(effect.get("ref"),{}).get("kind")!="recording": issue("请选择可用的录制表演")
	if effect.kind not in ["recording","npc","applause","sigh","say","light","music","add","set"]: issue("当前舞台不支持指令："+effect.kind)
