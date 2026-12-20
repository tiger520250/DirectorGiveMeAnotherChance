@tool
extends VBoxContainer
const Ticket=preload("res://workshop/ui/ticket_print.gd")
const WorkshopSkin=preload("res://workshop/ui/workshop_skin.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Document = preload("res://workshop/core/document.gd")
const Graph = preload("res://workshop/ui/event_graph.gd")
const GOLD := Color("f5c686")
const MINT := Color("95e1c7")
const MODES := {"story":"剧情", "coop":"合作", "race":"竞技"}
const Cues = preload("res://workshop/ui/cues.gd")
const GateEditor=preload("res://workshop/ui/gate_editor.gd")
const Challenges=preload("res://workshop/core/challenge_gates.gd")
const Span=preload("res://workshop/core/stage_span.gd")
const Beams=preload("res://workshop/core/beams.gd")
const Placement=preload("res://workshop/ui/stage_placement.gd")
const Opening = preload("res://workshop/core/opening.gd")
const Art = preload("res://workshop/ui/playbill_art.gd")
var exchange:=preload("res://workshop/ui/sharing.gd").new()
var layout_view := preload("res://workshop/ui/floorplan.gd").new()
var layout_key := ""
var tray:=preload("res://workshop/ui/prop_tray.gd").new()
var stage_strip:HBoxContainer
var stage_title:Label
var stage_selector:OptionButton
var stage_kinds:={}
var stage_edit:Button
var stage_ids:=[]
var more_stage:=false
var rule_panel:=preload("res://workshop/ui/rule_panel.gd").new()
var adaptive:=preload("res://workshop/ui/compact_desk.gd").new()
var event_tools: HBoxContainer
var path_hint: Label
var studio := preload("res://workshop/ui/studio_bridge.gd").new()
var pieces := preload("res://workshop/ui/pieces.gd").new()
var pending_assets := {}
var doc := Document.new()
var graph := Graph.new()
var status := Label.new()
var outline := VBoxContainer.new()
var props := VBoxContainer.new()
var dialog := FileDialog.new()
var confirm := ConfirmationDialog.new()
var pending: Callable
var act_id := ""
var scene_id := ""
var preferred_skin:=0
var key := ""
var panel := "book"
var guide := preload("res://workshop/ui/editor_guide.gd").new()
var undo_btn: Button
var redo_btn: Button
var save_btn: Button
var copy_btn: Button
var header: Label
var save_state: Label
var trial_btn: Button
var _queued := false
var _paste_count := 0
const Lines = preload("res://workshop/core/lines.gd")
const Diagnostics = preload("res://workshop/core/diagnostics.gd")
signal back_requested
var local_library: RefCounted
var show_host: Node
var try_event: Button
const Practice=preload("res://workshop/core/rehearsal.gd")
var rehearsal:=preload("res://workshop/ui/rehearsal_panel.gd").new()
var preview_pid:=-1
var preview_file:=""
var preview_origin:=""
const TrialHistory=preload("res://workshop/core/trial_history.gd")
var unsaved_reports:={}
var reports:={}
var _read_report_key:=""
var review_button:Button
const Storage = preload("res://workshop/core/preview_exchange.gd")

func _row(parent: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation",6)
	parent.add_child(box)
	return box

func _label(parent: Control, caption: String, tint := GOLD, px := 15) -> Label:
	if parent==props and px>=19 and tint==MINT:
		var heading:=Art.ribbon(parent,caption,px)
		Ticket.chapter(heading)
		return heading
	if parent==outline and caption in ["演出大纲","表演素材","本场事件"]: return Art.ribbon(parent,caption,16)
	var node := Label.new()
	node.text = caption
	node.add_theme_font_size_override("font_size",px)
	node.add_theme_color_override("font_color",tint)
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(node)
	return node

func _button(parent: Control, caption: String, action: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 46 if local_library else 33
	# Let an ancestor ScrollContainer cancel button presses when a finger starts scrolling.
	if local_library and (parent==outline or outline.is_ancestor_of(parent)):
		b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.set_meta(&"cue","pencil" if caption in ["保存","另存为副本","另存为"] else ("paper" if accent else "tick"))
	b.pressed.connect(action)
	if parent==props and graph.visible and panel=="event": Ticket.choice(b,accent)
	elif accent: WorkshopSkin.button(b,true,7 if local_library else 5)
	else: b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	if caption.begins_with("删除"): b.add_theme_color_override("font_color",WorkshopSkin.ROSE)
	parent.add_child(b)
	return b

func _column(parent: Control, inner: VBoxContainer, width: int) -> void:
	var panel_box := PanelContainer.new()
	var style:=WorkshopSkin.plate(Color("102b31f5"),Color("365355"),12,3)
	panel_box.add_theme_stylebox_override("panel",style)
	panel_box.custom_minimum_size.x = width
	parent.add_child(panel_box)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus=true
	if inner==props:
		var stack:=VBoxContainer.new()
		panel_box.add_child(stack)
		var fixed:=_row(stack)
		var description:=VBoxContainer.new()
		description.size_flags_horizontal=SIZE_EXPAND_FILL
		description.add_theme_constant_override("separation",2)
		fixed.add_child(description)
		drawer_context=_label(description,"",WorkshopSkin.MINT,15)
		drawer_context.hide()
		drawer_label=_label(description,"编辑",WorkshopSkin.PAPER,19)
		drawer_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		drawer_label.max_lines_visible=2
		Ticket.tool(_button(fixed,"完成",close_panel),true)
		stack.add_child(scroll)
		scroll.size_flags_vertical=SIZE_EXPAND_FILL
	else: panel_box.add_child(scroll)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation",6 if local_library and inner==outline else 8)
	scroll.add_child(inner)
	if inner==outline: Art.bookplate(panel_box,inner,true)

func _draw() -> void:
	draw_texture_rect(preload("res://workshop/ui/stage_print.gd").SKY,Rect2(Vector2.ZERO,size),false)
	draw_rect(Rect2(Vector2.ZERO,size),Color("0b1e26ad"))

var route_words:=preload("res://workshop/ui/route_words.gd").new()
var program_desk:=preload("res://workshop/ui/program_desk.gd").new()
var story:=preload("res://workshop/ui/story_pages.gd").new()
var drawer_label:Label
var drawer_context:Label
var outline_links:={}
var marked_cue:=""
var view_id:=0
var section:=""
var page_token:=""
var shelf:="目录"
var outline_toggle:=Button.new()
var rack_closed:=false
var extra_bar:ScrollContainer
var _view_tabs: Array[Button] = []
var _tab_style:=-1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	theme=WorkshopSkin.theme_for(local_library != null)
	if not Engine.is_editor_hint():
		load("res://workshop/ui/workshop_audio.gd").mount(self)
		preload("res://workshop/ui/stage_print.gd").entrance(self)
	add_child(exchange)
	exchange.message.connect(_note)
	add_child(studio)
	studio.overlay_changed.connect(graph.suspend_gestures)
	studio.received.connect(_receive_asset)
	studio.notice.connect(_note)
	var bar := adaptive.tools(self)
	if local_library: _button(bar,"‹ 剧库",func(): _guard(back_requested.emit))
	var emblem:=TextureRect.new()
	var face:=AtlasTexture.new()
	face.atlas=Ticket.FACE
	face.region=Rect2(81,19,282,319)
	emblem.texture=face
	emblem.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.custom_minimum_size=Vector2(54,50)
	bar.add_child(emblem)
	header = _label(bar,"剧本工坊",WorkshopSkin.PAPER,22)
	header.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	header.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	header.mouse_filter=Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape=Control.CURSOR_IBEAM
	header.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_LEFT and ev.pressed:
			open_panel("book")
			var field:LineEdit=props.find_children("*","LineEdit",true,false)[0]
			field.grab_focus()
			field.edit()
			field.select_all())
	header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.custom_minimum_size.x = 104
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_state=_label_state(bar)
	undo_btn = _button(bar,"撤销",doc.undo)
	redo_btn = _button(bar,"重做",doc.redo)
	save_btn = _button(bar,"保存",_save)
	if local_library: copy_btn = _button(bar,"另存为副本",_file.bind(true))
	trial_btn=_button(bar,"试演",_preview.bind("full"),true)
	trial_btn.custom_minimum_size.x=92
	trial_btn.tooltip_text="从全剧开头试演"
	var export_btn:=_button(bar,"导出",func(): exchange.export_book(doc.book,true,doc.dirty))
	export_btn.set_meta(&"cue","")
	var more:=_button(bar,"更多 ▾",func():
		extra_bar.visible=not extra_bar.visible
		if extra_bar.visible: Art.reveal(extra_bar))
	more.toggle_mode=true
	for item in bar.get_children():
		if item is Button: Ticket.tool(item,item.text=="试演")
	var options:=adaptive.tools(self)
	export_btn.reparent(options)
	if copy_btn: copy_btn.reparent(options)
	extra_bar=options.get_parent()
	extra_bar.hide()
	extra_bar.visibility_changed.connect(func():
		more.set_pressed_no_signal(extra_bar.visible)
		more.text="收起 ▴" if extra_bar.visible else "更多 ▾")
	# 窄屏把次要工具移到「更多」，保存与试演不随工具栏滚走。
	var fit_tools:=func():
		emblem.visible=size.x>=950
		header.visible=size.x>=740
		bar.add_theme_constant_override("separation",2 if size.x<600 else 6)
		for button in bar.get_children():
			if not button is Button: continue
			for state in ["normal","hover","pressed","hover_pressed","disabled"]:
				var style:StyleBox=button.get_theme_stylebox(state)
				style.content_margin_left=4 if size.x<600 else 10
				style.content_margin_right=style.content_margin_left
	resized.connect(fit_tools)
	fit_tools.call_deferred()
	_button(options,"检查剧本",_check_book)
	_button(options,"图文说明",open_panel.bind("guide"))
	_button(options,"试演本幕",_preview.bind("act"))
	try_event=_button(options,"试演选中段落",_preview.bind("cue"))
	_button(options,"自由试演",_preview.bind("free",{"free":true}))
	_button(options,"试演设置",_inspect.bind("practice"))
	review_button=_button(options,"试演记录",_inspect.bind("report"))
	if not local_library: _button(options,"另存为",_file.bind(true))
	_button(options,"新建",func(): _guard(_new))
	if not local_library:
		_button(options,"打开",func(): _guard(_file.bind(false)))
	for action in options.get_children():
		if action is Button: action.pressed.connect(extra_bar.hide)
	var middle := HSplitContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(middle)
	_column(middle,outline,244 if local_library else 212)
	var right := HSplitContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(right)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(center)
	var tabs := _row(center)
	outline_toggle.text="‹ 目录"
	outline_toggle.tooltip_text="收起或展开目录"
	outline_toggle.pressed.connect(func():
		adaptive.folded=not adaptive.folded
		outline_toggle.text="目录 ›" if adaptive.folded else "‹ 目录"
		adaptive.show_page(1))
	Ticket.tool(outline_toggle)
	tabs.add_child(outline_toggle)
	_view_tabs = [_button(tabs,"写剧情",show_story,true),_button(tabs,"开场布置",_switch_view.bind(true)),_button(tabs,"剧情连线",_switch_view.bind(false)),_button(tabs,"开演戏单",show_program)]
	for tab in _view_tabs:
		tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tab.clip_text=true
	tabs.resized.connect(_fit_view_tabs)
	_fit_view_tabs()
	var tools := _row(center)
	tools.hide()
	event_tools = tools
	_button(tools,"＋ 段落",_new_event,true)
	_button(tools,"复制",func(): _copy(graph.selected_ids()))
	_button(tools,"粘贴",_paste)
	_button(tools,"删除",func(): _remove(graph.selected_ids()))
	_button(tools,"定位",func(): graph.focus_event(key))
	_button(tools,"查找",_inspect.bind("find_event"))
	_button(tools,"片段",open_panel.bind("pieces"))
	for item in tools.get_children():
		Ticket.tool(item,item==tools.get_child(0))
		if item.text=="删除": item.add_theme_color_override("font_color",WorkshopSkin.ROSE)
	tools.add_theme_constant_override("separation",2)
	path_hint = _label(tools,"",WorkshopSkin.MINT,16)
	path_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	tools.resized.connect(func(): path_hint.visible=tools.size.x>=710)
	_path_hint(false)
	graph.dragging_path.connect(_path_hint)
	graph.path_requested.connect(_graph_path)
	graph.extend_requested.connect(continue_story)
	graph.describe=story.condition
	graph.locations=story.locations
	graph.numbers=story.numbers
	program_desk.mount(self,center)
	center.add_child(story)
	graph.mount(center)
	graph.hide()
	graph.get_parent().hide()
	stage_strip=adaptive.tools(center,false)
	stage_strip.add_theme_constant_override("separation",2)
	stage_title=_label(stage_strip,"",WorkshopSkin.PAPER,19)
	var less:=_button(stage_strip,"−",layout_view.zoom_at.bind(1.0/1.25))
	var ratio:=_button(stage_strip,"100%",layout_view.reset_view)
	var zoom_in:=_button(stage_strip,"+",layout_view.zoom_at.bind(1.25))
	var wide:=_button(stage_strip,"铺开",_wide_stage)
	var rack:=_button(stage_strip,"收道具",_toggle_rack)
	rack.name="Rack"
	rack.tooltip_text="收起或展开道具架"
	var proof:=_button(stage_strip,"净景",_toggle_guides)
	proof.name="Proof"
	proof.tooltip_text="隐藏编辑标记，查看演出构图"
	for b in [rack,proof]: Ticket.tool(b)
	wide.name="Wide"
	less.tooltip_text="缩小舞台"
	zoom_in.tooltip_text="放大舞台"
	ratio.tooltip_text="点百分比复位。拖空白移动，双指缩放；长按重叠物件可选层。空格或中键可越过物件拖动。"
	wide.tooltip_text="收起侧栏，专心摆放"
	for btn in [less,ratio,zoom_in,wide]:
		if btn==wide: Ticket.tool(btn)
		else: WorkshopSkin.button(btn,false,3)
		btn.add_theme_font_size_override("font_size",16)
		btn.custom_minimum_size=Vector2(68 if btn==ratio else (56 if OS.has_feature("mobile") else 38),46 if local_library else 40)
		if btn==less or btn==zoom_in: btn.add_theme_font_size_override("font_size",21)
	layout_view.zoom_changed.connect(func(value): ratio.text="%d%%"%roundi(value*100))
	var swap:=_button(stage_strip,"本场换景",_edit_scene_flats)
	Ticket.tool(swap)
	swap.custom_minimum_size.y=36
	stage_selector=OptionButton.new()
	stage_selector.fit_to_longest_item=false
	stage_selector.custom_minimum_size=Vector2(122,38)
	stage_selector.item_selected.connect(func(i): _choose_object(stage_ids[i]))
	stage_strip.add_child(stage_selector)
	stage_edit=_button(stage_strip,"布置舞台",func():open_panel("layout"))
	Ticket.tool(stage_edit,true)
	center.resized.connect(func():
		stage_title.visible=center.size.x>875
		wide.visible=not adaptive.compact
		stage_selector.custom_minimum_size.x=94 if center.size.x<655 else 148
		stage_selector.size_flags_horizontal=SIZE_SHRINK_END if stage_title.visible else SIZE_EXPAND_FILL)
	stage_strip.get_parent().hide()
	center.add_child(layout_view)
	layout_view.hide()
	center.add_child(tray)
	tray.hide()
	tray.install(layout_view)
	tray.place.connect(_add_item)
	layout_view.picked.connect(_choose_object.bind(false))
	layout_view.moved.connect(_move_object)
	layout_view.zone_resized.connect(_resize_zone)
	_column(right,props,360 if local_library else 315)
	adaptive.install(self,middle.get_child(0),center,right.get_child(1),tabs)
	resized.connect(_select_stage_index)
	graph.picked.connect(_select)
	if not Engine.is_editor_hint():
		var mixer=load("res://workshop/ui/workshop_audio.gd").find_player(self)
		graph.picked.connect(func(_id): mixer.cue("tick",1.0,-5.0))
		graph.edited.connect(func(_draft): mixer.cue("pencil",1.0,-5.0))
		graph.path_requested.connect(func(_cue,rid,_field): mixer.cue("pop" if rid=="" else "paper",1.0,-6.0))
		graph.extend_requested.connect(func(_cue,_rid,_point): mixer.cue("pencil",1.0,-5.0))
		layout_view.moved.connect(func(_id,_point): mixer.cue("step",1.0,-4.0))
	graph.edited.connect(func(draft): doc.commit(draft))
	graph.copy_selection.connect(_copy)
	graph.paste_here.connect(_paste)
	graph.remove_selection.connect(_remove)
	graph.create_at.connect(_new_event)
	add_child(status)
	status.add_theme_stylebox_override("normal",WorkshopSkin.plate(Color("0c171d"),WorkshopSkin.EDGE,4))
	status.add_theme_font_size_override("font_size",16)
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(dialog)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; 剧本工程"])
	dialog.file_selected.connect(_chosen)
	add_child(confirm)
	confirm.theme=theme
	confirm.dialog_autowrap=true
	for choice in [confirm.get_ok_button(),confirm.get_cancel_button()]:
		choice.custom_minimum_size=Vector2(126,48)
	WorkshopSkin.button(confirm.get_cancel_button(),false)
	dialog.theme=theme
	WorkshopSkin.button(confirm.get_ok_button(),true)
	WorkshopSkin.button(dialog.get_ok_button(),true)
	confirm.confirmed.connect(func():
		if pending.is_valid(): pending.call())
	doc.changed.connect(_draft_changed)
	_refresh()
	status.hide()

func _check_book() -> void:
	_drawer("剧本检查","diagnostics")
	adaptive.show_page(2)
	panel = "diagnostics"
	_clear(props)
	var checks := Diagnostics.new()
	var rows := checks.scan(doc.book)
	rows.sort_custom(func(a,b): return not a.warning and b.warning)
	_label(props,"剧本检查",MINT,20)
	_label(props,"%d 个错误 · %d 条提醒" % [checks.errors,maxi(0,rows.size()-checks.errors)],GOLD,17)
	if rows.is_empty():
		_label(props,"没有发现引用和连线错误。",MINT)
		_button(props,"试演全剧",_preview.bind("full"),true)
	else: _label(props,"点击下方位置，跳到对应的编辑页。",WorkshopSkin.PAPER,16)
	for row in rows:
		var part := Schema.find(doc.book.acts,row.act)
		var target := Schema.find(part.get("events",[]),row.event)
		var where: String = part.get("name","剧本资料")
		if row.has("rule"): where += " › 全剧规则" if row.get("global_rule",false) else " › 本幕规则"
		if not target.is_empty(): where += "  ›  "+target.name
		if row.has("editor"): where+="  ›  "+str({"effects":"演出效果","timeline":"时间轴"}.get(row.editor,"分支"))
		var tint := GOLD if row.warning else Color("ff9786")
		_label(props,"提醒" if row.warning else "错误",tint)
		var link := _button(props,where,_show_problem.bind(row))
		link.tooltip_text=where
		link.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var desc := _label(props,row.text,tint,16)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		props.add_child(HSeparator.new())
	_note("请先修复错误再正式开演；仍可保存草稿。" if checks.errors else "剧本检查完成",checks.errors>0)

func _show_problem(row: Dictionary) -> void:
	if row.has("rule"):
		rule_panel.locate(self,row)
		return
	if row.event!="":
		_locate(row.event)
		if row.get("editor","")=="timeline": open_panel("timeline")
		elif row.has("editor"): edit_cue(row.event,row.editor)
		return
	var part := Schema.find(doc.book.acts,row.act)
	if part.is_empty(): _inspect("book")
	elif row.has("opening_actor") or row.has("opening_gate"):
		_go(part.id,part.scenes[0].id,"layout")
		_switch_view(true)
		_choose_object(row.get("opening_actor",row.get("opening_gate","")))
		adaptive.show_page(2)
	else: _go(part.id,part.scenes[0].id,"act")

func _preview(mode: String, options := {}) -> void:
	if is_instance_valid(show_host) or preview_pid>=0:
		_note("请先结束正在进行的试演",true)
		return
	var a := "" if mode=="full" else act_id
	if not options.has("role"):
		var chosen:String=program_desk.role_for(doc.book,doc.book.entry if a=="" else a)
		if chosen!="":
			options=options.duplicate(true)
			options.role=chosen
	var event := key if mode=="cue" else ""
	if mode=="cue" and event=="":
		_note("请先选择事件卡片",true)
		return
	if mode=="cue":
		options=options.duplicate(true)
		if not options.has("local_ids"):
			var ids:=rehearsal.Local.selection(_act(doc.book),event,graph.selected_ids())
			var needs:=rehearsal.Local.requirements(doc.book,_act(doc.book),ids)
			if ids.size()>1 or not needs.notes.is_empty() or not needs.clues.is_empty() or not needs.fields.is_empty() or not needs.items.is_empty():
				rehearsal.stage_local(self,ids,options)
				return
			options.local_ids=ids
		elif options.local_ids.is_empty() or options.local_ids[0]!=event:
			_note("选中的事件已改变，请重新选择试演范围",true)
			return
		# Keep the original destination in the preview ticket, outside the isolated book.
		var destinations:={}
		for part in doc.book.acts:
			for cue in part.events: destinations[cue.id]=cue.name
		var local_part:=_act(doc.book)
		options.local_exits={}
		for cue in local_part.events:
			if cue.id not in options.local_ids: continue
			for route in cue.routes:
				if route.mode!="jump" or route.to in options.local_ids or not destinations.has(route.to): continue
				options.local_exits[route.id]={"label":graph._caption(route.when,local_part),"next":destinations[route.to]}
	if mode=="free":
		options=options.duplicate(true)
		options.free=true
	if mode=="cue" and options.get("local_start",event) in options.local_ids: event=options.get("local_start",event)
	var prepared:=Practice.prepare(doc.book,a,options)
	if prepared.error!="":
		_note(prepared.error,true)
		return
	var book: Dictionary=prepared.book
	preview_origin=doc._digest(doc.book)
	var error := Schema.structure(book)
	if error!="":
		_note(error,true)
		return
	if Engine.is_editor_hint():
		var token := Schema.uid("preview")
		var path := "res://workshop/assets/.exchange/"+token+".show.json"
		var folder := ProjectSettings.globalize_path(path.get_base_dir())
		if DirAccess.make_dir_recursive_absolute(folder)!=OK or Storage.write_file(path,{"book":book,"act":a,"cue":event,"options":options})!=OK:
			_note("未能写入试演草稿",true)
			return
		var pid := OS.create_process(OS.get_executable_path(),PackedStringArray(["--path",ProjectSettings.globalize_path("res://"),"res://workshop/runtime/playhouse.tscn","--","--show-ticket="+token]))
		if pid<0:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			_note("无法打开试演舞台",true)
		else:
			preview_pid=pid
			preview_file=path
			_note("试演窗口已启动 · 本次使用当前草稿")
		return
	show_host = load("res://workshop/runtime/playhouse.gd").new()
	get_tree().root.add_child(show_host)
	options=options.duplicate(true)
	options.preferred_skin=preferred_skin
	var mixer=load("res://workshop/ui/workshop_audio.gd").find_player(self)
	if mixer: options.audio_enabled=mixer.enabled
	error = show_host.launch(book,true,a,event,options)
	if error!="":
		show_host.queue_free()
		show_host = null
		_note(error,true)
		return
	hide()
	show_host.closed.connect(func():
		var result:Dictionary=show_host.return_data
		show_host = null
		show()
		_receive_rehearsal(result))

func step_back() -> bool:
	if confirm.visible:
		confirm.hide()
		pending=Callable()
		return true
	var field:=get_viewport().gui_get_focus_owner()
	if (field is TextEdit or (field is LineEdit and field.is_editing())) and is_ancestor_of(field):
		field.release_focus()
		return true
	if layout_view.visible and layout_view.cancel_input(): return true
	if layout_view.expanded_map and layout_view.visible:
		layout_view.expanded_map=false
		layout_view._fit_stage()
		return true
	if layout_view.clean:
		_toggle_guides()
		return true
	if graph.dismiss_overview(): return true
	if extra_bar.visible:
		extra_bar.hide()
		return true
	if adaptive.wide:
		_wide_stage()
		return true
	if adaptive.compact and adaptive.selected!=1:
		close_panel()
		return true
	return false

func _guard(cb: Callable) -> void:
	if not doc.dirty:
		cb.call()
		return
	_ask("当前修改尚未保存。放弃后无法恢复这些修改。",cb,true)

func _ask(text: String, cb: Callable, discard := false) -> void:
	pending = cb
	confirm.title = "有未保存的修改" if discard else "确认操作"
	confirm.ok_button_text = "放弃修改" if discard else "确定"
	confirm.cancel_button_text = "继续编辑" if discard else "取消"
	confirm.dialog_text = text
	confirm.popup_centered_clamped(Vector2i(560,220))
	if discard: confirm.get_cancel_button().grab_focus()

func _new() -> void:
	panel = "book"
	key = ""
	doc.create()
	_note("已新建剧本")

func _file(saving: bool) -> void:
	if local_library and saving:
		_saved(local_library.save(doc,true))
		return
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = "另存剧本" if saving else "打开剧本"
	if saving: dialog.current_file = doc.book.title.validate_filename()+".json"
	dialog.popup_centered_ratio(0.72)

func _chosen(file: String) -> void:
	if dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE: _load_file(file)
	else: _saved(doc.save(file,true))

func _load_file(file: String) -> void:
	var error := doc.open(file)
	if not error.is_empty():
		_note(error,true)
		return
	panel = "book"
	key = ""
	act_id = doc.book.entry
	scene_id = ""
	_note("已打开旧版剧本，请另存为自己的作品" if doc.source != "" else "已打开 · "+file.get_file())

func _save() -> void:
	if local_library: _saved(local_library.save(doc))
	elif doc.path == "": _file(true)
	else: _saved(doc.save())

func _saved(problem: String) -> void:
	if problem.is_empty(): Art.stamp(save_state)
	_note(problem if problem != "" else "已保存 · "+(str(doc.book.title) if local_library else doc.path),problem != "")

func _note(text: String, error := false) -> void:
	if not Engine.is_editor_hint() and is_inside_tree():
		var mixer=load("res://workshop/ui/workshop_audio.gd").find_player(self)
		if mixer and (error or text.begins_with("已导出") or text.begins_with("作品包已保存")):
			mixer.cue("hush" if error else "chime",1.0,-5.0)
			Art.reveal(status)
	status.visible=not text.is_empty()
	status.text = text
	status.tooltip_text = text
	if text.begins_with("已导出") or text.begins_with("作品包已保存"): Art.stamp(status)
	status.add_theme_color_override("font_color",Graph.ROSE if error else MINT)

func _clear(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

func _draft_changed() -> void:
	_read_report_key=""
	if program_desk.updating:
		_sync_header(doc.book)
		return
	_refresh_later()

func _refresh_later() -> void:
	if not _queued:
		_queued = true
		_refresh.call_deferred()

func _act(data: Dictionary) -> Dictionary:
	return Schema.find(data.acts,act_id)

func _label_state(bar:Control) -> Label:
	var label:=Label.new()
	label.size_flags_vertical=SIZE_SHRINK_CENTER
	label.add_theme_font_size_override("font_size",16)
	label.add_theme_stylebox_override("normal",WorkshopSkin.plate(WorkshopSkin.INK,WorkshopSkin.EDGE,5))
	bar.add_child(label)
	return label

func _refresh() -> void:
	_queued = false
	if not is_inside_tree(): return
	var book := doc.book
	if _act(book).is_empty(): act_id = book.acts[0].id
	var act := _act(book)
	if Schema.find(act.scenes,scene_id).is_empty(): scene_id = act.scenes[0].id
	if Schema.find(act.events,key).get("scene","") != scene_id: key = ""
	try_event.disabled = key.is_empty()
	_sync_header(book)
	if program_desk.visible: program_desk.display(book,act)
	_build_outline(book,act)
	_update_views(book,act)

func _sync_header(book:Dictionary) -> void:
	header.text = str(book.title)
	header.tooltip_text=header.text+" · 点击修改剧名"
	var unsaved:=doc.dirty or (doc.path.is_empty() and doc.source.is_empty())
	save_state.text="未保存" if unsaved else ("示范本" if not doc.source.is_empty() else "已保存")
	save_state.add_theme_color_override("font_color",Color("ffca78") if unsaved else WorkshopSkin.MINT)
	save_state.tooltip_text=header.text+" · "+save_state.text
	if local_library:
		save_btn.visible = doc.source.is_empty()
		var protected:=not doc.source.is_empty()
		var home:=save_btn.get_parent() if protected else extra_bar.get_child(0)
		if copy_btn.get_parent()!=home:
			copy_btn.reparent(home)
			home.move_child(copy_btn,save_btn.get_index() if protected else 1)
		copy_btn.visible = not doc.path.is_empty() or protected
	undo_btn.disabled = not doc.can_undo()
	redo_btn.disabled = not doc.can_redo()

func _rail(parent:Control,caption:String,action:Callable,selected:=false) -> Button:
	var b:=_button(parent,caption,action,selected)
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal=SIZE_EXPAND_FILL
	b.custom_minimum_size.y=42 if local_library else 35
	b.add_theme_font_size_override("font_size",17)
	b.tooltip_text=caption
	b.clip_text=true
	b.flat=not selected
	return b

func _mark_outline(id:String) -> void:
	if marked_cue==id: return
	for which in [marked_cue,id]:
		if not outline_links.has(which): continue
		var link:Button=outline_links[which]
		var active:bool=which==id
		link.flat=not active
		link.add_theme_color_override("font_color",WorkshopSkin.PAPER if active else Color("bbd1c6"))
		link.add_theme_color_override("font_focus_color",WorkshopSkin.PAPER if active else Color("bbd1c6"))
		if active: link.add_theme_stylebox_override("normal",WorkshopSkin.button_style("normal",true,6))
	marked_cue=id
	if outline_links.has(id): _reveal_outline.call_deferred(id)

func _reveal_outline(id:String) -> void:
	if marked_cue!=id or not outline_links.has(id) or not outline.is_visible_in_tree(): return
	outline.get_parent().ensure_control_visible(outline_links[id])

func _build_outline(book:Dictionary,act:Dictionary) -> void:
	outline_links.clear()
	marked_cue=""
	_clear(outline)
	var tabs:=_row(outline)
	for page in ["目录","角色","素材"]:
		var tab:=_button(tabs,page,_shelf.bind(page),shelf==page)
		tab.size_flags_horizontal=SIZE_EXPAND_FILL
		Ticket.tool(tab,shelf==page)
		tab.add_theme_font_size_override("font_size",17)
	if shelf=="素材":
		_assets(book)
		return
	if shelf=="角色":
		_label(outline,"演员表  ·  %d"%book.roles.size(),GOLD,18)
		for role in book.roles:
			var prefix:="玩家" if role.control=="player" else "配角"
			_rail(outline,prefix+"   /   "+role.name,open_panel.bind("role:"+role.id),panel=="role:"+role.id and adaptive.inspector_open)
		_button(outline,"＋ 添加角色",_add_role)
		_button(outline,"剧本与角色",open_panel.bind("book"))
		return
	var head:=_row(outline)
	_label(head,"全剧  ·  %d 幕"%book.acts.size(),GOLD,17)
	Ticket.tool(_button(head,"＋ 幕",_new_act))
	var counts:={}
	for cue in act.events: counts[cue.scene]=counts.get(cue.scene,0)+1
	for item in book.acts:
		var selected:bool=item.id==act_id
		var row:=_row(outline)
		var name_btn:=_rail(row,("▾  " if selected else "›  ")+item.name,_chapter.bind(item.id,scene_id if selected else item.scenes[0].id))
		name_btn.add_theme_color_override("font_color",GOLD if selected else WorkshopSkin.PAPER)
		if not selected: continue
		var edit:=_button(row,"编辑",open_panel.bind("act"))
		Ticket.tool(edit)
		edit.add_theme_font_size_override("font_size",15)
		edit.custom_minimum_size.y=38
		var paper:=PanelContainer.new()
		var rail:=WorkshopSkin.plate(Color("0d2227"),Color("31504c"),5)
		rail.border_width_left=2
		paper.add_theme_stylebox_override("panel",rail)
		outline.add_child(paper)
		var scenes:=VBoxContainer.new()
		paper.add_child(scenes)
		for sc in item.scenes:
			var b:=_rail(scenes,sc.name+"   ·   %d 段"%counts.get(sc.id,0),_chapter.bind(item.id,sc.id),scene_id==sc.id)
			if scene_id!=sc.id: b.add_theme_color_override("font_color",WorkshopSkin.PAPER)
			else: WorkshopSkin.button(b,false,6)
			if scene_id==sc.id:
				var index:=0
				for cue in story.scene_order(act,sc.id):
					index+=1
					var link:=_rail(scenes,"%02d   %s"%[index,cue.name],_jump_page.bind(cue.id))
					link.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
					link.add_theme_color_override("font_color",Color("bbd1c6"))
					link.add_theme_color_override("font_focus_color",Color("bbd1c6"))
					link.add_theme_font_size_override("font_size",16)
					outline_links[cue.id]=link
				_mark_outline(key)
		var add:=_rail(scenes,"＋ 添加一场",_new_scene)
		add.add_theme_color_override("font_color",WorkshopSkin.MINT)
	outline.add_child(HSeparator.new())
	_rail(outline,"剧本与角色",_inspect.bind("book"))
	_rail(outline,"剧本变量",_inspect.bind("variables"))
	_rail(outline,"剧情规则",_inspect.bind("rules"))
	if pending_assets.has(book.id): _button(outline,"取回待收素材",_recover_asset,true)

func _jump_page(id:String) -> void:
	if graph.visible:
		_locate(id)
		return
	if not story.visible: show_story()
	close_panel()
	key=id
	try_event.disabled=false
	graph.focus_event(id)
	story.mark(id)
	story.reveal.call_deferred(id)
	_mark_outline(id)

func _chapter(a:String,s:String) -> void:
	_go(a,s,"scene")
	if story.visible: close_panel()
	else: adaptive.show_page(1)

func _shelf(page:String) -> void:
	shelf=page
	_build_outline(doc.book,_act(doc.book))
	outline.get_parent().scroll_vertical=0
	Art.reveal(outline)

func _library(open:bool) -> void:
	_shelf("素材" if open else "目录")

func _role_fields(b:Dictionary,role:Dictionary) -> void:
	_field("角色名",b,role,"name")
	_option("由谁扮演",{"player":"玩家","npc":"NPC"},role.control,func(v): role.control=v; doc.commit(b))
	if role.control=="player" and b.mode!="race": _toggle("缺人时允许 NPC 替演",b,role,"substitute")
	StructurePanel.controls(self,"role",role.id)

func _add_role() -> void:
	var b:=doc.book.duplicate(true)
	var role:=Schema.role("角色 %d"%(b.roles.size()+1))
	b.roles.append(role)
	for a in b.acts:
		var offset:=layout_view.offset_x if a.id==act_id and layout_view.visible else 0.0
		a.opening.actors.append(Schema.actor(role.id,Placement.vacant_x(a.opening,offset,Vector2(270,488),190)))
	doc.commit(b)
	if shelf=="角色": open_panel("role:"+role.id)

func _assets(book:Dictionary) -> void:
	_label(outline,"表演素材")
	var asset_bar := _row(outline)
	var performance_bar := _row(outline)
	for pair in [[asset_bar,"＋ 动作",_make_asset.bind("action")],[asset_bar,"＋ 表情",_make_asset.bind("face")],
			[performance_bar,"＋ 台词",_new_line],[performance_bar,"＋ 录制",_make_asset.bind("recording")]]:
		var create:=_button(pair[0],pair[1],pair[2])
		create.size_flags_horizontal=SIZE_EXPAND_FILL
	if not book.assets.is_empty(): _button(outline,"查看素材用在哪",_inspect.bind("media"))
	if pending_assets.has(book.id): _button(outline,"取回待收素材",_recover_asset,true)
	var groups:={"action":"动作","face":"表情","line":"台词","recording":"录制"}
	for kind in groups:
		var items:Array=book.assets.filter(func(entry): return entry.kind==kind and not entry.has("link"))
		if items.is_empty(): continue
		_label(outline,"%s   /   %d"%[groups[kind],items.size()],MINT,16)
		for entry in items:
			var edit:=_inspect.bind("line:"+entry.id) if kind=="line" else studio.request.bind(entry,book.id)
			var open_asset:=_rail(outline,entry.name,edit)
			open_asset.tooltip_text=entry.name
	_button(outline,"剧情片段",open_panel.bind("pieces"))

func _update_views(book:Dictionary,act:Dictionary) -> void:
	var chosen := graph.selected_ids()
	if not chosen.has(key): chosen = [key]
	var report_key:=_read_report_key
	if report_key.is_empty():
		report_key=Practice.fingerprint(book)
		_read_report_key=report_key
		if not reports.has(report_key):
			var stored:=TrialHistory.read(book,report_key)
			if not stored.is_empty():
				if reports.size()>=16: reports.erase(reports.keys()[0])
				reports[report_key]=stored
	graph.checks=reports.get(report_key,{})
	review_button.disabled=graph.checks.is_empty()
	graph.book=book
	story.display(self,act,Schema.find(act.scenes,scene_id))
	graph.show_scene(book,act_id,scene_id,chosen)
	_stage_index(book,act)
	layout_view.show_plan(act,book.roles,layout_key,Schema.find(act.scenes,scene_id),book.assets,preferred_skin)
	if key=="" and panel in ["event","timeline"]: panel="scene"
	if adaptive.inspector_open or adaptive.compact and adaptive.selected==2:
		_inspect(panel)

func _go(a: String, s: String, tab: String) -> void:
	act_id = a
	scene_id = s
	key = ""
	panel = "layout" if layout_view.visible else tab
	layout_key = ""
	_refresh_later()

func _locate(id: String) -> void:
	adaptive.show_page(1)
	if layout_view.visible or program_desk.visible: _switch_view(false)
	for part in doc.book.acts:
		var cue := Schema.find(part.events,id)
		if cue.is_empty(): continue
		if part.id != act_id or cue.scene != scene_id:
			act_id = part.id
			scene_id = cue.scene
			key = id
			panel = "event"
			_refresh()
		graph.focus_event(id)
		section=cue.routes[0].id if story.visible and cue.routes.size()==1 else ""
		_select(id)
		if story.visible: adaptive.show_page(2)
		return
	_note("该事件已移除",true)

func _path_hint(active:bool) -> void:
	path_hint.text="拖到下一段，或松在空白处新建" if active else "拖票边的箭头连线，点线修改"
	path_hint.add_theme_color_override("font_color",GOLD if active else MINT)
	if active: Art.reveal(path_hint)
	elif OS.has_feature("mobile"): path_hint.text="单指拖动空白处平移，轻点连线修改"

func _graph_path(id:String, rid:String, part:String) -> void:
	if part=="condition":
		var cue:=Schema.find(_act(doc.book).events,id)
		var route:=Schema.find(cue.get("routes",[]),rid)
		if route.is_empty(): return
		var kind:String=route.when.kind
		part="target" if route_words.TARGETS.has(kind) else "verb" if kind in route_words.SIMPLE else "details"
	route_words.open(self,id,rid,part)

func _select(id: String, focus_section: String="") -> void:
	if graph.visible: section=focus_section
	key = id
	_mark_outline(id)
	story.mark(id)
	try_event.disabled = key.is_empty()
	_inspect("event")

func _new_act() -> void:
	var draft := doc.book.duplicate(true)
	var act := Schema.act("第 %d 幕" % (draft.acts.size()+1),draft.roles)
	draft.acts.append(act)
	for rule in draft.rules:
		if rule.mode!="jump":
			if not rule.has("by_act"): rule.by_act={}
			rule.by_act[act.id]=""
	_go(act.id,act.scenes[0].id,"act")
	doc.commit(draft)
	open_panel("layout" if layout_view.visible else "act")

func _new_scene() -> void:
	var draft := doc.book.duplicate(true)
	var act := _act(draft)
	var scene := {"id":Schema.uid("scene"),"name":"第 %d 场" % (act.scenes.size()+1)}
	act.scenes.append(scene)
	_go(act_id,scene.id,"scene")
	doc.commit(draft)
	open_panel("layout" if layout_view.visible else "scene")

func _new_event(point := Vector2.INF) -> void:
	var draft := doc.book.duplicate(true)
	var act := _act(draft)
	if not point.is_finite():
		point = graph.next_card_position(key)
	var cue := Schema.event(scene_id,"第 %d 段" % (act.events.size()+1),point)
	act.events.append(cue)
	if act.entry == "": act.entry = cue.id
	key = cue.id
	panel = "event"
	section=""
	adaptive.inspector_open=true
	if story.visible: adaptive.show_page(2)
	doc.commit(draft)
	graph.focus_event.call_deferred(key)

func _copy(ids: Array) -> void:
	if ids.is_empty(): return
	_paste_count = 0
	_note("已复制 %d 个事件" % doc.copy_events(act_id,ids))

func _paste() -> void:
	_paste_count += 1
	var added := doc.paste_events(act_id,scene_id,Vector2(64,80)*_paste_count)
	if not added.is_empty():
		key = added[0]
		panel = "event"
		graph.focus_event.call_deferred(key)
	else: _note("请先复制事件")

func _remove(ids: Array) -> void:
	if ids.is_empty(): return
	for id in ids:
		if Schema.find(_act(doc.book).events,id).has("link"):
			_note("先解除关联再删除片段中的事件",true)
			return
	_ask("删除选中的 %d 个事件？指向它们的分支将保留为待连接。" % ids.size(),_delete_events.bind(ids))

func _delete_events(ids: Array) -> void:
	var draft := doc.book.duplicate(true)
	for act in draft.acts:
		for rule in act.rules:
			if ids.has(rule.to): rule.to=""
		act.events = act.events.filter(func(c): return not ids.has(c.id))
		if ids.has(act.entry): act.entry = "" if act.events.is_empty() else act.events[0].id
		for cue in act.events:
			for r in cue.routes:
				if ids.has(r.to): r.to = ""
	for rule in draft.rules:
		if ids.has(rule.to): rule.to=""
		# Keep missing per-act targets distinguishable from intentionally disabled acts.
	key = ""
	panel = "scene"
	doc.commit(draft)

func _field(caption: String, data: Dictionary, obj: Dictionary, prop: String) -> void:
	_label(props,caption)
	var e := LineEdit.new()
	e.text = str(obj.get(prop,""))
	e.custom_minimum_size.y = 44 if local_library else 34
	if panel in ["event","layout","act","scene","book"]: Ticket.ruled(e)
	props.add_child(e)
	var submit := func():
		if e.text != str(obj.get(prop,"")):
			obj[prop] = e.text
			doc.commit(data)
	e.focus_exited.connect(submit)
	e.text_submitted.connect(func(_v): e.release_focus())

func _option(caption: String, options: Dictionary, current: String, cb: Callable, host:Control=props) -> void:
	if caption != "": _label(host,caption)
	var menu := OptionButton.new()
	menu.fit_to_longest_item = false
	menu.custom_minimum_size.y = 44 if local_library else 34
	var keys := options.keys()
	for k in keys: menu.add_item(options[k])
	menu.select(keys.find(current))
	menu.item_selected.connect(func(i): cb.call(keys[i]))
	host.add_child(menu)

func _names(rows: Array) -> Dictionary:
	var options := {}
	for r in rows: options[r.id] = r.get("name",r.get("kind",""))
	return options

func _number(caption: String, data: Dictionary, obj: Dictionary, prop: String, low: float, high: float, increment := 1.0) -> void:
	var row := _row(props)
	_label(row,caption)
	var spin := SpinBox.new()
	spin.step = increment
	spin.min_value = low
	spin.max_value = high
	spin.value = obj.get(prop,low)
	Ticket.ruled(spin.get_line_edit())
	spin.alignment=HORIZONTAL_ALIGNMENT_CENTER
	if local_library:
		spin.custom_minimum_size=Vector2(110,44)
		var field:=spin.get_line_edit()
		field.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL if increment<1.0 or low<0.0 else LineEdit.KEYBOARD_TYPE_NUMBER
	spin.value_changed.connect(func(v):
		obj[prop] = int(v) if prop in ["limit","mistakes"] else v
		doc.commit(data,prop+str(spin.get_instance_id())))
	row.add_child(spin)

const StructurePanel=preload("res://workshop/ui/structure_panel.gd")
const AssetUses=preload("res://workshop/core/asset_uses.gd")

func _media_panel(b:Dictionary,tab:String) -> void:
	_label(props,"素材使用位置",MINT,19)
	var options:={"":"选择素材…"}
	for asset in b.assets:
		if not asset.has("link"): options[asset.id]={"action":"动作","face":"表情","line":"台词","recording":"录制"}.get(asset.kind,"素材")+" · "+asset.name
	var id:=tab.trim_prefix("media:") if tab!="media" else ""
	if not options.has(id): id=""
	_option("",options,id,func(v): _inspect("media:"+v))
	if id=="": return
	var rows:=AssetUses.collect(b,id)
	if rows.is_empty():
		_label(props,"还没有剧情或开场在使用。")
		_button(props,"删除未使用素材",func(): _ask("删除「"+options[id]+"」？",_remove_media.bind(id)))
	else:
		_label(props,"共 %d 处 · 点击定位"%rows.size(),GOLD)
		for row in rows: _button(props,row.label,_visit_media.bind(row)).clip_text=true

func _visit_media(row:Dictionary) -> void:
	if not row.has("object"):
		_show_problem(row)
		return
	var part:=Schema.find(doc.book.acts,row.act)
	if part.is_empty(): return
	_go(part.id,part.scenes[0].id,"layout")
	_switch_view(true)
	layout_key=row.object
	adaptive.show_page(1)
	_choose_object.call_deferred(row.object)

func _remove_media(id:String) -> void:
	var draft:=doc.book.duplicate(true)
	var asset:=Schema.find(draft.assets,id)
	if asset.is_empty() or asset.has("link") or not AssetUses.collect(draft,id).is_empty(): return
	draft.assets.erase(asset)
	panel="media"
	doc.commit(draft)

func _drawer(title:String,token:String) -> void:
	adaptive.inspector_open=true
	adaptive.show_page(adaptive.selected)
	drawer_context.hide()
	drawer_label.text=title
	drawer_label.tooltip_text=title
	if page_token!=token:
		props.get_parent().scroll_vertical=0
		Art.reveal(props)
	page_token=token

func close_panel() -> void:
	adaptive.inspector_open=false
	_select_stage_index()
	adaptive.show_page(1)
	page_token=""
	story.mark(key)

func open_panel(tab:String) -> void:
	adaptive.show_page(2)
	_inspect(tab)

func _inspect(tab: String) -> void:
	var title:String={"guide":"图文说明","book":"剧本与角色","act":"幕设置","scene":"场次设置","event":"剧情","layout":"布置舞台","variables":"剧本变量","rules":"剧情规则","practice":"试演设置","local_trial":"局部试演","diagnostics":"检查剧本","report":"试演记录","timeline":"时间轴","pieces":"剧情片段","find_event":"查找剧情"}.get(tab,"编辑")
	_drawer(title,tab+act_id+scene_id+key+section+layout_key)
	if tab in ["event","timeline"] and story.numbers.has(key):
		var selected:=Schema.find(_act(doc.book).events,key)
		var topic:="时间轴" if tab=="timeline" else "段落设置"
		if tab=="event":
			if section=="effects": topic="演出效果"
			elif section=="new_route": topic="添加分支"
			elif not Schema.find(selected.get("routes",[]),section).is_empty(): topic="编辑分支"
		drawer_context.text="第 %02d 段   /   %s"%[story.numbers[key],topic]
		drawer_context.show()
		drawer_label.text=selected.get("name","未命名段落")
		drawer_label.tooltip_text=drawer_label.text
	if panel!=tab: Art.reveal(props)
	if adaptive.compact and (tab in ["practice","local_trial","report","pieces","find_event"] or adaptive.selected==0 and not adaptive.paired_outline and tab not in ["act","scene","layout"]): adaptive.show_page(2)
	if tab=="diagnostics":
		_check_book()
		return
	panel = tab
	_select_stage_index()
	_clear(props)
	if tab=="guide":
		guide.show_panel(self)
		return
	var b := doc.book.duplicate(true)
	var act := _act(b)
	if tab=="media" or tab.begins_with("media:"): _media_panel(b,tab)
	elif tab=="report": rehearsal.show_report(self)
	elif tab=="practice": rehearsal.show_settings(self)
	elif tab=="local_trial": rehearsal.local_settings(self)
	elif tab=="find_event": preload("res://workshop/ui/event_finder.gd").show_panel(self)
	elif tab=="pieces": pieces.browse(self)
	elif tab=="variables": Cues.variables(self,b)
	elif tab=="rules": rule_panel.show_panel(self,b,act)
	elif tab=="report_config": Cues.report_config(self,b)
	elif tab=="timeline" and key!="": Cues.timeline(self,b,Schema.find(act.events,key))
	elif tab.begins_with("line:"):
		var line := Schema.find(b.assets,tab.trim_prefix("line:"))
		if not line.is_empty(): _edit_line(b,line)
		else: _inspect("book")
	elif tab == "layout":
		_layout_panel(b,act)
	elif tab == "book":
		_label(props,"剧本资料",MINT,19)
		_field("剧名",b,b,"title")
		_button(props,"编辑开演戏单",show_program,true)
		var cover:=preload("res://workshop/ui/play_cover.gd").new(b.get("cover","moon"))
		cover.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		props.add_child(cover)
		_option("封面",Schema.COVERS,b.get("cover","moon"),func(v): b.cover=v;doc.commit(b))
		_option("类型",MODES,b.mode,func(v): b.mode=v; doc.commit(b))
		_number("最少真人",b,b,"min_players",1,64)
		_number("最多真人",b,b,"max_players",1,64)
		_number("整场限时（秒）",b,b,"show_seconds",0,86400)
		_label(props,"0 不限时。整场计时跨幕继续，归零时谢幕。",MINT,14)
		_option("开演幕",_names(b.acts),b.entry,func(v): b.entry=v; doc.commit(b))
		if b.mode=="race": _label(props,"竞技空位不补人。剧情 NPC 照常出场。",MINT,14)
		for role in b.roles: _role_fields(b,role)
		_button(props,"＋ 添加角色",_add_role)
	elif tab.begins_with("role:"):
		var role:=Schema.find(b.roles,tab.trim_prefix("role:"))
		if role.is_empty(): _inspect("book")
		else:
			drawer_label.text=role.name
			_role_fields(b,role)
	elif tab == "act":
		_label(props,"幕设置",MINT,19)
		_field("幕名",b,act,"name")
		StructurePanel.controls(self,"act",act.id)
		_button(props,"编辑开演戏单",show_program,true)
		Cues.swap_options(self,b,act)
		Cues.inheritance(self,b,act)
		_option("入口事件",_names(act.events),act.entry,func(v): act.entry=v; doc.commit(b))
	elif tab == "scene" or key == "":
		_field("场名",b,Schema.find(act.scenes,scene_id),"name")
		StructurePanel.controls(self,"scene",scene_id)
		_button(props,"布置本场换景",_edit_scene_flats)
	else:
		var cue := Schema.find(act.events,key)
		if cue.is_empty(): return
		if pieces.inspect(self,b,cue): return
		var only:=Schema.find(cue.routes,section)
		if not only.is_empty() or (section=="new_route" and route_words.adding==cue.id):
			route_words.draw(self,b,cue,only)
			return
		if not story.visible or section!="effects":
			_field("段落名称",b,cue,"name")
			_field("给演员的提示",b,cue,"prompt")
			_actor_notes(b,cue)
			_number("限时（秒，0 不限）",b,cue,"seconds",0,3600)
			if story.visible:
				_label(props,"接下来",MINT,19)
				for branch in cue.routes:
					var text:=story.condition(branch.when,act,cue)+" → "+str(Graph.EXITS.get(branch.to,story.locations.get(branch.to,"待连接")))
					_button(props,text,edit_cue.bind(cue.id,branch.id)).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				_button(props,"＋ 添加分支",route_words.open.bind(self,cue.id,"","verb"),true)
				_button(props,"灯光与演出效果",edit_cue.bind(cue.id,"effects"))
				var controls:=_row(props)
				_button(controls,"复制",_copy.bind([cue.id]))
				_button(controls,"粘贴",_paste)
				_button(controls,"删除",_remove.bind([cue.id]))
				return
		_label(props,"演出效果",MINT,19)
		_button(props,"演出时间轴  ·  %d 个时间点" % cue.timeline.size(),_inspect.bind("timeline"))
		var effects_guard:=Cues.group_guard(self,cue,"effects")
		for index in cue.effects.size():
			Cues.effect(self,b,cue.effects[index],cue,"effects",index,effects_guard)
			_button(props,"移除指令",func(): cue.effects.remove_at(index); doc.commit(b))
		_button(props,"＋ 演出指令",func(): cue.effects.append({"kind":"applause"}); doc.commit(b))

func _actor_notes(b:Dictionary,cue:Dictionary) -> void:
	var notes:Dictionary=cue.get("role_prompts",{})
	var cast:={}
	for entry in b.roles:
		if entry.control=="player": cast[entry.id]=entry.name
	if cast.size()<2 and notes.is_empty(): return
	var fields:=VBoxContainer.new()
	var fold:=_button(props,"分角色提示  ·  %d"%notes.size(),func(): fields.visible=not fields.visible)
	fold.toggle_mode=true
	fold.button_pressed=not notes.is_empty()
	fields.visible=fold.button_pressed
	props.add_child(fields)
	_label(fields,"只给本人看，留空使用共用提示",MINT,14)
	for key in notes:
		if not cast.has(key): cast[key]="角色已失效 · 清空以删除"
	for key in cast:
		_label(fields,cast[key])
		var field:=LineEdit.new()
		field.max_length=preload("res://workshop/core/prompts.gd").LIMIT
		field.custom_minimum_size.y=46 if local_library else 34
		field.text=notes.get(key,"")
		field.placeholder_text="同共用提示"
		field.set_meta("recipient",key)
		fields.add_child(field)
		field.text_submitted.connect(func(_text): field.release_focus())
		field.focus_exited.connect(func():
			var text:=field.text.strip_edges()
			if text==notes.get(key,""): return
			if text.is_empty(): notes.erase(key)
			else: notes[key]=text
			if notes.is_empty(): cue.erase("role_prompts")
			else: cue.role_prompts=notes
			doc.commit(b))

func _toggle(text: String, b: Dictionary, obj: Dictionary, prop: String) -> void:
	var check := CheckBox.new()
	check.text = text
	check.button_pressed = obj.get(prop,false)
	check.toggled.connect(func(v): obj[prop]=v; doc.commit(b))
	props.add_child(check)

func _new_line() -> void:
	var b := doc.book.duplicate(true)
	var line := {"kind":"line","name":"新台词","id":Schema.uid("line"),"data":{"words":[],"mode":"path","match":"exact","locks":{}}}
	b.assets.append(line)
	panel = "line:"+line.id
	adaptive.inspector_open=true
	adaptive.show_page(2)
	doc.commit(b)

func _word_field(caption: String, b: Dictionary, data: Dictionary, field: String) -> void:
	_label(props,caption)
	var edit := LineEdit.new()
	edit.text = " ".join(data.get(field,[]))
	edit.placeholder_text = "例：他 不会 回来 了"
	edit.custom_minimum_size.y = 46
	props.add_child(edit)
	var split:=_label(props,"",MINT,16)
	split.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	split.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	var preview:=func(value:String):
		var tokens:=Lines.split(value)
		split.text="用空格隔开每张词牌" if tokens.is_empty() else "%d 张词牌   %s"%[tokens.size(),"  /  ".join(tokens)]
	edit.text_changed.connect(preview)
	preview.call(edit.text)
	edit.text_submitted.connect(func(_text): edit.release_focus())
	edit.focus_exited.connect(func():
		var tokens := Lines.split(edit.text)
		if tokens==data.get(field,[]): return
		data[field]=tokens
		if field=="words":
			for key in data.get("locks",{}).keys():
				if not tokens.has(key): data.locks.erase(key)
		doc.commit(b))

func _edit_line(b: Dictionary, asset: Dictionary) -> void:
	var d: Dictionary = asset.data
	if not d.has("locks"): d.locks={}
	var resume:=Schema.find(Schema.find(_act(b).events,key).get("routes",[]),section)
	if not resume.is_empty() and (story.visible or graph.visible):
		_button(props,"‹ 返回剧情条件",edit_cue.bind(key,section))
	_label(props,"台词与词库",MINT,19)
	_field("台词名",b,asset,"name")
	_word_field("词语（空格分开）",b,d,"words")
	var cast := {"":"所有演员"}
	cast.merge(_names(b.roles))
	_option("谁可以说",cast,d.get("role",""),func(v): d.role=v; doc.commit(b))
	var choices := {"":"所有事件"}
	var letters := {"":"直接显示"}
	for part in b.acts:
		for event in part.events: choices[event.id]=part.name+" / "+event.name
		for item in part.opening.props:
			if item.kind=="Letter": letters[item.id]=part.name+" / "+item.name
	var selected: Array = d.get("events",[])
	_option("可用时机",choices,"" if selected.is_empty() else selected[0],func(v): d.events=[] if v=="" else [v]; doc.commit(b))
	_option("组词方式",Lines.MODES,d.get("mode","path"),func(v): d.mode=v; doc.commit(b))
	_option("判定方式",Lines.MATCH,d.get("match","exact"),func(v): d.match=v; doc.commit(b))
	if d.get("match")=="keywords": _word_field("必须说出的词",b,d,"keywords")
	var problem := Lines.issue(d)
	if problem!="": _label(props,problem,Color("ff9880"))
	_label(props,"阅读解锁",MINT,18)
	if letters.size()==1: _label(props,"在开场布置里加入信封即可设限。")
	var used := {}
	for token in d.words:
		if used.has(token): continue
		used[token] = true
		var rule: Dictionary = d.locks.get(token,{})
		_option("「"+token+"」",letters,rule.get("letter",""),func(id):
			if id=="": d.locks.erase(token)
			else: d.locks[token]={"letter":id,"clue":token}
			doc.commit(b))
		if not rule.is_empty():
			_field("需读到",b,rule,"clue")
			var phrases := preload("res://props/letter.gd").new()
			for line in phrases.lines: _label(props,line,Color("beac99"),14)
			phrases.free()

func _change_condition(b:Dictionary,cue:Dictionary,cond:Dictionary,v:String) -> void:
	var old := cond.duplicate(true)
	cond.clear()
	cond.kind = v
	if v in ["all","any","not","sequence","each"]:
		cond.children = old.get("children",[old]) if v!="not" else [old]
		if v!="not" and cond.children.size()==1: cond.children.append({"kind":"fall","role":b.roles[0].id})
	elif v=="result": cond.value="success"
	elif v=="show_timeout":
		if b.get("show_seconds",0)==0: b.show_seconds=180
	elif v=="timeout" and cue.id=="@rules": cond.seconds=15
	elif v=="timeout" and cue.seconds==0: cue.seconds=15
	elif v not in ["timeout","auto","variable"]: cond.role = b.roles[0].id

func _condition(b: Dictionary, cue: Dictionary, branch: Dictionary, cond: Dictionary, depth: int, path: Array = [], show_kind:=true) -> void:
	var kinds:=route_words.KINDS.duplicate()
	if cue.id=="@rules":
		kinds["timeout"]="本幕开始后"
		kinds.erase("result")
	if depth>=12:
		for group in ["all","any","not","sequence","each"]: kinds.erase(group)
	if show_kind:
		_option("当" if depth==0 else "",kinds,cond.kind,func(v):
			_change_condition(b,cue,cond,v)
			doc.commit(b))
	if cond.kind in ["all","any","not","sequence","each"]:
		if cond.kind=="each": _label(props,"各项完成后保留，直到离开本事件",MINT,14)
		if cond.kind=="sequence":
			_number("步骤间隔上限（秒）",b,cond,"seconds",0,3600,0.1)
			_option("做错动作或说错台词",{"ignore":"忽略失误","count":"限制失误次数"},"count" if cond.has("mistakes") else "ignore",func(v):
				if v=="count": cond.mistakes=0
				else: cond.erase("mistakes")
				doc.commit(b))
			if cond.has("mistakes"): _number("允许失误次数",b,cond,"mistakes",0,999)
			if cond.has("mistakes") or cond.get("seconds",0)>0:
				_option("超时或超过允许次数",{"again":"从第一步重来","stop":"本次不能重试"},"again" if cond.get("retry",true) else "stop",func(v):
					if v=="again": cond.erase("retry")
					else: cond.retry=false
					doc.commit(b))
				if not cond.get("retry",true): _label(props,"建议再连一条超时分支，避免演出停在这里。",GOLD,14)
		for idx in cond.get("children",[]).size():
			var line := _row(props)
			_label(line,"条件 %d" % (idx+1),MINT)
			if idx>0 and cond.kind=="sequence":
				_button(line,"上移",func():
					var child: Dictionary = cond.children.pop_at(idx)
					cond.children.insert(idx-1,child)
					doc.commit(b))
			if cond.children.size()>1: _button(line,"移除",func(): cond.children.remove_at(idx); doc.commit(b))
			_condition(b,cue,branch,cond.children[idx],depth+1,path+[idx])
		if cond.kind!="not": _button(props,"＋ 子条件",func(): cond.children.append({"kind":"fall","role":b.roles[0].id}); doc.commit(b))
		_label(props,"以上 · "+str(kinds.get(cond.kind,"组合")),MINT)
		return
	if cond.kind=="show_timeout":
		_label(props,"整场 %d 秒 · 请连接到谢幕或失败出口。"%int(b.get("show_seconds",0)),MINT,14)
		return
	if cond.kind=="timeout" and cue.id=="@rules":
		_number("开幕后秒数",b,cond,"seconds",0.1,86400,0.1)
		return
	if cond.kind=="timeout":
		_number("触发时间（秒）",b,cond,"seconds",0,3600,0.1)
		var at:=float(cond.get("seconds",0))
		if at==0: _label(props,"填 0 跟随事件限时。",MINT,14)
		elif depth==0 and branch.get("mode","jump")=="jump" and cue.seconds>0 and at>cue.seconds:
			_label(props,"超时后还可补救 %.1f 秒。"%(at-cue.seconds),GOLD,14)
		return
	if cond.kind=="auto": return
	if cond.kind=="variable":
		Cues.variable_ref(self,b,cond,true)
		return
	var cast := {"":"任意演员"}
	cast.merge(_names(b.roles))
	_option("演员",cast,cond.get("role",""),func(v): cond.role=v; doc.commit(b))
	if cond.kind in ["noise","aside"]:
		_label(props,"没选词就拉嘴唇时触发" if cond.kind=="noise" else "说完一句，且没命中本事件的台词时触发",MINT,14)
		return
	if cond.kind in ["support","close_to"]:
		var targets:={"":"请选择另一位演员"}
		for other in b.roles:
			if other.id!=cond.get("role",""): targets[other.id]=other.name
		_option("扶住谁" if cond.kind=="support" else "走近谁",targets,cond.get("target_role",""),func(v): cond.target_role=v; doc.commit(b))
		_number("保持秒数",b,cond,"seconds",0,300,0.1)
		if cond.kind=="support": _label(props,"拖动空手，扶住对方靠近自己一侧的肩膀。",MINT,14)
		return
	if cond.kind=="bag":
		var choices:={"":"请选择包内道具"}
		for item in _act(b).opening.props:
			if item.get("bag","")!="" and cond.get("role","") in ["",item.bag]: choices[item.id]=item.name
		_option("包内道具",choices,cond.get("ref",""),func(v): cond.ref=v;doc.commit(b))
		_option("交互结果",{"opened":"打开挎包特写","completed":"取出道具","cancelled":"中途退出"},cond.get("value","completed"),func(v): cond.value=v;doc.commit(b))
		if choices.size()==1: _label(props,"先把信封或戒指装进演员的挎包",MINT,14)
		return
	if cond.kind=="door":
		var doors:={"":"请选择入口门"}
		doors.merge(_names(_act(b).opening.get("doors",[])))
		_option("入口门",doors,cond.get("ref",""),func(v): cond.ref=v;doc.commit(b))
		_option("交互结果",{"opened":"进入特写","completed":"推开门","cancelled":"中途退出"},cond.get("value","completed"),func(v): cond.value=v;doc.commit(b))
		if doors.size()==1: _label(props,"先在开场布置中添加入口门",MINT,14)
		return
	if cond.kind=="area":
		var areas:={"":"请选择区域"}
		areas.merge(_names(_act(b).opening.get("areas",[])))
		_option("区域",areas,cond.get("ref",""),func(v): cond.ref=v; doc.commit(b))
		_number("连续停留（秒）",b,cond,"seconds",0,3600,0.1)
		if areas.size()==1: _label(props,"先在开场舞台添加区域",MINT,14)
		return
	if cond.kind=="result":
		_option("结果",{"success":"已完成","deviated":"录制偏离","unavailable":"目标不可用","busy":"演员或道具正忙","interrupted":"任务被打断"},cond.get("value","success"),func(v): cond.value=v; doc.commit(b))
		var refs:={"":"任意道具"}
		refs.merge(_names(_act(b).opening.props))
		refs.merge(_names(b.assets.filter(func(a): return a.kind=="recording")))
		_option("限定道具或录制",refs,cond.get("ref",""),func(v): cond.ref=v; doc.commit(b))
		return
	if cond.kind in ["detail","read"]:
		var reading: bool = cond.kind=="read"
		var choices := {"":"请选择信件" if reading else "请选择互动道具"}
		for item in _act(b).opening.props:
			var data := Opening.Registry.lookup(item.kind)
			if (reading and item.kind=="Letter") or (not reading and data.closeup_scene):
				choices[item.id] = item.name
		_option("信件" if reading else "互动道具", choices, cond.get("ref",""),func(id):
			cond.ref=id
			cond.erase("game")
			doc.commit(b))
		if cond.kind=="detail":
			var selected := Schema.find(_act(b).opening.props,cond.get("ref",""))
			var prop := Opening.Registry.lookup(selected.get("kind",""))
			if prop and not prop.alternatives.is_empty():
				_option("特写玩法",prop.game_options(),cond.get("game",""),func(game):
					if game=="": cond.erase("game")
					else: cond.game=game
					doc.commit(b))
				_label(props,"同一道具，下个事件可换玩法。",MINT,14)
			_option("交互结果",{"opened":"打开","completed":"完成","cancelled":"中途退出"},cond.get("value","completed"),func(v): cond.value=v; doc.commit(b))
		else:
			_field("读到的内容（留空为读完整封信）",b,cond,"value")
		return
	var kind: String = "line" if cond.kind=="voice" else cond.kind
	if kind=="hand_prop":
		var options:={"":"请选择单手道具"}
		for item in _act(b).opening.props:
			if Opening.Registry.lookup(item.kind).one_hand(): options[item.id]=item.name
		_option("手中道具",options,cond.get("ref",""),func(v): cond.ref=v;doc.commit(b))
		var gestures:={"":"请选择手势"}
		gestures.merge(preload("res://workshop/core/hand_pose.gd").NAMES)
		_option("手势",gestures,cond.get("value",""),func(v): cond.value=v;doc.commit(b))
		_number("保持秒数",b,cond,"seconds",0,300,0.1)
		return
	if kind in ["action","line","face","take_prop","hold_prop","lift_prop"]:
		var rows: Array = _act(b).opening.props.filter(func(item):return Opening.Registry.lookup(item.kind).portable()) if kind.ends_with("prop") else b.assets.filter(func(a):return a.kind==kind)
		var options := {"":"请选择目标"}
		options.merge(_names(rows))
		if kind=="face":
			for face in rows:
				if route_words.Catalog.expand(face).has("mood"): options.erase(face.id)
		_option("固定表情 · 蓝色虚影" if kind=="face" else "目标",options,cond.get("ref",""),func(v): cond.ref=v; doc.commit(b))
		if kind=="line" and (story.visible or graph.visible) and cue.id!="@rules":
			_button(props,"＋ 写一句新台词",func():
				_line_for_condition(b,cond))

		elif kind.ends_with("prop") and rows.is_empty():
			_button(props,"去舞台摆放道具",_switch_view.bind(true))
		if kind=="face":
			var moods:={"":"选择笼统表情…"}
			for mood in route_words.Catalog.Legacy.MOODS: moods[mood]=mood
			_option("笼统表情",moods,route_words.Catalog.expand(Schema.find(rows,cond.get("ref",""))).get("mood",""),func(value):
				if value!="":
					cond.ref=route_words.mood_asset(b,value)
					doc.commit(b))
		if kind in ["action","face"]:
			_button(props,"＋ 就地制作素材",_make_condition_asset.bind(kind,branch,path))
		if kind in ["action","face","hold_prop","lift_prop"]:
			_hold_time(b,cond)

func _winner(b: Dictionary, branch: Dictionary, id: String) -> void:
	var list:Array=branch.get("winners",[]).duplicate()
	if id in list: list.erase(id)
	else: list.append(id)
	if list.is_empty(): branch.erase("winners")
	else: branch.winners=list
	doc.commit(b)

func _line_for_condition(b:Dictionary,cond:Dictionary) -> void:
	var line:={"kind":"line","name":"新台词 %d"%(b.assets.size()+1),"id":Schema.uid("line"),"data":{"words":[],"mode":"path","match":"exact","locks":{}}}
	b.assets.append(line)
	cond.ref=line.id
	doc.commit(b)
	open_panel("line:"+line.id)

func _hold_time(b:Dictionary,cond:Dictionary) -> void:
	if cond.has("seconds"):
		_number("保持秒数",b,cond,"seconds",0,300,0.1)
		_button(props,"恢复默认时长",func(): cond.erase("seconds"); doc.commit(b))
	else: _button(props,"自定义保持时长",func(): cond.seconds=0.5; doc.commit(b))

func _winner_choices(b:Dictionary,branch:Dictionary) -> void:
	_label(props,"获胜角色 · 不选则全场谢幕",MINT,15)
	for actor in b.roles:
		if actor.control!="player": continue
		var selected:bool=actor.id in branch.get("winners",[])
		_button(props,("✓  " if selected else "＋  ")+actor.name,_winner.bind(b,branch,actor.id),selected)
	for id in branch.get("winners",[]):
		if Schema.find(b.roles,id).get("control")!="player": _button(props,"移除失效角色 · "+str(id),_winner.bind(b,branch,id))

func _branch_options(b:Dictionary,branch:Dictionary) -> void:
	_number("优先级",b,branch,"priority",-100,100)
	_number("次数（0 不限）",b,branch,"limit",0,500)
	_number("冷却秒数",b,branch,"cooldown",0,3600)
	_toggle("允许提前完成",b,branch,"early")
	_option("处理方式",{"jump":"跳转","insert":"插入后返回","parallel":"并行演出"},branch.mode,func(v):
		branch.mode=v
		if v!="jump": branch.erase("winners")
		doc.commit(b))

func _branch(b: Dictionary, cue: Dictionary, branch: Dictionary) -> void:
	props.add_child(HSeparator.new())
	_condition(b,cue,branch,branch.when,0)
	var config := CheckButton.new()
	config.text = "更多规则"
	props.add_child(config)
	var advanced := VBoxContainer.new()
	advanced.hide()
	props.add_child(advanced)
	config.toggled.connect(advanced.set_visible)
	var parent := props
	props = advanced
	_branch_options(b,branch)

	props = parent
	var targets := {"":"待连接"}
	targets.merge(Graph.EXITS)
	for part in b.acts:
		for dest in part.events: targets[dest.id] = part.name+" / "+dest.name
	_option("接下来",targets,branch.to,func(v):
		branch.to=v
		if v!="@end": branch.erase("winners")
		doc.commit(b))
	if branch.to=="" and story.visible and cue.id!="@rules":
		var next_row:=_row(props)
		_button(next_row,"＋ 接着写",continue_story.bind(cue.id,branch.id),true).size_flags_horizontal=SIZE_EXPAND_FILL
		if branch.mode=="jump":
			_button(next_row,"谢幕",func(): branch.to="@end"; doc.commit(b)).size_flags_horizontal=SIZE_EXPAND_FILL
	if branch.to=="@end" and branch.mode=="jump" and (b.roles.size()>1 or branch.has("winners")):
		_winner_choices(b,branch)

	_button(props,"删除规则" if cue.id=="@rules" else "删除分支",func(): cue.routes.erase(branch); doc.commit(b))

func edit_cue(id:String,part:String) -> void:
	section=part
	if graph.visible: graph.mark_event(id)
	else: graph.focus_event(id)
	adaptive.show_page(2)
	_select(id,part)

func follow_story(id:String) -> void:
	for part in doc.book.acts:
		var cue:=Schema.find(part.events,id)
		if cue.is_empty(): continue
		_go(part.id,cue.scene,"scene")
		close_panel()
		key=id
		story.reveal.call_deferred(id)
		return

func add_route(id:String,kind:String,destination:="") -> void:
	var draft:=doc.book.duplicate(true)
	var act:=_act(draft)
	var cue:=Schema.find(act.events,id)
	if cue.is_empty() or cue.has("link"): return
	var when:={"kind":"fall","role":draft.roles[0].id}
	_change_condition(draft,cue,when,kind)
	if kind in ["all","each","any","sequence"]:
		when.children[1]={"kind":"noise","role":draft.roles[0].id}
	if route_words.TARGETS.has(kind):
		when.role=draft.roles[0].id
		var rows:Array=route_words.rows(draft,act,kind)
		if rows.size()==1 and kind!="face": when.ref=rows[0].id
	var route:=Schema.route(when,destination)
	cue.routes.append(route)
	doc.commit(draft)
	if story.visible or graph.visible:
		var focus:="target" if route_words.TARGETS.has(kind) else "next"
		if kind not in route_words.SIMPLE: focus="details"
		route_words.open(self,id,route.id,focus)

func continue_story(id:String,route_id:String,point:=Vector2.INF) -> void:
	var draft:=doc.book.duplicate(true)
	var act:=_act(draft)
	var cue:=Schema.find(act.events,id)
	if cue.is_empty() or cue.has("link"): return
	var route:=Schema.find(cue.routes,route_id)
	if route_id=="" and cue.routes.is_empty():
		route=Schema.route({"kind":"auto"},"")
		cue.routes.append(route)
	if route.is_empty() or (route.to!="" and not point.is_finite()): return
	if not point.is_finite(): point=graph.next_card_position(id)
	var next:=Schema.event(scene_id,"第 %d 段"%(act.events.size()+1),point)
	route.to=next.id
	route.erase("winners")
	act.events.append(next)
	doc.commit(draft)
	if graph.visible:
		key=next.id
		section=""
		panel="event"
		adaptive.inspector_open=true
		graph.reveal_event.call_deferred(key)
	else: edit_cue(next.id,"")

func show_program() -> void:
	_set_view(3)
	close_panel()
	program_desk.display(doc.book,_act(doc.book))

func show_story() -> void:
	_set_view(0)
	close_panel()
	story.reveal.call_deferred(key)

func _toggle_rack() -> void:
	rack_closed=not rack_closed
	tray.visible=not rack_closed and not layout_view.clean
	stage_strip.get_node("Rack").text="道具架" if rack_closed else "收道具"

func _toggle_guides() -> void:
	layout_view.set_clean(not layout_view.clean)
	stage_strip.get_node("Proof").text="退出净景" if layout_view.clean else "净景"
	stage_strip.get_node("Rack").disabled=layout_view.clean
	stage_selector.disabled=layout_view.clean
	tray.visible=not layout_view.clean and not rack_closed

func _wide_stage() -> void:
	adaptive.wide=not adaptive.wide
	if adaptive.wide:
		outline_toggle.hide()
		_was_open=adaptive.inspector_open
		close_panel()
	elif _was_open: _inspect("layout")
	else: adaptive.show_page(1)
	outline_toggle.visible=not adaptive.wide and not adaptive.compact
	stage_strip.get_node("Wide").text="还原" if adaptive.wide else "铺开"

var _was_open:=false
func _fit_view_tabs() -> void:
	var narrow:=_view_tabs[0].get_parent_control().size.x<575
	var style_id:=view_id*2+int(narrow)
	if style_id==_tab_style: return
	_tab_style=style_id
	for i in _view_tabs.size():
		var button:=_view_tabs[i]
		Ticket.tab(button,view_id==i)
		if not narrow: continue
		button.add_theme_font_size_override("font_size",16)
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var style:=button.get_theme_stylebox(state)
			style.content_margin_left=6
			style.content_margin_right=6

func _set_view(index:int) -> void:
	if layout_view.clean: _toggle_guides()
	if adaptive.wide and index!=1: _wide_stage()
	section=""
	var switched:=view_id!=index
	view_id=index
	_fit_view_tabs()
	program_desk.visible=index==3
	story.visible=index==0
	layout_view.visible=index==1
	tray.visible=index==1 and not rack_closed and not layout_view.clean
	stage_strip.get_parent().visible=index==1
	graph.get_parent().visible=index==2
	graph.visible=index==2
	event_tools.visible=graph.visible
	adaptive.buttons[2].text="编辑"
	if switched: preload("res://workshop/ui/stage_print.gd").entrance([story,layout_view,graph,program_desk][index])
	status.hide()

func _switch_view(stage_mode: bool) -> void:
	_set_view(1 if stage_mode else 2)
	if stage_mode:
		_inspect("layout")
		return
	if key=="": close_panel()
	else: _inspect("event")
	if graph.cards.has(key): graph.focus_event.call_deferred(key)
	elif not graph.cards.is_empty(): graph.frame_event.call_deferred(graph.cards.keys()[0])

func _stage_index(book:Dictionary,act:Dictionary) -> void:
	var stage:Dictionary=act.opening
	var list:={"":"舞台清单"}
	var roles:=_names(book.roles)
	for id in roles:
		if not stage.actors.any(func(a):return a.role==id): roles[id]+=" · 未登场"
	list.merge(roles)
	stage_kinds.clear()
	for id in roles: stage_kinds[id]="演员"
	var kinds:={"props":"道具","doors":"入口门","areas":"判定区域","beams":"低梁","gates":"挑战门"}
	for group in kinds:
		var objects:=_names(stage.get(group,[]))
		list.merge(objects)
		for id in objects: stage_kinds[id]=kinds[group]
	if not list.has(layout_key): layout_key=""
	stage_selector.clear()
	stage_ids=list.keys()
	for id in stage_ids: stage_selector.add_item(list[id])
	stage_title.text=act.name+"  /  "+Schema.find(act.scenes,scene_id).get("name","")
	stage_title.tooltip_text=stage_title.text
	_select_stage_index()

func _select_stage_index() -> void:
	stage_selector.select(stage_ids.find(layout_key))
	stage_selector.tooltip_text=stage_selector.text
	stage_edit.text="布置舞台" if layout_key=="" else "编辑所选"
	stage_strip.get_node("Wide").visible=not adaptive.compact
	stage_edit.visible=not adaptive.compact and (not adaptive.inspector_open or panel!="layout")
	if adaptive.buttons.size()==3 and layout_view.visible:
		adaptive.buttons[2].text=("布置舞台" if layout_key=="" else "编辑所选") if panel=="layout" else "编辑"

func _choose_object(id: String,focus:=true) -> void:
	if layout_view.clean: _toggle_guides()
	layout_key = id
	layout_view.selected = id
	if focus: layout_view.center_on(id)
	layout_view.queue_redraw()
	if not focus and not adaptive.inspector_open and (adaptive.wide or id=="" or layout_view._gesture.moved):
		panel="layout"
		_select_stage_index()
		return
	_inspect("layout")
	_select_stage_index()

func _resize_zone(id:String,bounds:Rect2) -> void:
	var draft:=doc.book.duplicate(true)
	var zone:=Schema.find(_act(draft).opening.get("areas",[]),id)
	if zone.is_empty(): return
	zone.x=bounds.get_center().x
	zone.y=bounds.get_center().y
	zone.w=bounds.size.x
	zone.h=bounds.size.y
	doc.commit(draft)

func _move_object(id: String, point: Vector2) -> void:
	var draft := doc.book.duplicate(true)
	var stage: Dictionary = _act(draft).opening
	for actor in stage.actors:
		if actor.role == id:
			actor.x = snappedf(point.x,0.5)
			doc.commit(draft)
			return
	var gate:=Schema.find(stage.get("gates",[]),id)
	if not gate.is_empty():
		gate.x=clampf(snappedf(point.x,0.5),Challenges.MIN_X,Span.width(stage)-Challenges.MIN_X)
		doc.commit(draft)
		return
	var beam:=Schema.find(stage.get("beams",[]),id)
	if not beam.is_empty():
		var half:=Beams.bounds(beam).size.x*0.5
		beam.x=clampf(snappedf(point.x,0.5),half,Span.width(stage)-half)
		beam.bottom=clampf(snappedf(point.y+Beams.Art.HEIGHT*0.5,0.5),Beams.MIN_BOTTOM,Beams.MAX_BOTTOM)
		doc.commit(draft)
		return
	var door:=Schema.find(stage.get("doors",[]),id)
	if not door.is_empty():
		door.x=clampf(snappedf(point.x-24.5,0.5),510,Span.width(stage)-294)
		doc.commit(draft)
		return
	var area:=Schema.find(stage.get("areas",[]),id)
	if not area.is_empty():
		area.x=clampf(snappedf(point.x,0.5),area.w/2.0,Span.width(stage)-area.w/2.0)
		area.y=clampf(snappedf(point.y,0.5),area.h/2.0,688-area.h/2.0)
		doc.commit(draft)
		return
	var item := Schema.find(stage.props,id)
	if item.is_empty(): return
	var group:=Placement.stack(stage,item)
	if group.size()>1: point=Placement.constrain(group,point,Span.width(stage))
	var delta:=point.snapped(Vector2(0.5,0.5))-Vector2(item.x,item.y)
	for row in group:
		row.x+=delta.x
		row.y+=delta.y
	item.erase("bag")
	item.owner = ""
	item.erase("grips")
	doc.commit(draft)

func _add_challenge() -> void:
	var draft:=doc.book.duplicate(true)
	var stage:Dictionary=_act(draft).opening
	if not stage.has("gates"): stage.gates=[]
	if stage.gates.size()>=Challenges.LIMIT: return
	layout_key=Schema.uid("gate")
	var gate:={"id":layout_key,"name":"挑战门 %d"%(stage.gates.size()+1),"ref":"","personal":draft.mode=="race","x":1060}
	for asset in draft.assets:
		if Challenges.asset_issue(asset)=="":
			gate.ref=asset.id
			break
	stage.gates.append(gate)
	# 预留门牌宽度，优先避开演员、灯罩和道具，而不是把门插在桌子中间。
	var fallback:=-1.0
	for x in [1060,1259,420,250,750]:
		gate.x=x+layout_view.offset_x
		if not Beams.conflicts(stage).is_empty(): continue
		if fallback<0: fallback=gate.x
		if stage.actors.any(func(person):return absf(person.x-gate.x)<224): continue
		if stage.props.any(func(prop):return not Opening.Registry.lookup(prop.kind).decorative() and absf(prop.x-gate.x)<Opening.Registry.lookup(prop.kind).size.x/2+100): continue
		fallback=gate.x
		break
	if fallback>=0: gate.x=fallback
	layout_view.reveal(Vector2(gate.x,362))
	doc.commit(draft)

func _add_beam() -> void:
	var draft:=doc.book.duplicate(true)
	var stage:Dictionary=_act(draft).opening
	if not stage.has("beams"): stage.beams=[]
	if stage.beams.size()>=Beams.LIMIT: return
	layout_key=Schema.uid("beam")
	var row:={"id":layout_key,"name":"低梁 %d"%(stage.beams.size()+1),"x":1090,"width":232,"bottom":432}
	stage.beams.append(row)
	for x in [1090,390,1290,215,750]:
		row.x=x+layout_view.offset_x
		if Beams.conflicts(stage).is_empty(): break
	layout_view.reveal(Vector2(row.x,row.bottom))
	doc.commit(draft)

func _add_area() -> void:
	var draft:=doc.book.duplicate(true)
	var stage:Dictionary=_act(draft).opening
	if not stage.has("areas"): stage.areas=[]
	var count:int=stage.areas.size()
	if count>=preload("res://workshop/core/areas.gd").LIMIT:
		_note("每幕最多 64 个区域",true)
		return
	layout_key=Schema.uid("area")
	stage.areas.append({"id":layout_key,"name":"区域 %d"%(count+1),"part":"hips","x":layout_view.offset_x+1080-190*(count%5),"y":444,"w":240,"h":488})
	layout_view.reveal(Vector2(stage.areas.back().x,444))
	doc.commit(draft)

func _add_item(kind: String,where:=Vector2.INF) -> void:
	var draft := doc.book.duplicate(true)
	var stage: Dictionary = _act(draft).opening
	var item := Opening.default_item(kind,Schema.uid("prop"),layout_view.offset_x+Span.PAGE/2)
	if where.is_finite():
		item.x=where.x
		item.y=where.y
	else:
		var dim:Vector2=Opening.Registry.lookup(kind).size
		item.x=Placement.vacant_x(stage,layout_view.offset_x,dim,dim.x/2)
		layout_view.reveal(Vector2(item.x,item.y))
	var same := 0
	for other in stage.props:
		if other.kind == kind: same += 1
	if same: item.name += " %d" % (same+1)
	stage.props.append(item)
	layout_key = item.id
	layout_view.apron.cheer()
	panel="layout"
	doc.commit(draft)

func _box_grips(b:Dictionary,stage:Dictionary,item:Dictionary) -> void:
	var choices:={"":"放在舞台上"}
	var pairs:={}
	var points:=Opening.grips(item)
	for actor in stage.actors:
		var person:=Schema.find(b.roles,actor.role)
		if person.is_empty(): continue
		for hand in 2:
			var token:String=actor.role+":"+str(hand)
			choices[token]=person.name+(" · 右手" if hand==0 else " · 左手")
			pairs[token]={"role":actor.role,"hand":hand}
	var first:String="" if points.is_empty() else str(points[0].role)+":"+str(int(points[0].hand))
	_option(item.name+" · 第一只手",choices,first,func(token):
		if token=="": _assign_hand(item.id,"",0); return
		var point:Dictionary=pairs[token]
		var second:Dictionary={"role":point.role,"hand":1-point.hand}
		if points.size()==2 and points[1]!=point: second=points[1]
		_set_box_grips(item.id,[point,second]))
	if points.size()!=2: return
	var other:=choices.duplicate()
	other.erase("")
	other.erase(first)
	var selected:String=str(points[1].role)+":"+str(int(points[1].hand))
	_option(item.name+" · 第二只手",other,selected,func(token): _set_box_grips(item.id,[points[0],pairs[token]]))
	_label(props,"两人合抬" if points[0].role!=points[1].role else "一人双手搬运",MINT)

func _set_box_grips(id:String,points:Array) -> void:
	var draft:=doc.book.duplicate(true)
	var stage:Dictionary=_act(draft).opening
	var item:=Schema.find(stage.props,id)
	if item.is_empty() or Opening.Registry.lookup(item.kind).required_hands!=2: return
	Opening._set_grips(item,points)
	var problems:=Opening.issues(stage)
	if not problems.is_empty():
		_note(problems[0],true)
		_refresh_later()
		return
	doc.commit(draft)

func _assign_hand(id: String, owner: String, hand: int) -> void:
	var draft := doc.book.duplicate(true)
	var stage: Dictionary = _act(draft).opening
	var item := Schema.find(stage.props,id)
	if item.is_empty(): return
	item.erase("grips")
	item.owner = owner
	item.hand = hand
	var problems := Opening.issues(stage)
	if not problems.is_empty():
		_note(problems[0],true)
		_refresh_later()
		return
	doc.commit(draft)

func _inherit_option(part: Dictionary, field: String, role: String, caption: String) -> void:
	var rules: Array = part.inherit.filter(func(r):return r.field==field and r.get("role","")==role)
	var toggle := CheckBox.new()
	toggle.text = caption
	toggle.clip_text = true
	toggle.custom_minimum_size.y = 34
	toggle.button_pressed = not rules.is_empty()
	toggle.toggled.connect(func(active):
		var draft := doc.book.duplicate(true)
		var current := Schema.find(draft.acts,part.id)
		if current.is_empty(): return
		current.inherit = current.inherit.filter(func(r):return r.field!=field or r.get("role","")!=role)
		if active: current.inherit.append({"field":field,"role":role})
		doc.commit(draft))
	props.add_child(toggle)
	if role=="" or rules.is_empty(): return
	var sources := _names(doc.book.roles)
	sources[role]="本人 · "+sources[role]
	var choices := {"":"全部手持道具"}
	if field=="props":
		for other in doc.book.acts:
			for prop in other.opening.props:
				if Opening.Registry.lookup(prop.kind).portable() and not choices.has(prop.id): choices[prop.id]=prop.get("name",Opening.Registry.lookup(prop.kind).title)+" · "+other.name
	var free:=choices.duplicate()
	free.erase("")
	var all_items:=false
	for rule in rules:
		if rule.get("key","")=="": all_items=true
		free.erase(rule.get("key",""))
	for index in part.inherit.size():
		var rule:Dictionary=part.inherit[index]
		if rule.field!=field or rule.get("role","")!=role: continue
		_option("上幕角色",sources,rule.get("from",role),_inherit_change.bind(part.id,index,"from"))
		if field=="props":
			var key:String=rule.get("key","")
			var available:=choices.duplicate()
			if rules.size()>1:
				available.erase("")
				for other in rules:
					if other.get("key","")!=key: available.erase(other.get("key",""))
			if not available.has(key): available[key]="请重选道具"
			_option("接续范围",available,key,_inherit_change.bind(part.id,index,"key"))
			if rules.size()>1: _button(props,"移除这条接续",_remove_inherited_prop.bind(part.id,index))
	if field!="props" or free.is_empty(): return
	if all_items:
		if free.size()>1: _label(props,"要从不同角色接物，先在接续范围里选一件。",MINT,14)
	else:
		_button(props,"＋ 接续另一件道具",_add_inherited_prop.bind(part.id,role,free.keys()[0]))

func _add_inherited_prop(act_key:String, role_id:String, item_id:String) -> void:
	var draft:=doc.book.duplicate(true)
	var part:=Schema.find(draft.acts,act_key)
	if part.is_empty(): return
	for rule in part.inherit:
		if rule.field=="props" and rule.role==role_id and rule.get("key","") in ["",item_id]: return
	part.inherit.append({"role":role_id,"field":"props","key":item_id})
	doc.commit(draft)

func _remove_inherited_prop(act_key:String, index:int) -> void:
	var draft:=doc.book.duplicate(true)
	var part:=Schema.find(draft.acts,act_key)
	if part.is_empty() or index<0 or index>=part.inherit.size() or part.inherit[index].field!="props": return
	part.inherit.remove_at(index)
	doc.commit(draft)

func _inherit_change(value: String, act_key: String, index: int, field: String) -> void:
	var draft := doc.book.duplicate(true)
	var part := Schema.find(draft.acts,act_key)
	if part.is_empty() or index<0 or index>=part.inherit.size(): return
	var rule: Dictionary=part.inherit[index]
	if value=="" or (field=="from" and value==rule.role): rule.erase(field)
	else: rule[field]=value
	doc.commit(draft)

const Scenery=preload("res://workshop/core/scenery.gd")
var scenery_open:=false

var editing_flats:=false
func _edit_scene_flats() -> void:
	if layout_view.clean: _toggle_guides()
	layout_key=""
	layout_view.selected=""
	layout_view.queue_redraw()
	scenery_open=true
	editing_flats=true
	_switch_view(true)
	if adaptive.compact: adaptive.show_page(2)

func _scenery_options(stage:Dictionary) -> void:
	var toggle:=_button(props,"▾ 分屏布景" if scenery_open else "▸ 分屏布景",func():
		scenery_open=not scenery_open
		_inspect("layout"),scenery_open)
	toggle.tooltip_text="逐屏选择背景，横向走动时自然衔接"
	if not scenery_open: return
	var draft_scene:=Schema.find(_act(doc.book).scenes,scene_id)
	var tabs:=_row(props)
	for mode in [false,true]:
		_button(tabs,"本场换景" if mode else "整幕底景",func():
			editing_flats=mode
			_inspect("layout"),editing_flats==mode)
	var panels:Array=draft_scene.get("flats",[]) if editing_flats else stage.get("scenery",[])
	if editing_flats:
		_label(props,"入场 · "+draft_scene.name,MINT,15).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		var settings:=doc.book.duplicate(true)
		var scene:=Schema.find(_act(settings).scenes,scene_id)
		_option("本场所在楼层",Scenery.LEVELS,str(int(scene.get("level",0))),func(v):
			if int(v)==0: scene.erase("level")
			else: scene.level=int(v)
			doc.commit(settings))
		props.get_child(-1).name="SceneLevel"
		_number("升降秒数",settings,scene,"fly_seconds",0,10,0.1)
		if not scene.has("fly_seconds"): props.get_child(-1).get_child(-1).set_value_no_signal(1.2)
	elif draft_scene.has("flats"):
		_label(props,"本场另有换景，画布显示本场效果。",MINT,14).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for i in int(stage.get("pages",1)):
		var row:=_row(props)
		_button(row,"第 %d 屏"%(i+1),func(): layout_view.pan_to(i*Span.PAGE))
		var options:=OptionButton.new()
		options.name="Flat%d"%i
		options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		options.custom_minimum_size.y=36
		options.fit_to_longest_item=false
		var keys:=Scenery.CHOICES.keys()
		if editing_flats: keys.push_front("")
		for id in keys: options.add_item("沿用底景" if id=="" else Scenery.CHOICES[id])
		options.select(keys.find(panels[i]) if i<panels.size() else 0)
		options.item_selected.connect(func(idx):
			var draft:=doc.book.duplicate(true)
			if editing_flats:
				var scene:=Schema.find(_act(draft).scenes,scene_id)
				var values:Array=scene.get("flats",[])
				while values.size()<int(stage.get("pages",1)): values.append("")
				values[i]=keys[idx]
				scene.flats=values
				Scenery.resize_scene(scene,values.size())
			else: Scenery.set_flat(_act(draft).opening,i,keys[idx])
			layout_view.pan_to(i*Span.PAGE)
			doc.commit(draft))
		row.add_child(options)

func _resize_stage(value:String) -> void:
	var draft:=doc.book.duplicate(true)
	var stage:Dictionary=_act(draft).opening
	var pages:=int(value)
	if pages<int(stage.get("pages",1)):
		var problem:=Span.overflow(stage,pages)
		if problem!="":
			_refresh_later()
			_note(problem,true)
			return
	if stage.has("scenery"): Scenery.resize_plan(stage,pages)
	for scene in _act(draft).scenes:
		if scene.has("flats"): Scenery.resize_scene(scene,pages)
	stage.pages=pages
	doc.commit(draft)

func _duplicate_opening(source:String,destination:String) -> void:
	var draft:=doc.book.duplicate(true)
	var origin:=Schema.find(draft.acts,source)
	var target:=Schema.find(draft.acts,destination)
	if origin.is_empty() or target.is_empty() or source==destination: return
	target.opening=origin.opening.duplicate(true)
	for scene in target.scenes:
		if scene.has("flats"): Scenery.resize_scene(scene,int(target.opening.get("pages",1)))
	var problem:=Schema.structure(draft)
	if problem!="":
		_note(problem,true)
		return
	layout_key=""
	doc.commit(draft)
	_note("已复制开场。可撤销，或点击检查剧本核对原有分支。")

func _stage_tool(parent:Control,caption:String,cb:Callable,active:=false) -> Button:
	var btn:=_button(parent,caption,cb,active)
	btn.size_flags_horizontal=SIZE_EXPAND_FILL
	btn.clip_text=true
	btn.custom_minimum_size.y=43
	WorkshopSkin.button(btn,active,5)
	return btn

func _stage_settings(b:Dictionary,act:Dictionary,stage:Dictionary) -> void:
	var cast_title:=_row(props)
	_label(cast_title,"出场演员")
	var add:=_button(cast_title,"＋ 新角色",func():
		_add_role()
		open_panel("role:"+doc.book.roles.back().id))
	Ticket.tool(add)
	add.custom_minimum_size.y=31
	add.add_theme_font_size_override("font_size",15)
	var cast:=GridContainer.new()
	cast.columns=2 if b.roles.size()>1 else 1
	props.add_child(cast)
	for role in b.roles:
		var on_stage:bool=stage.actors.any(func(a):return a.role==role.id)
		var btn:=_stage_tool(cast,("" if on_stage else "＋ ")+role.name,_choose_object.bind(role.id))
		btn.tooltip_text=role.name+(" · 站位、戏服、姿势与表情" if on_stage else " · 本幕未出场")
	_label(props,"灯光")
	var lights:=_row(props)
	var colors:={"warm":"暖光","blue":"月光","dark":"暗场"}
	for light in colors:
		_stage_tool(lights,colors[light],func(): stage.light=light;doc.commit(b),stage.light==light)
	if not scenery_open and int(stage.get("pages",1))==1:
		var sc:=Schema.find(act.scenes,scene_id)
		var local:bool=sc.has("flats") and sc.flats[0]!=""
		var backdrop:Array=Scenery.resolve(stage,sc)
		var flat:String=backdrop[0] if backdrop else "stage"
		_label(props,"本场布景" if local else "整幕布景")
		var swatches:=_row(props)
		for id in Scenery.CHOICES:
			var pick:=_stage_tool(swatches,Scenery.CHOICES[id],func():
				if local: sc.flats[0]=id
				else: Scenery.set_flat(stage,0,id)
				doc.commit(b),id==flat)
			preload("res://workshop/ui/flat_sample.gd").decorate(pick,id)
	var lengths:={}
	for n in range(1,Span.MAX_PAGES+1): lengths[str(n)]="%d 屏"%n
	_option("舞台长度",lengths,str(int(stage.get("pages",1))),_resize_stage)
	_scenery_options(stage)
	var help:=_label(props,"长按重叠物件选层。拖空白平移，放大后可上下看。"+("点全览切换屏幕。" if stage.get("pages",1)>1 else ""),MINT,16)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	help.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	_label(props,"添加机关")
	var grid:=GridContainer.new()
	grid.columns=2
	props.add_child(grid)
	_stage_tool(grid,"＋ 判定区域",_add_area)
	if stage.get("beams",[]).size()<Beams.LIMIT: _stage_tool(grid,"＋ 低梁",_add_beam)
	if stage.get("gates",[]).size()<Challenges.LIMIT: _stage_tool(grid,"＋ 挑战门",_add_challenge)
	if stage.get("doors",[]).is_empty():
		_stage_tool(grid,"＋ 入口门",func():
			layout_key=Schema.uid("door")
			stage.doors=[{"id":layout_key,"name":"入口门","x":layout_view.offset_x+949,"open":false,"personal":b.mode=="race"}]
			layout_view.reveal(Vector2(stage.doors[0].x,420))
			doc.commit(b))
	_button(props,("▾ " if more_stage else "▸ ")+"导演耐心与开场复制",func():
		more_stage=not more_stage
		_inspect("layout"))
	if not more_stage: return
	_number("导演耐心（0 关闭）",b,stage,"patience",0,100)
	_inherit_option(act,"patience","","保留导演耐心")
	_label(props,"主线超时扣 12 点，之后每秒扣 4 点。耗尽时导演喊停。",MINT,14).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if b.acts.size()>1:
		var origins:={"":"从其他幕复制开场…"}
		for source in b.acts:
			if source.id!=act.id: origins[source.id]=source.name
		_option("",origins,"",func(id):
			if id=="": return
			_ask("用「"+origins[id]+"」替换本幕开场？剧情和继承设置保留，旧道具引用请用剧本检查核对。",_duplicate_opening.bind(id,act.id)))

func _place_tools(stage:Dictionary,item:Dictionary) -> void:
	var row:=_row(props)
	var half:Vector2=Opening.Registry.lookup(item.kind).size*0.5
	var at:=layout_view.item_at(item)
	var floor_at:=Vector2(clampf(at.x,half.x,Span.width(stage)-half.x),688-half.y)
	_stage_tool(row,"放到地上",_move_object.bind(item.id,floor_at))
	if not Opening.Registry.lookup(item.kind).one_hand() or Opening.Registry.lookup(item.kind).platform>0: return
	var pos:=Placement.table_slot(stage,item,at)
	if pos.is_finite(): _stage_tool(row,"放上书桌",_move_object.bind(item.id,pos))

func _layout_panel(b: Dictionary, act: Dictionary) -> void:
	var stage: Dictionary = act.opening
	drawer_context.text="开场布置   /   "+str(stage_kinds.get(layout_key,"全场"))
	drawer_context.show()
	if layout_key=="":
		_stage_settings(b,act,stage)
		return
	var idx:=stage_ids.find(layout_key)
	if idx>=0:
		drawer_label.text=stage_selector.get_item_text(idx)
		drawer_label.tooltip_text=drawer_label.text
	var back:=_button(props,"‹ 返回全场布置",_choose_object.bind(""))
	Ticket.tool(back)
	back.alignment=HORIZONTAL_ALIGNMENT_LEFT
	var gate:=Schema.find(stage.get("gates",[]),layout_key)
	if not gate.is_empty():
		_field("门名",b,gate,"name")
		GateEditor.show_steps(self,b,gate)
		_option("通行",{"each":"各自过关","all":"一人开门，全员通过"},"each" if gate.personal else "all",func(v): gate.personal=v=="each";doc.commit(b))
		_number("横坐标",b,gate,"x",Challenges.MIN_X,Span.width(stage)-Challenges.MIN_X)
		for problem in Beams.conflicts(stage): _label(props,problem,Color("ffb48e"),14)
		_button(props,"移除挑战门",func(): stage.gates.erase(gate);layout_key="";doc.commit(b))
		return
	var beam:=Schema.find(stage.get("beams",[]),layout_key)
	if not beam.is_empty():
		_field("名称",b,beam,"name")
		_number("梁宽",b,beam,"width",Beams.MIN_WIDTH,minf(Beams.MAX_WIDTH,2*minf(beam.x,Span.width(stage)-beam.x)-12))
		_number("梁底位置",b,beam,"bottom",Beams.MIN_BOTTOM,Beams.MAX_BOTTOM)
		_label(props,"上下拖动调净高，左右拖动改位置。",MINT,14)
		for warning in Beams.conflicts(stage): _label(props,warning,Color("ffb48e"),14)
		_button(props,"移除低梁",func(): stage.beams.erase(beam);layout_key="";doc.commit(b))
		return
	var door:=Schema.find(stage.get("doors",[]),layout_key)
	if not door.is_empty():
		_field("门名",b,door,"name")
		_number("门环横坐标",b,door,"x",510,Span.width(stage)-294)
		_option("开场状态",{"closed":"关门，手动推开","open":"已打开"},"open" if door.get("open",false) else "closed",func(v): door.open=v=="open";doc.commit(b))
		_option("通行规则",{"shared":"一人开门，全员通行","personal":"每人分别开门"},"personal" if door.get("personal",false) else "shared",func(v): door.personal=v=="personal";doc.commit(b))
		_button(props,"移除入口门",func(): stage.erase("doors");layout_key="";doc.commit(b))
		return
	var zone:=Schema.find(stage.get("areas",[]),layout_key)
	if not zone.is_empty():
		_field("区域名称",b,zone,"name")
		if b.mode=="race":
			_option("区域用途",{"area":"剧情判定","finish":"竞速终点"},"finish" if zone.get("finish",false) else "area",func(v):
				if v=="finish":
					for other in stage.areas:
						other.erase("finish")
						other.erase("count_in")
					zone.finish=true
					zone.count_in=3
					zone.part="hips"
					if b.get("show_seconds",0)==0: b.show_seconds=180
				else:
					zone.erase("finish")
					zone.erase("count_in")
				doc.commit(b))
		if zone.get("finish",false):
			_label(props,"胯部过左沿冲线，超时排名。",MINT,14)
			_number("起跑倒数（秒）",b,zone,"count_in",0,10)
		else: _option("进入判定",preload("res://workshop/core/areas.gd").PARTS,zone.part,func(v): zone.part=v;doc.commit(b))
		_number("宽度",b,zone,"w",40,2*minf(zone.x,Span.width(stage)-zone.x))
		_number("高度",b,zone,"h",40,2*minf(zone.y,688-zone.y))
		_label(props,"拖动框内移动，拉金色方块调整范围。",MINT,14)
		preload("res://workshop/ui/scene_exit.gd").show_options(self,act,zone)
		_button(props,"删除区域",func():
			stage.areas.erase(zone)
			layout_key=""
			doc.commit(b))
		return
	var role := Schema.find(b.roles,layout_key)
	var item := Schema.find(stage.props,layout_key)
	if not role.is_empty():
		if not stage.actors.any(func(a):return a.role==role.id):
			_button(props,"安排本幕登场",StructurePanel.attendance.bind(self,role.id,true),true)
			return
		for actor in stage.actors:
			if actor.role != role.id: continue
			_number("站位",b,actor,"x",190,Span.width(stage)-190)
			_option("本幕戏服",preload("res://workshop/core/wardrobe.gd").LABELS,actor.get("skin",""),func(v):actor.skin=v;doc.commit(b))
			for kind in ["action","face"]:
				var options := {"":"默认"}
				options.merge(_names(b.assets.filter(func(a): return a.kind==kind)))
				var title:=_row(props)
				_label(title,"开场姿势" if kind=="action" else "开场表情")
				var ticket:="@opening:"+JSON.stringify([act.id,role.id,kind,actor.get(kind,"")])
				var make:=_button(title,"＋ 摆动作" if kind=="action" else "＋ 做表情",_make_asset.bind(kind,ticket))
				Ticket.tool(make)
				make.custom_minimum_size.y=32
				make.add_theme_font_size_override("font_size",15)
				_option("",options,actor.get(kind,""),func(v):actor[kind]=v;doc.commit(b))
		_button(props,"本幕不出场…",StructurePanel.attendance.bind(self,role.id,false))
		_label(props,"接续上一幕")
		for pair in [["props","保留手持道具"],["face","保留表情"],["action","保留姿势"],["words","保留已读词语"]]:
			_inherit_option(act,pair[0],role.id,pair[1])
	elif not item.is_empty():
		_place_tools(stage,item)
		_field("道具名",b,item,"name")
		var data := Opening.Registry.lookup(item.kind)
		if data.fits_bag:
			var bags:={"":"放在舞台或手中"}
			for actor in stage.actors:
				var wearer:=Schema.find(b.roles,actor.role)
				if wearer.get("control")=="player": bags[actor.role]="装进「"+wearer.name+"」的挎包"
			_option("开场位置",bags,item.get("bag",""),func(v):
				if v=="": item.erase("bag")
				else:
					item.bag=v
					item.owner=""
					item.erase("grips")
					item.erase("personal")
				var issues:=Opening.issues(stage)
				if not issues.is_empty():
					_note(issues[0],true)
					_refresh_later()
					return
				doc.commit(b))
			if item.get("bag","")!="":
				_label(props,"手搭上包扣后点击，取出才算拿到。",MINT,14)
				_button(props,"移除道具",func(): stage.props.erase(item);layout_key="";doc.commit(b))
				return
		if data.portable():
			_option("道具归属",{"shared":"全场共用","personal":"每人一份"},"personal" if item.get("personal",false) else "shared",func(v):
				if v=="personal": item.personal=true
				else: item.erase("personal")
				var problems:=Opening.issues(stage)
				if not problems.is_empty():
					_note(problems[0],true)
					_refresh_later()
					return
				doc.commit(b))
			if item.get("personal",false): _label(props,"各自拿放，淡色虚影仅供观看",MINT,14)
		if data.required_hands==2 and not item.get("personal",false): _box_grips(b,stage,item)
		elif data.portable():
			var holders := {"":"放在舞台上"}
			holders.merge(_names(b.roles.filter(func(r):return r.control=="player") if item.get("personal",false) else b.roles))
			_option("开场持有者",holders,item.get("owner",""),func(v):_assign_hand(item.id,v,int(item.get("hand",0))))
			if item.get("owner","") != "" and data.required_hands==1:
				_option("用手",{"0":"右手","1":"左手"},str(int(item.get("hand",0))),func(v): _assign_hand(item.id,item.owner,int(v)))
		_button(props,"移出本幕",func(): stage.props.erase(item); layout_key=""; doc.commit(b))

# The studio may run in a separate process. Keep the target in its return
# ticket only; never put editing metadata in the playable condition tree.
func _make_condition_asset(kind:String, branch:Dictionary, path:Array) -> void:
	var target:={"route":branch.id,"path":path,"guard":JSON.stringify(branch.when,"",true).sha256_text()}
	_make_asset(kind,"@condition:"+JSON.stringify(target))

func _bind_condition_asset(book:Dictionary, ticket:String, asset:Dictionary) -> bool:
	var route:=ticket
	var path:Array=[]
	var guard:=""
	if ticket.begins_with("@condition:"):
		var target=JSON.parse_string(ticket.trim_prefix("@condition:"))
		if not target is Dictionary or not target.get("path") is Array or not target.get("route") is String or not target.get("guard") is String: return false
		route=target.route
		path=target.path
		guard=target.guard
	var branch:=Schema.find(book.rules,route)
	for part in book.acts:
		if not branch.is_empty(): break
		branch=Schema.find(part.rules,route)
		if not branch.is_empty(): break
		for event in part.events:
			branch=Schema.find(event.routes,route)
			if not branch.is_empty(): break
	if branch.is_empty(): return false
	var node:Dictionary=branch.when
	if guard!="" and guard!=JSON.stringify(node,"",true).sha256_text(): return false
	for index in path:
		if not Schema.numeric(index) or index!=int(index) or index<0 or index>=node.get("children",[]).size(): return false
		node=node.children[int(index)]
	if node.kind!=asset.kind: return false
	node.ref=asset.id
	return true

func _record_here(part_id:String, event_id:String, list:String, index:int, guard:String) -> void:
	var target:={"act":part_id,"event":event_id,"list":list,"index":index,"guard":guard}
	_make_asset("recording","@effect:"+JSON.stringify(target))

func _bind_recording(book:Dictionary, ticket:String, asset:Dictionary) -> bool:
	var target=JSON.parse_string(ticket.trim_prefix("@effect:"))
	if asset.kind!="recording" or not target is Dictionary or target.get("list") not in ["effects","timeline"]: return false
	if not target.get("act") is String or not target.get("event") is String or not Schema.numeric(target.get("index")): return false
	var part:=Schema.find(book.acts,target.act)
	var cue:=Schema.find(part.get("events",[]),target.event)
	var rows:Array=cue.get(target.list,[])
	var index:=int(target.index)
	if index!=target.index or index<0 or index>=rows.size() or target.get("guard")!=Cues.recording_guard(rows): return false
	var row:Dictionary=rows[index]
	var fx:Dictionary=row.get("effect",row) if target.list=="timeline" else row
	if fx.get("kind")!="recording": return false
	fx.ref=asset.id
	return true

func _make_asset(kind: String, route := "") -> void:
	var label: String={"action":"新动作","face":"新表情","recording":"新表演"}[kind]
	studio.request({"id":Schema.uid(kind),"name":label,"kind":kind,"data":{}},doc.book.id,route)

func _receive_asset(asset: Dictionary, source: String, route: String) -> void:
	if not asset.get("id") is String or asset.id.is_empty() or not asset.get("name") is String or asset.get("kind") not in ["action","face","recording"] or not asset.get("data") is Dictionary:
		_note("素材内容不完整，未写入作品",true)
		return
	if doc.book.id != source:
		if not pending_assets.has(source): pending_assets[source] = []
		pending_assets[source].append([asset.duplicate(true),route])
		_note("已暂存素材。重新打开原剧本后点击「取回待收素材」。",true)
		return
	var draft := doc.book.duplicate(true)
	var old := Schema.find(draft.assets,asset.id)
	if old.is_empty(): draft.assets.append(asset.duplicate(true))
	elif old.kind == asset.kind: draft.assets[draft.assets.find(old)] = asset.duplicate(true)
	else:
		_note("素材编号冲突，请另存为新素材",true)
		return
	var attached:=route.is_empty()
	if route.begins_with("@opening:"):
		var address=JSON.parse_string(route.trim_prefix("@opening:"))
		if address is Array and address.size()==4 and address[2]==asset.kind and asset.kind in ["action","face"]:
			var act:=Schema.find(draft.acts,address[0])
			for actor in act.get("opening",{}).get("actors",[]):
				if actor.role==address[1] and actor.get(asset.kind,"")==address[3]:
					actor[asset.kind]=asset.id
					attached=true
					break
	elif route.begins_with("@gate:"):
		attached=GateEditor.bind_created(draft,route,asset)
	elif route.begins_with("@effect:"):
		attached=_bind_recording(draft,route,asset)
	elif not attached:
		attached=_bind_condition_asset(draft,route,asset)
	doc.commit(draft)
	if not attached:
		_note("原位置已变动，已保留「"+asset.name+"」。请在新位置手动选择。",true)
	else:
		_note(("已加入剧本 · " if route.is_empty() else "已选用 · ")+asset.name)


func _recover_asset() -> void:
	var id: String = doc.book.id
	if not pending_assets.has(id): return
	var row: Array = pending_assets[id].pop_front()
	if pending_assets[id].is_empty(): pending_assets.erase(id)
	_receive_asset(row[0],id,row[1])
	_refresh_later()

func _receive_rehearsal(data: Dictionary) -> void:
	if data.has("report") and doc._digest(doc.book)==preview_origin:
		var report:Dictionary=data.report
		var fingerprint:=Practice.fingerprint(doc.book)
		if report.get("id")==doc.book.id and report.get("natural") is Dictionary and report.get("assisted") is Dictionary:
			if reports.size()>=16 and not reports.has(fingerprint): reports.erase(reports.keys()[0])
			# Another workbench may have finished a run since this window opened.
			var previous:={}
			var delta:Dictionary=unsaved_reports.get(fingerprint,{"natural":{},"assisted":{}})
			for mode in ["natural","assisted"]:
				for branch in report[mode]:
					if Schema.numeric(report[mode][branch]): delta[mode][branch]=delta[mode].get(branch,0)+int(report[mode][branch])
			var err:=TrialHistory.accumulate(doc.book,delta,previous)
			reports[fingerprint]=previous
			if err==OK: unsaved_reports.erase(fingerprint)
			else: unsaved_reports[fingerprint]=delta
			_refresh_later()
			if err!=OK: _note.call_deferred("试演记录只保留在当前窗口："+error_string(err),true)
		data.erase("report")
	if data.is_empty():
		_note("已返回，试演未修改原稿")
		return
	if doc._digest(doc.book)!=preview_origin:
		_note("试演期间原稿有变更，未覆盖原稿。请从最新版本试演。",true)
		return
	var changed:=Practice.merge_into(doc.book,data)
	if changed.error!="":
		_note(changed.error,true)
		return
	if doc.commit(changed.book): _note("已写回选中项目，可撤销")
	else: _note("所选项目没有变化")

# Compare layout coordinates, not Android pixels. Some input methods never
# report a height, so leave room below an active field until it loses focus.
var _typing_box:VBoxContainer
var _typing_field:=0
var _extra_height:=0
var _typing_top:=0.0

func _keyboard_edge(height:int,window_height:int) -> float:
	var visible:=get_viewport().get_visible_rect()
	if height<=0 or window_height<=0:
		var focused:=get_viewport().gui_get_focus_owner()
		if not (focused is TextEdit or (focused is LineEdit and focused.is_editing())) or not (props.is_ancestor_of(focused) or program_desk.form.is_ancestor_of(focused)): return 0.0
		return visible.position.y+visible.size.y*0.5
	return visible.position.y+visible.size.y*clampf(1.0-float(height)/window_height,0.01,1.0)

func _keep_input_visible(keyboard_top:float) -> void:
	var focused:=get_viewport().gui_get_focus_owner()
	var box:=program_desk.form if focused and program_desk.form.is_ancestor_of(focused) else props
	if _typing_box!=box and _typing_box: _typing_box.custom_minimum_size.y=0
	_typing_box=box
	if keyboard_top<=0.0 or not (focused is LineEdit or focused is TextEdit) or not box.is_ancestor_of(focused) or not focused.is_visible_in_tree():
		if _extra_height!=0: box.custom_minimum_size.y=0
		_extra_height=0
		_typing_field=0
		return
	var scroll:=_typing_box.get_parent() as ScrollContainer
	var xf:=scroll.get_global_transform_with_canvas()
	var edge:=clampf((keyboard_top-xf.origin.y)/maxf(xf.y.length(),0.001)-10,0,scroll.size.y)
	var inset:=ceili(scroll.size.y-edge)
	var height:=ceilf(box.get_minimum_size().y)+inset if inset>0 else 0.0
	if _typing_field==focused.get_instance_id() and _extra_height==inset and _typing_top==keyboard_top and box.custom_minimum_size.y==height: return
	_typing_field=focused.get_instance_id()
	_typing_top=keyboard_top
	_extra_height=inset
	box.custom_minimum_size.y=height
	# Wait for the new scroll range; the old range stops at the last row.
	var requested:=_typing_field
	await get_tree().process_frame
	if is_inside_tree() and requested==_typing_field and _typing_top==keyboard_top:
		_reveal_input.call_deferred(requested,edge)

func _reveal_input(field_id:int,edge:float) -> void:
	if not is_inside_tree() or field_id!=_typing_field: return
	var focused:=get_viewport().gui_get_focus_owner()
	if not focused or focused.get_instance_id()!=field_id: return
	var scroll:=_typing_box.get_parent() as ScrollContainer
	var top:float=(scroll.get_global_transform().affine_inverse()*focused.get_global_transform()).origin.y
	var delta:=maxf(top+focused.size.y-edge,0.0) if top>=0 else top
	scroll.scroll_vertical+=ceili(minf(delta,top))

func _process(_dt: float) -> void:
	if local_library and (OS.has_feature("android") or OS.has_feature("ios")):
		var height:=DisplayServer.virtual_keyboard_get_height()
		if height>0 or _typing_field!=0 or get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:
			_keep_input_visible(_keyboard_edge(height,DisplayServer.window_get_size().y))
	if preview_pid<0 or OS.is_process_running(preview_pid): return
	var out:=preview_file+".return"
	var data:=Storage.read_file(out) if FileAccess.file_exists(out) else {}
	for file in [preview_file,out]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	preview_pid=-1
	preview_file=""
	_receive_rehearsal(data)
