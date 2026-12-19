@tool
extends RefCounted
const Edit=preload("res://workshop/core/structure_edit.gd")
const S=preload("res://workshop/core/schema.gd")
const KINDS={"role":"角色","act":"幕","scene":"场"}

static func attendance(w,role:String,on:bool) -> void:
	var original:Dictionary=w.doc.book.duplicate(true)
	var plan:=Edit.attendance(original,w.act_id,role,on)
	if plan.error!="":
		if plan.has("location"): w._show_problem(plan.location)
		w._note(plan.error,true)
		return
	if on:
		w.doc.commit(plan.book)
		w._choose_object.call_deferred(role)
		return
	w._ask(plan.note,func():
		if w.doc.book==original: w.doc.commit(plan.book)
		else: w._note("剧本有更新，请重新选择角色。",true))

static func controls(w,kind:String,id:String) -> void:
	var part:String=w.act_id
	var rows:=Edit.rows(w.doc.book,kind,part)
	if rows.size()<2: return
	var current:=S.find(rows,id)
	var index:=rows.find(current)
	if index<0: return
	var bar=w._row(w.props)
	for step in [-1,1]:
		var btn=w._button(bar,"前移" if step<0 else "后移",func():
			var draft:=Edit.reorder(w.doc.book,kind,part,id,step)
			if not draft.is_empty(): w.doc.commit(draft))
		btn.disabled=index+step<0 or index+step>=rows.size()
	var section:=VBoxContainer.new()
	section.visible=false
	w.props.add_child(section)
	w._button(bar,"移除"+KINDS[kind]+"…",func(): section.visible=not section.visible)
	var choice:=OptionButton.new()
	choice.fit_to_longest_item=false
	choice.custom_minimum_size.y=42
	section.add_child(choice)
	var prefix:String={"role":"移交给 · ","scene":"事件并入 · ","act":"入口改连 · "}[kind]
	if kind=="role":
		choice.add_item("直接移除未使用角色")
		choice.set_item_metadata(0,"")
	for other in rows:
		if other.id==id or (kind=="role" and other.control!=current.control): continue
		choice.add_item(prefix+other.name)
		choice.set_item_metadata(choice.item_count-1,other.id)
	var message=w._label(section,"",w.GOLD,15)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	w._button(section,"检查移除影响",func():
		var target:String=choice.get_item_metadata(choice.selected)
		var original:Dictionary=w.doc.book.duplicate(true)
		var plan:Dictionary
		match kind:
			"act": plan=Edit.drop_act(original,id,target)
			"scene": plan=Edit.merge_scene(original,part,id,target)
			"role": plan=Edit.drop_role(original,id,target)
		if plan.error!="":
			message.text=plan.error
			return
		w._ask(plan.note+"\n可以撤销这次操作。确定继续？",func():
			if original!=w.doc.book:
				w._note("剧本已变更，请重新检查移除影响。",true)
				return
			if kind=="scene": w._go(part,target,"scene")
			if kind=="act": w._go(target,S.find(plan.book.acts,target).scenes[0].id,"act")
			if kind=="role" and w.layout_key==id: w.layout_key=""
			w.doc.commit(plan.book)
			w._note("已更新大纲，可撤销。")))
