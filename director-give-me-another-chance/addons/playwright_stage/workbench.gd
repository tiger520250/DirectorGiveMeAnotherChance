@tool
extends VBoxContainer
signal rehearse
const Story = preload("res://plays/workshop/story.gd")
const GOLD := Color("ffcc75")
const GREEN := Color("88e3c3")
const RED := Color("ff9883")
var data: Dictionary
var path := ""
var selected := 0
var dirty := false
var run
var status := Label.new()
var list := ItemList.new()
var form := VBoxContainer.new()
var test := VBoxContainer.new()
var scroller := ScrollContainer.new()
var dialog := FileDialog.new()
var confirm := ConfirmationDialog.new()
var pending: Callable
var undo: Array[Dictionary] = []
var redo: Array[Dictionary] = []
var edit_token := ""

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",9)
	var bar := _row(self)
	_label(bar,"剧本工坊",GOLD,20)
	_button(bar,"新建",func(): _guard(_new_book))
	_button(bar,"打开",func(): _guard(_open_dialog))
	_button(bar,"保存",_save)
	_button(bar,"另存为",_save_dialog)
	_button(bar,"撤销",func(): _history(undo,redo))
	_button(bar,"重做",func(): _history(redo,undo))
	_button(bar,"检查",_check)
	_button(bar,"模拟分支",_simulate)
	_button(bar,"▶ 上台试演",_play)
	add_child(status)
	status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var body := HSplitContainer.new()
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x=178
	body.add_child(left)
	_label(left,"场次  /  事件",GOLD)
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	list.item_selected.connect(_select)
	left.add_child(list)
	var ops := _row(left)
	_button(ops,"＋ 事件",_add_event)
	_button(ops,"删除",func(): _ask("删除当前事件？指向它的分支需要重新指定目标。",_delete_event))
	var right := HSplitContainer.new()
	body.add_child(right)
	right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	right.add_child(scroller)
	scroller.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroller.custom_minimum_size.x=365
	scroller.add_child(form)
	form.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation",9)
	var review := ScrollContainer.new()
	review.custom_minimum_size.x=208
	right.add_child(review)
	review.add_child(test)
	test.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	add_child(dialog)
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.filters=PackedStringArray(["*.json ; 剧本 JSON"])
	dialog.current_dir=ProjectSettings.globalize_path("res://plays/workshop")
	dialog.file_selected.connect(_file_chosen)
	add_child(confirm)
	confirm.confirmed.connect(func(): pending.call())
	_load(Story.SAMPLE)

func _row(parent: Node) -> HBoxContainer:
	var box := HBoxContainer.new()
	parent.add_child(box)
	return box

func _label(parent: Node, text: String, color := Color.WHITE, pixels := 15) -> Label:
	var l := Label.new()
	l.text=text
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",pixels)
	parent.add_child(l)
	return l

func _note(text: String, color := Color.WHITE) -> void:
	var l := _label(test,text,color)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x=175

func _button(parent: Node, title: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text=title
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

func _message(text: String, error := false) -> void:
	status.text=("● 未保存   " if dirty else "")+text
	status.tooltip_text=status.text
	status.add_theme_color_override("font_color",RED if error else GREEN)

func _ask(text: String, callback: Callable) -> void:
	pending=callback
	confirm.dialog_text=text
	confirm.popup_centered()

func _guard(callback: Callable) -> void:
	if dirty: _ask("当前修改没有保存，放弃这些修改？",callback)
	else: callback.call()

func _open_dialog() -> void:
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	dialog.popup_centered_ratio(0.7)

func _save_dialog() -> void:
	dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE
	dialog.current_file=data.title.validate_filename()+".json"
	dialog.popup_centered_ratio(0.7)

func _file_chosen(file: String) -> void:
	if dialog.file_mode==FileDialog.FILE_MODE_OPEN_FILE: _load(file)
	else: _store(file if file.ends_with(".json") else file+".json")

func _load(file: String) -> void:
	var loaded := Story.read_file(file)
	var err := Story.structure(loaded)
	if err!="":
		_message("无法打开："+err,true)
		return
	path="" if ProjectSettings.localize_path(file)==Story.SAMPLE else file
	_replace(loaded)
	_message("示例  /  最后一班车     保存时将创建副本" if path=="" else path)

func _replace(book: Dictionary) -> void:
	data=book
	selected=0
	undo.clear()
	redo.clear()
	dirty=false
	_refresh()

func _new_book() -> void:
	path=""
	_replace({"version":1,"title":"未命名剧本","mode":"story","roles":["主角"],"start":"e1","events":[Story.event("e1","开场")]})
	_message("先添加下一个事件，再为开场指定分支。")

func _save() -> void:
	if path.is_empty(): _save_dialog()
	else: _store(path)

func _store(file: String) -> void:
	if ProjectSettings.localize_path(file)==Story.SAMPLE:
		_message("请另存为新文件，保留内置示例。",true)
		return
	var problem := Story.structure(data)
	if problem!="":
		_message(problem,true)
		return
	var err := Story.write_file(file,data)
	if err!=OK:
		_message("保存失败："+error_string(err),true)
		return
	path=file
	dirty=false
	edit_token=""
	problem=Story.validate(data)
	_message("已保存  /  "+file if problem=="" else "草稿已保存  /  "+problem,problem!="")

func _snapshot() -> Dictionary:
	return {"book":data.duplicate(true),"index":selected}

func _history(src: Array[Dictionary], dst: Array[Dictionary]) -> void:
	if src.is_empty(): return
	dst.append(_snapshot())
	var previous: Dictionary=src.pop_back()
	data=previous.book
	selected=previous.index
	dirty=true
	_refresh()
	_message(data.title)

func _touch(token := "") -> void:
	if token=="" or edit_token!=token:
		undo.append(_snapshot())
		if undo.size()>40: undo.pop_front()
	edit_token=token
	redo.clear()
	dirty=true
	if run!=null:
		run=null
		_clear(test)
		_note("内容已改动，请重新模拟。",GOLD)
	_message("编辑中")

func _field(parent: Node, label: String, target, key, limit: int) -> void:
	var row := _row(parent)
	_label(row,label)
	var edit := LineEdit.new()
	edit.max_length=limit
	edit.text=target[key]
	edit.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	edit.text_changed.connect(func(text):
		_touch(str(edit.get_instance_id()))
		target[key]=text
		if key=="title": _index())
	edit.focus_exited.connect(func(): edit_token="")

func _pick(parent: Node, options: Dictionary, value, change: Callable) -> OptionButton:
	var menu := OptionButton.new()
	menu.fit_to_longest_item=false
	menu.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	menu.custom_minimum_size.x=82
	menu.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var keys := options.keys()
	for key in keys: menu.add_item(options[key])
	menu.select(keys.find(value))
	menu.item_selected.connect(func(i):
		_touch()
		change.call(keys[i])
		_refresh.call_deferred())
	parent.add_child(menu)
	return menu

func _select(i: int) -> void:
	selected=i
	scroller.scroll_vertical=0
	_redraw_form()

func _add_event() -> void:
	if data.events.size()>=128: return
	_touch()
	var n := 1
	while _names().has("e"+str(n)): n+=1
	selected=data.events.size()
	data.events.append(Story.event("e"+str(n),"新事件 "+str(selected+1)))
	_refresh()

func _delete_event() -> void:
	if data.events.size()==1:
		_message("至少保留一个事件",true)
		return
	_touch()
	var id: String=data.events[selected].id
	data.events.remove_at(selected)
	for e in data.events:
		for r in e.routes:
			if r.to==id: r.to=""
	if id==data.start: data.start=data.events[0].id
	selected=maxi(0,selected-1)
	_refresh()

func _names() -> Dictionary:
	var names := {}
	for e in data.events: names[e.id]="%02d  %s" % [names.size()+1,e.title]
	return names

func _index() -> void:
	list.clear()
	for e in data.events:
		var prefix := "▶ " if e.id==data.start else ("◆ " if e.routes.is_empty() else "   ")
		list.add_item(prefix+e.title)
		list.set_item_tooltip(list.item_count-1,e.title)
	list.select(selected)

func _mode(mode: String) -> void:
	if mode=="story" and data.roles.size()>1:
		for e in data.events:
			for c in [e.gate]+e.routes:
				if c.role==1:
					_message("先将第二位角色的条件改给第一位，再切为单人。",true)
					return
		data.roles.resize(1)
	elif mode!="story" and data.roles.size()==1: data.roles.append("搭档")
	data.mode=mode

func _condition(c: Dictionary, gate: bool) -> void:
	var row := _row(form)
	var types := Story.TYPES.duplicate()
	if gate:
		types.erase("timeout")
		types["auto"]="立即开始"
	if c.kind not in ["timeout","auto"]:
		var roles := {}
		for i in data.roles.size(): roles[i]=data.roles[i]
		_pick(row,roles,int(c.role),func(v): c.role=v)
	_pick(row,types,c.kind,func(v):
		c.kind=v
		c.value={"action":"raise","voice":"等我 一下","face":"微笑"}.get(v,"")
		if v in ["auto","timeout"]: c.role=0)
	if c.kind=="action": _pick(row,Story.MOVES,c.value,func(v): c.value=v)
	if c.kind=="face":
		var moods := {}
		for mood in Story.MOODS: moods[mood]=mood
		_pick(row,moods,c.value,func(v): c.value=v)
	if c.kind=="voice": _field(form,"台词（空格分词）",c,"value",60)

func _route(e: Dictionary, i: int) -> void:
	var r: Dictionary=e.routes[i]
	form.add_child(HSeparator.new())
	_condition(r,false)
	var row := _row(form)
	_label(row,"转到",GREEN)
	var names := _names()
	if not names.has(r.to): names[r.to]="请选择事件"
	_pick(row,names,r.to,func(v): r.to=v)
	_button(row,"↑",func():
		_touch()
		e.routes.remove_at(i)
		e.routes.insert(i-1,r)
		_refresh()).disabled=i==0
	_button(row,"删除",func():
		_touch()
		e.routes.remove_at(i)
		_refresh())

func _redraw_form() -> void:
	edit_token=""
	_clear(form)
	var e: Dictionary=data.events[selected]
	_field(form,"剧名",data,"title",60)
	var info := _row(form)
	_pick(info,Story.MODES,data.mode,_mode)
	_label(info,"%d 人" % data.roles.size(),GOLD)
	for i in data.roles.size(): _field(form,"角色 %d" % (i+1),data.roles,i,20)
	form.add_child(HSeparator.new())
	var head := _row(form)
	_label(head,"第 %02d 场" % (selected+1),GOLD,18)
	_button(head,"设为开场",func():
		_touch()
		data.start=e.id
		_refresh()).disabled=e.id==data.start
	_field(form,"事件名",e,"title",40)
	_label(form,"触发条件",GREEN)
	_condition(e.gate,true)
	_field(form,"玩家提示",e,"prompt",120)
	_field(form,"搭档台词",e,"reply",100)
	var timer := _row(form)
	_label(timer,"时限（秒）")
	var seconds := SpinBox.new()
	seconds.max_value=600
	seconds.value=e.seconds
	timer.add_child(seconds)
	seconds.value_changed.connect(func(v):
		_touch("seconds")
		e.seconds=int(v))
	_label(timer,"0 表示不限时")
	var routes := _row(form)
	_label(routes,"分支  /  从上到下",GOLD)
	_button(routes,"＋ 分支",func():
		_touch()
		var r := Story.condition()
		r.to=""
		e.routes.append(r)
		_refresh()).disabled=e.routes.size()>=16
	if e.routes.is_empty(): _label(form,"◆ 没有分支，触发后谢幕。",GREEN)
	for i in e.routes.size(): _route(e,i)

func _refresh() -> void:
	run=null
	_index()
	_redraw_form()
	_clear(test)
	_label(test,"走戏记录",GOLD,18)
	_note("点击「模拟分支」从开场试走。")
	_note("▶ 开场    ◆ 结局",GREEN)

func _check() -> bool:
	var error := Story.validate(data)
	_message("检查通过  /  %d 个事件" % data.events.size() if error=="" else error,error!="")
	return error==""

func _play() -> void:
	if not _check(): return
	if data.mode!="story":
		_message("双人剧本请用「模拟分支」分别扮演两位角色。",true)
		return
	if Story.write_file(Story.PREVIEW,data)!=OK:
		_message("试演副本写入失败",true)
		return
	rehearse.emit()

func _simulate() -> void:
	if not _check(): return
	run=Story.new()
	run.begin(data)
	_show_run()

func _step(c: Dictionary) -> void:
	if c.kind=="timeout": run.advance(run.node().seconds)
	else: run.accept(int(c.role),c.kind,c.value)
	_show_run()

func _show_run() -> void:
	_clear(test)
	var e: Dictionary=run.node()
	_label(test,"谢幕" if run.ended() else ("演出中" if run.active else "等候触发"),GOLD,18)
	_note(e.title)
	if run.active:
		if e.reply!="": _note("「"+e.reply+"」",GREEN)
		_note(e.prompt)
	for c in run.choices():
		var title: String=run.describe(c) if c.kind!="timeout" else "等 %d 秒" % e.seconds
		var b := _button(test,title,_step.bind(c))
		b.clip_text=true
		b.tooltip_text=title
		if c.has("to"): _note("→ "+str(_names()[c.to]),GREEN)
	_button(test,"重新走戏",_simulate)
	_note(" → ".join(run.trace))
