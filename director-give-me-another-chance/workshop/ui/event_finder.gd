@tool
extends RefCounted
## Navigation is transient. Links are resolved by stable event IDs, never titles.
const PAGE_SIZE=24

static func show_panel(w) -> void:
	var input:=LineEdit.new()
	input.placeholder_text="查找事件名、提示语、幕或场"
	input.clear_button_enabled=true
	input.custom_minimum_size.y=44
	w.props.add_child(input)
	var entries:=[]
	for act in w.doc.book.acts:
		var scenes:={}
		for scene in act.scenes: scenes[scene.id]=scene.name
		for event in act.events:
			var where:String=act.name+" › "+str(scenes.get(event.scene,"未分场"))
			var prompt:String=event.get("prompt","")
			entries.append({"id":event.id,"title":event.name,"where":where,"prompt":prompt,"match":(event.name+" "+where+" "+prompt).to_lower()})
	var controls:HBoxContainer=w._row(w.props)
	var back:=Button.new()
	back.text="上一页"
	back.custom_minimum_size.y=42
	controls.add_child(back)
	var count:Label=w._label(controls,"",w.MINT,15)
	count.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	count.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var forward:=Button.new()
	forward.text="下一页"
	forward.custom_minimum_size.y=42
	controls.add_child(forward)
	var results:=VBoxContainer.new()
	w.props.add_child(results)
	var state:={"matches":entries,"page":0}
	var refresh:=func(page:int):
		w._clear(results)
		var total:int=state.matches.size()
		var last:=maxi(0,ceili(float(total)/PAGE_SIZE)-1)
		state.page=clampi(page,0,last)
		back.visible=last>0
		forward.visible=last>0
		back.disabled=state.page==0
		forward.disabled=state.page==last
		count.text=("%d / %d · " % [state.page+1,last+1] if last else "")+"%d 个事件" % total
		if total==0: w._label(results,"没有找到，试试更短的词。",w.GOLD,15)
		var first:int=state.page*PAGE_SIZE
		for i in range(first,mini(total,first+PAGE_SIZE)):
			var item:Dictionary=state.matches[i]
			var caption:String=item.title+"\n"+item.where
			var b:Button=w._button(results,caption,w._locate.bind(item.id),item.id==w.key)
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text=true
			b.mouse_filter=Control.MOUSE_FILTER_PASS
			b.custom_minimum_size.y=58
			b.tooltip_text=caption+"\n"+item.prompt
	back.pressed.connect(func():refresh.call(state.page-1))
	forward.pressed.connect(func():refresh.call(state.page+1))
	input.text_changed.connect(func(text):
		var query:String=text.strip_edges().to_lower()
		state.matches=entries.filter(func(row):return query in row.match)
		refresh.call(0))
	input.text_submitted.connect(func(_s):
		if state.matches.size()==1: w._locate(state.matches[0].id))
	refresh.call(0)
	if not OS.has_feature("mobile"): input.grab_focus.call_deferred()
