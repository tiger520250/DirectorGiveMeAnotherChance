@tool
extends RefCounted
const Registry = preload("res://props/core/prop_registry.gd")
## Uses the same document history and form controls as the host workbench.
const Schema = preload("res://workshop/core/schema.gd")
const EFFECTS := {"recording":"播放录制","npc":"演员任务","applause":"零星掌声","sigh":"导演叹气","say":"舞台台词","light":"调整灯光","music":"切换配乐","set":"设置变量","add":"增减数值"}
const OPS := {"==":"等于","!=":"不等于",">":"大于",">=":"至少","<":"小于","<=":"至多"}
const MUSIC := {"overture":"开场曲","practice":"排练室","score":"演出配乐一","score_b":"演出配乐二","":"静音"}
const LABELS := {"warm":"暖光","blue":"月光","dark":"暗场"}

static func _keys(b: Dictionary, number_only:=false) -> Dictionary:
	var options := {"":"请选择变量"}
	for name in b.variables:
		if number_only and not (b.variables[name] is int or b.variables[name] is float): continue
		options[name]=name
	return options

static func _edit_value(w,b,obj,key,caption,initial) -> void:
	if initial is bool: w._toggle(caption,b,obj,key)
	elif initial is String: w._field(caption,b,obj,key)
	else: w._number(caption,b,obj,key,-1000000,1000000,0.1)

static func variables(w,b: Dictionary) -> void:
	w._label(w.props,"剧本变量",w.MINT,20)
	w._button(w.props,"谢幕单 · 公开成绩",w._inspect.bind("report_config"))
	var field := LineEdit.new()
	field.placeholder_text = "变量名，例如：掌声次数"
	field.custom_minimum_size.y = 42
	w.props.add_child(field)
	var types := OptionButton.new()
	for label in ["数值","开关","文字"]: types.add_item(label)
	w.props.add_child(types)
	w._button(w.props,"＋ 新建变量",func():
		var key := field.text.strip_edges()
		if key=="" or b.variables.has(key) or key.length()>32:
			w._note("变量名需为 1 至 32 字，且不能重复",true)
			return
		b.variables[key]=[0,false,""][types.selected]
		w.doc.commit(b),true)
	for name in b.variables:
		w.props.add_child(HSeparator.new())
		w._label(w.props,name,w.GOLD,18)
		_edit_value(w,b,b.variables,name,"初始值",b.variables[name])
		w._button(w.props,"删除变量",func():
			w._ask("删除「"+name+"」？引用它的事件将在剧本检查中标出。",func():
				b.variables.erase(name)
				if b.has("report"):
					if b.report.get("score")==name: b.report.erase("score")
					b.report.get("marks",[]).erase(name)
				for part in b.acts: part.inherit = part.inherit.filter(func(r): return r.field!="variable" or r.get("key")!=name)
				w.doc.commit(b)))

static func inheritance(w,b: Dictionary,part: Dictionary) -> void:
	if b.variables.is_empty(): return
	w._label(w.props,"从上一幕保留",w.MINT)
	for name in b.variables:
		var box := CheckBox.new()
		box.text = name
		box.button_pressed = part.inherit.any(func(r): return r.field=="variable" and r.get("key")==name)
		box.toggled.connect(func(on):
			part.inherit=part.inherit.filter(func(r): return r.field!="variable" or r.get("key")!=name)
			if on: part.inherit.append({"field":"variable","key":name})
			w.doc.commit(b))
		w.props.add_child(box)

static func variable_ref(w,b: Dictionary,entry: Dictionary,condition: bool) -> void:
	var adding: bool = entry.kind=="add"
	var key: String = entry.get("ref","")
	var cue := preload("res://workshop/core/schema.gd").find(w._act(b).events,w.key)
	var values: Dictionary=b.variables.duplicate()
	values.merge(cue.get("locals",{}),true)
	var options:=_keys({"variables":values},adding)
	for name in b.variables:
		if options.has(name): options[name]=preload("res://workshop/core/local_trial.gd").variable_label(b,name,cue)
	for local in cue.get("locals",{}):
		if options.has(local): options[local]=local+" · 片段内"
	w._option("变量",options,key,func(v):
		entry.ref=v
		entry.value=1 if adding else values.get(v,0)
		if condition: entry.op="=="
		w.doc.commit(b))
	if not values.has(key):
		w._button(w.props,"管理变量",w._inspect.bind("variables"))
		return
	var initial = values[key]
	if condition:
		var available := OPS if initial is int or initial is float else {"==":"等于","!=":"不等于"}
		w._option("比较方式",available,entry.get("op","=="),func(v): entry.op=v; w.doc.commit(b))
	_edit_value(w,b,entry,"value","增减量" if adding else "目标值",initial)

static func recording_guard(rows:Array) -> String:
	return JSON.stringify(rows,"",true).sha256_text()

# One fingerprint per displayed group. Hash the saved rows before sorting or
# converting legacy flat timeline entries; the studio may return much later.
static func group_guard(w,cue:Dictionary,list:String) -> String:
	var rows:Array=cue[list]
	for row in rows:
		var fx:Dictionary=row.get("effect",row) if list=="timeline" else row
		if fx.get("kind")=="recording":
			var part:=Schema.find(w.doc.book.acts,w.act_id)
			var original:=Schema.find(part.get("events",[]),cue.id)
			return recording_guard(original.get(list,[]))
	return ""

static func effect(w,b: Dictionary,fx: Dictionary,cue:Dictionary,list:String,index:int,guard:String) -> void:
	w._option("执行",EFFECTS,fx.kind,func(v):
		fx.clear()
		fx.kind=v
		if v=="recording": fx.role=b.roles[0].id
		if v=="npc":
			fx.value="approach"
			for role in b.roles:
				if role.control=="npc" and not fx.has("role"): fx.role=role.id
				if role.control=="player" and not fx.has("target_role"): fx.target_role=role.id
		if v=="light": fx.value="warm"
		if v=="music": fx.value="practice"
		if v=="say": fx.value=""
		w.doc.commit(b))
	match fx.kind:
		"recording":
			w._option("演员",w._names(b.roles),fx.get("role",""),func(v): fx.role=v; w.doc.commit(b))
			var clips:={"":"请选择录制"}
			clips.merge(w._names(b.assets.filter(func(a): return a.kind=="recording")))
			w._option("录制",clips,fx.get("ref",""),func(v): fx.ref=v; w.doc.commit(b))
			w._button(w.props,"录制表演",w._record_here.bind(w.act_id,cue.id,list,index,guard))
		"npc": task(w,b,fx)
		"set","add": variable_ref(w,b,fx,false)
		"say":
			var speakers := {"":"台下提示"}
			var on_stage := preload("res://workshop/core/opening.gd")._actors(w._act(b).opening)
			for actor in b.roles:
				if on_stage.has(actor.id): speakers[actor.id]=actor.name
			w._option("说话人",speakers,fx.get("role",""),func(v): fx.role=v; w.doc.commit(b))
			w._field("台词",b,fx,"value")
		"music": w._option("曲目",MUSIC,fx.get("value","practice"),func(v): fx.value=v; w.doc.commit(b))
		"light": w._option("灯色",LABELS,fx.get("value","warm"),func(v): fx.value=v; w.doc.commit(b))

static func timeline(w,b: Dictionary,cue: Dictionary) -> void:
	w._button(w.props,"‹ 返回事件",w._inspect.bind("event"))
	w._label(w.props,"时间轴 · "+cue.name,w.MINT,19)
	var rows: Array = cue.timeline
	var guard:=group_guard(w,cue,"timeline")
	var indexes := range(rows.size())
	indexes.sort_custom(func(a,z): return a<z if rows[a].at==rows[z].at else rows[a].at<rows[z].at)
	var max_time := 0.0
	for index in indexes:
		var row: Dictionary = rows[index]
		max_time=maxf(max_time,row.at)
		w.props.add_child(HSeparator.new())
		w._label(w.props,"第 %.1f 秒" % row.at,w.GOLD,18)
		w._number("触发时间",b,row,"at",0,3600,0.1)
		if not row.has("effect"):
			var source := row.duplicate(true)
			source.erase("at")
			var at: float = row.at
			row.clear()
			row.at=at
			row.effect=source
		effect(w,b,row.effect,cue,"timeline",index,guard)
		w._button(w.props,"移除此时间点",func(): rows.remove_at(index); w.doc.commit(b))
	w._button(w.props,"＋ 添加时间点",func():
		rows.append({"at":minf(max_time+1,3600),"effect":{"kind":"applause"}})
		w.doc.commit(b),true)

static func task(w,b: Dictionary,fx: Dictionary) -> void:
	var cast := {"":"请选择 NPC"}
	var recipients := {"":"请选择另一位演员"}
	for actor in b.roles:
		if actor.control=="npc": cast[actor.id]=actor.name
		if actor.id!=fx.get("role"): recipients[actor.id]=actor.name
	if cast.size()==1:
		w._button(w.props,"先添加 NPC 角色",w._inspect.bind("book"))
		return
	w._option("谁来做",cast,fx.get("role",""),func(v): fx.role=v; w.doc.commit(b))
	var tasks:Dictionary=preload("res://workshop/core/gestures.gd").TASKS.duplicate()
	tasks.merge(preload("res://workshop/core/gestures.gd").LABELS)
	w._option("任务",tasks,fx.value,func(v): fx.value=v; fx.erase("ref"); w.doc.commit(b))
	w._option({"give":"交给谁","receive":"从谁手中接过","follow":"跟着谁"}.get(fx.value,"面向谁" if fx.value!="approach" else "走向谁"),recipients,fx.get("target_role",""),func(v): fx.target_role=v; w.doc.commit(b))
	if fx.value in ["give","receive"]:
		var props := {"":"请选择手持道具"}
		for item in w._act(b).opening.props:
			if Registry.lookup(item.kind).one_hand() and not item.get("personal",false): props[item.id]=item.name+" · %d"%item.x
		w._option("接过" if fx.value=="receive" else "递出",props,fx.get("ref",""),func(v): fx.ref=v; w.doc.commit(b))
	w._label(w.props,"持续跟随到本段结束，用「走近演员」判断距离" if fx.value=="follow" else "分支可选择「任务结果」",w.MINT)

static func report_config(w,b: Dictionary) -> void:
	w._button(w.props,"‹ 剧本变量",w._inspect.bind("variables"))
	w._label(w.props,"谢幕单",w.MINT,20)
	w._label(w.props,"只公开选中的成绩，所有演员可见。",w.GOLD,14)
	var config=b.get("report",{})
	var error:=preload("res://workshop/core/curtain_report.gd").validate(config,b.variables)
	if error!="":
		w._label(w.props,error,w.GOLD,15)
		w._button(w.props,"清除谢幕单",func(): b.erase("report");w.doc.commit(b))
		return
	b.report=config
	var options:={"":"不显示分数"}
	var flags:=[]
	for key in b.variables:
		if b.variables[key] is bool: flags.append(key)
		elif typeof(b.variables[key]) in [TYPE_FLOAT,TYPE_INT]: options[key]=key
	w._option("计分变量",options,config.get("score",""),func(v): config.score=v;w.doc.commit(b))
	if config.get("score","")!="":
		w._field("分数标题（最多六字）",b,config,"label")
		w._number("满分（0 隐藏）",b,config,"total",0,99999)
	if flags.is_empty():
		w._label(w.props,"添加开关变量后可标出漏拍等编号。",w.MINT,14)
		return
	w._field("编号标题（例如：漏拍）",b,config,"mark_label")
	w._label(w.props,"按勾选顺序编号，谢幕时列出开启的项。",w.MINT,14)
	var marks:Array=config.get("marks",[])
	for key in flags:
		var box:=CheckBox.new()
		box.button_pressed=key in marks
		box.text=(str(marks.find(key)+1)+" · " if box.button_pressed else "")+key
		box.custom_minimum_size.y=42
		box.disabled=not box.button_pressed and marks.size()>=24
		box.toggled.connect(func(on):
			if on: marks.append(key)
			else: marks.erase(key)
			config.marks=marks
			w.doc.commit(b))
		w.props.add_child(box)

static func swap_options(w,b:Dictionary,part:Dictionary) -> void:
	var roles:={}
	for entry in b.roles:
		if entry.control=="player" and part.opening.actors.any(func(actor): return actor.role==entry.id): roles[entry.id]=entry.name
	if part.has("swap"):
		var pair:Array=part.swap
		w._label(w.props,"本幕对调 · %s ↔ %s"%[roles.get(pair[0],"缺失"),roles.get(pair[1],"缺失")],w.MINT,16).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		w._button(w.props,"恢复原选角",func(): part.erase("swap"); w.doc.commit(b))
		return
	if b.mode=="race" or roles.size()<2: return
	var toggle:=CheckButton.new()
	toggle.text="本幕交换角色"
	w.props.add_child(toggle)
	var box:=VBoxContainer.new()
	w.props.add_child(box)
	box.hide()
	toggle.toggled.connect(box.set_visible)
	var original=w.props
	w.props=box
	var pair:=[roles.keys()[0],roles.keys()[1]]
	w._option("原角色",roles,pair[0],func(value): pair[0]=value)
	w._option("与谁对调",roles,pair[1],func(value): pair[1]=value)
	w._label(box,"本幕按新身份表演，下一幕默认恢复选角。",w.MINT,14).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	w._button(box,"确认对调",func():
		if pair[0]==pair[1]: w._note("请选择两个不同角色",true);return
		part.swap=pair.duplicate()
		w.doc.commit(b))
	w.props=original
