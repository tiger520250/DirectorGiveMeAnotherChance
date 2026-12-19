@tool
extends RefCounted
const F = preload("res://workshop/core/fragments.gd")
const S = preload("res://workshop/core/schema.gd")
var folder := F.HOME

func browse(w) -> void:
	var box: Control=w.props
	w._label(box,"剧情片段",w.MINT,19)
	var ids: Array = w.graph.selected_ids()
	if ids.is_empty() and w.key!="": ids.append(w.key)
	if ids.is_empty(): w._label(box,"先在连线图框选一组事件")
	else:
		var title := LineEdit.new()
		title.placeholder_text="片段名称，例如：迎接客人"
		title.custom_minimum_size.y=38
		box.add_child(title)
		w._button(box,"保存选中的 %d 个事件"%ids.size(),func():
			var piece := F.capture(w.doc.book,w.act_id,ids,title.text)
			var reason := F.save_piece(piece,folder)
			if reason!="": w._note(reason,true)
			else:
				w._inspect("pieces")
				w._note("已放入本机片段库："+piece.title),true)
	box.add_child(HSeparator.new())
	var library := F.library(folder)
	w._label(box,"本机片段库  ·  %d"%library.size())
	for p in library:
		var button: Button=w._button(box,"＋  "+p.title+"   ·   %d 个事件"%p.events.size(),pick.bind(w,p,false))
		button.clip_text=true
		if w.doc.book.id==p.book and F.original(w.doc.book,p).error=="":
			w._button(box,"关联原事件",pick.bind(w,p,true))

func pick(w, piece: Dictionary, linked: bool, tag := "") -> void:
	var book: Dictionary=w.doc.book
	var part: Dictionary=w._act(book)
	var box: Control=w.props
	if linked:
		piece=F.original(book,piece)
		if piece.error!="":
			w._note(piece.error,true)
			return
	w._clear(box)
	w._label(box,piece.title,w.MINT,19)
	w._label(box,"跟随原事件修改" if linked else "独立复制 · 包含 %d 项素材"%piece.assets.size())
	var bindings: Dictionary=book.get("pieces",{}).get(tag,{}).get("bind",{}).duplicate()
	var menus := {}
	for key in piece.slots:
		var slot: Dictionary=piece.slots[key]
		var choices := {"":"请选择"}
		choices.merge(F.options(book,part,slot))
		if not bindings.has(key) and piece.book==book.id and choices.has(slot.id): bindings[key]=slot.id
		if not bindings.has(key) and slot.kind=="variable": bindings[key]=F.LOCAL
		w._option(F.LABEL[slot.kind]+"  /  "+slot.name,choices,bindings.get(key,""),func(value): bindings[key]=value)
		menus[key]=box.get_child(-1)
		if choices.size()==1: w._label(box,"请先在本幕添加对应的"+F.LABEL[slot.kind],Color("ff9786"))
	w._button(box,"应用绑定" if tag!="" else "放入当前场",func():
		if w.doc.book!=book or w.act_id!=part.id:
			w._note("场次已变，请重新选择片段",true)
			return
		var result := F._validate(book,part,piece,bindings)
		if result.error!="":
			menus[result.slot].grab_focus()
			w._note(result.error,true)
			return
		if tag!="":
			var draft := book.duplicate(true)
			draft.pieces[tag].bind=bindings
			w.doc.commit(draft)
			w._inspect("event")
			return
		result=F.place(book,w.act_id,w.scene_id,piece,bindings,linked)
		if result.error!="":
			w._note(result.error,true)
			return
		w.key=result.entry
		w.panel="event"
		w.doc.commit(result.book)
		w.graph.focus_event.call_deferred(result.entry)
		w._note("已放入「"+piece.title+"」，从上一个事件连到这里即可。"),true)
	w._button(box,"取消",w._inspect.bind("pieces"))

func inspect(w, book: Dictionary, cue: Dictionary) -> bool:
	if not cue.has("link"):
		var users := F.impact(book,cue.id)
		if not users.is_empty():
			w._label(w.props,"修改会同步至 %d 处"%users.size())
			for target in users: w._button(w.props,users[target],w._locate.bind(target)).clip_text=true
		if not cue.get("locals",{}).is_empty(): w._label(w.props,"片段局部变量："+"、".join(cue.locals.keys()))
		return false
	var tag: String=cue.link
	var record: Dictionary=book.pieces[tag]
	w._label(w.props,"关联片段 · "+record.name,w.MINT,18)
	if record.has("error"): w._label(w.props,record.error,Color("ff9786"))
	w._button(w.props,"定位原事件",w._locate.bind(cue.source),true)
	var piece := F.capture(book,record.source,record.ids.events.keys(),record.name)
	if piece.error=="": w._button(w.props,"更换角色和出口",pick.bind(w,piece,true,tag))
	w._button(w.props,"解除关联，独立编辑",func():
		F.detach(book,tag)
		w.doc.commit(book))
	return true
