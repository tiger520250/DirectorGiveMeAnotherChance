@tool
extends RefCounted
const Registry = preload("res://props/core/prop_registry.gd")
const S=preload("res://workshop/core/schema.gd")
const Practice=preload("res://workshop/core/rehearsal.gd")
var options:={}
var source:=""
var part_id:=""

func reset(w) -> void:
	options={"role":"","props":{}}
	source=w.doc.book.id
	part_id=w.act_id

const Local=preload("res://workshop/core/local_trial.gd")
var local_draft:={}
var local_act:=""
var local_book:=""

func stage_local(w,ids:Array,base:Dictionary) -> void:
	local_draft=base.duplicate(true)
	local_draft.local_ids=ids
	local_draft.values={}
	local_draft.seen={}
	if not local_draft.has("props"): local_draft.props={}
	local_act=w.act_id
	local_book=w.doc.book.id
	w._inspect("local_trial")

func _wrap(w,text:String) -> void:
	var label:Label=w._label(w.props,text,w.GOLD,16)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING

func local_settings(w) -> void:
	var b:Dictionary=w.doc.book
	var part:=S.find(b.acts,w.act_id)
	if local_book!=b.id or local_act!=w.act_id or part.is_empty() or local_draft.get("local_ids",[]).is_empty() or w.key!=local_draft.local_ids[0]:
		w._inspect("practice")
		return
	var ids:Array=local_draft.local_ids
	var needs:=Local.requirements(b,part,ids)
	var box:Control=w.props
	w._label(box,"局部试演 · %d 个事件"%ids.size(),w.MINT,19)
	var titles:=PackedStringArray()
	for id in ids:
		var cue:=S.find(part.events,id)
		if cue.is_empty():
			_wrap(w,"有事件已移除，请重新框选。")
			return
		titles.append(cue.name)
	if ids.size()==1: _wrap(w,"只演「"+titles[0]+"」。")
	else: _wrap(w,"只演选中的事件，离开这段剧情时收场。")
	if ids.size()>1:
		var starts:={}
		for id in ids: starts[id]=S.find(part.events,id).name
		w._option("入口事件",starts,local_draft.get("local_start",w.key),func(id):local_draft.local_start=id)
	for note in needs.notes: _wrap(w,note)
	if not needs.clues.is_empty(): _wrap(w,"有台词需要先读信。可临时勾选：")
	for uid in needs.clues:
		var toggle:=CheckBox.new()
		toggle.text=needs.clues[uid].label
		toggle.custom_minimum_size.y=40
		toggle.button_pressed=local_draft.seen.has(uid)
		toggle.toggled.connect(func(on):
			if on: local_draft.seen[uid]=true
			else: local_draft.seen.erase(uid))
		box.add_child(toggle)
	for uid in needs.fields:
		var field:Dictionary=needs.fields[uid]
		var label:String="临时设置 · "+field.label
		if field.value is bool:
			w._option(label,{"":"原值 · "+Local.display(field.value),"开":"开","关":"关"},local_draft.values.get(uid,""),func(v):
				if v=="": local_draft.values.erase(uid)
				else: local_draft.values[uid]=v)
		else:
			w._label(box,label)
			var edit:=LineEdit.new()
			edit.custom_minimum_size.y=40
			if field.value is float or field.value is int: edit.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
			edit.text=local_draft.values.get(uid,Local.display(field.value))
			edit.text_changed.connect(func(v):
				if v==Local.display(field.value): local_draft.values.erase(uid)
				else: local_draft.values[uid]=v)
			box.add_child(edit)
	var cast:={}
	for actor in part.opening.actors: cast[actor.role]=S.find(b.roles,actor.role).get("name",actor.role)
	for item in part.opening.props:
		if needs.items.has(item.id) and Registry.lookup(item.kind).portable(): _item_control(w,item,cast,local_draft)
	w._button(box,"开始局部试演",w._preview.bind("cue",local_draft),true)
	w._button(box,"按原稿从幕首演起",w._preview.bind("act"))
	w._button(box,"还原临时设置",stage_local.bind(w,ids,{}))
	_wrap(w,"临时修改只用于本次试演，记为辅助。")

func _item_control(w,item:Dictionary,cast:Dictionary,settings:Dictionary,host:Control=null) -> void:
	var holders:=PackedStringArray()
	for grip in Local.Opening.grips(item):
		var person:String=cast.get(grip.role,grip.role)
		holders.append(person+" · "+("右手" if int(grip.hand)==0 else "左手"))
	var initial:="、".join(holders) if not holders.is_empty() else ("包里" if item.get("bag","")!="" else "舞台上")
	var choices:={"":"原稿 · "+initial,"drop":"放在舞台上"}
	var refs:={"drop":{"owner":"","hand":0}}
	for role in cast:
		if role=="": continue
		for side in (1 if Registry.lookup(item.kind).required_hands==2 else 2):
			var code:=str(role)+":"+str(side)
			choices[code]=cast[role]+" · "+("双手" if Registry.lookup(item.kind).required_hands==2 else ["右手","左手"][side])
			refs[code]={"owner":role,"hand":side}
	var current: String=refs.find_key(settings.props[item.id]) if settings.props.has(item.id) and refs.values().has(settings.props[item.id]) else ""
	w._option(item.name,choices,current,func(code):
		if code=="": settings.props.erase(item.id)
		else: settings.props[item.id]=refs[code],host if host else w.props)

func show_settings(w) -> void:
	if source!=w.doc.book.id or part_id!=w.act_id: reset(w)
	var b: Dictionary=w.doc.book
	var part:=S.find(b.acts,w.act_id)
	var box:Control=w.props
	w._label(box,"本次试演 · "+part.name,w.MINT,19)
	var cast:={"":"默认演员"}
	for actor in part.opening.actors: cast[actor.role]=S.find(b.roles,actor.role).get("name",actor.role)
	w._option("我来扮演",cast,options.role,func(id): options.role=id)
	w._label(box,"只影响本次试演，不改变正式演出。",w.GOLD,16)
	var items:Array=part.opening.props.filter(func(item): return Registry.lookup(item.kind).portable())
	if not items.is_empty():
		var choices:=VBoxContainer.new()
		var fold:Button=w._button(box,"道具起始位置  ·  %d 件  ▾"%items.size(),func(): choices.visible=not choices.visible)
		fold.toggle_mode=true
		fold.name="PropSettings"
		box.add_child(choices)
		choices.hide()
		for item in items:
			_item_control(w,item,cast,options,choices)
	w._button(box,"按此设置试演本幕",w._preview.bind("act",options),true)
	if w.key!="": w._button(box,"从选中事件试演",w._preview.bind("cue",options))
	w._button(box,"自由试演 · 不触发剧情",func():
		var opts:=options.duplicate(true)
		opts.free=true
		w._preview("free",opts))
	w._button(box,"还原试演设置",func(): reset(w); w._inspect("practice"))
	var note: Label=w._label(box,"想保留现场布置？暂停后选择「写回项目」。")
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING

func show_report(w) -> void:
	var report:Dictionary=w.graph.checks
	var box:Control=w.props
	w._label(box,"试演记录",w.MINT,19)
	if report.is_empty():
		w._label(box,"当前稿件还没有试演记录。")
		return
	var history=preload("res://workshop/core/trial_history.gd")
	var tally:Dictionary=history.tally(w.doc.book,report)
	w._label(box,"自然触发 %d / %d · 仅辅助 %d"%[tally.natural,tally.total,tally.assisted],w.MINT,17)
	if tally.total>0:
		var meter:=ProgressBar.new()
		meter.show_percentage=false
		meter.custom_minimum_size.y=9
		meter.max_value=tally.total
		meter.value=tally.natural
		meter.add_theme_stylebox_override("fill",preload("res://workshop/ui/workshop_skin.gd").plate(w.MINT,w.MINT,0,0))
		box.add_child(meter)
	for row in history.rows(w.doc.book):
		if report.natural.has(row.id): continue
		var caption:String=("辅助" if report.assisted.has(row.id) else "未试")+" · "+row.label
		var go:Button=w._button(box,caption,w._show_problem.bind(row))
		go.clip_text=true
		go.tooltip_text=caption
		go.alignment=HORIZONTAL_ALIGNMENT_LEFT
	if tally.total>0 and tally.natural==tally.total: w._label(box,"所有分支与规则均已自然触发。")
	w._button(box,"清除本稿记录",func():
		if history.clear(w.doc.book)!=OK:
			w._note("本地记录未能清除，请稍后重试。",true)
			return
		w.reports.erase(Practice.fingerprint(w.doc.book))
		w.unsaved_reports.erase(Practice.fingerprint(w.doc.book))
		w._refresh_later())
