extends CanvasLayer
const WorkshopSkin=preload("res://workshop/ui/workshop_skin.gd")
## In-game library, workbench and performance share one owner. The main theatre
## remains intact behind it so the current costume and menu selection survive.
const Library = preload("res://workshop/core/library.gd")
const Doc = preload("res://workshop/core/document.gd")
const WORKBENCH_PATH:="res://workshop/ui/workbench.gd"
const Bill=preload("res://plays/workshop_bill.gd")
const Ticket=preload("res://workshop/ui/ticket_print.gd")
const Art = preload("res://workshop/ui/playbill_art.gd")
var backdrop
var music
var curtain:=preload("res://workshop/ui/foyer_curtain.gd").new()
var murmur:=Label.new()
var idle_time:=7.0
var reaction:=0
var shelf_trim: StyleBoxFlat
var sharing := preload("res://workshop/ui/sharing.gd").new()
var library: Library
var theatre
var shell := PanelContainer.new()
var content := VBoxContainer.new()
const Volume=preload("res://workshop/ui/library_volume.gd")
const Marquee=preload("res://workshop/ui/library_marquee.gd")
const Apron=preload("res://workshop/ui/stage_apron.gd")
const GAP:=26
const STRIDE:=Volume.WIDTH+GAP
const GUTTER:=68
var page_note:=Label.new()
var dim:=ColorRect.new()
var cards := HBoxContainer.new()
var house:=Apron.new()
var stage_area:=Control.new()
var leaves:=Control.new()
var scroll:=ScrollContainer.new()
var prev_btn:Button
var next_btn:Button
var turning:Tween
var _press:=Vector2.INF
var _from_x:=0
var _dragging:=false
var notice := Label.new()
var editor
var opening:=true
var _opening_time:=0.0
var program:=Bill.new()
var old_bill
var old_state:String
var old_title:bool
var old_caption:String
var old_duration:float
var _book:Volume
var filter: LineEdit
var heading:Label
var previous_mode: int
var previous_audio: bool
var leaving := false
var delete_dialog := ConfirmationDialog.new()
var pending_delete := {}

func _label(box: Control, text: String, px: int, tint := "f5dfba") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",Color(tint))
	box.add_child(label)
	return label

func _button(box: Control, text: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(100,48)
	button.add_theme_font_size_override("font_size",21)
	WorkshopSkin.button(button,primary,11)
	button.set_meta(&"cue","paper" if primary else "tick")
	button.pressed.connect(action)
	box.add_child(button)
	return button

func _row(box: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	box.add_child(row)
	return row

func _inset_row(box:Control, inset:=48) -> HBoxContainer:
	# 外幕在顶部向内收，两侧留出空位，不让边角盖住返回和声音按钮。
	var margin:=MarginContainer.new()
	for side in ["left","right"]: margin.add_theme_constant_override("margin_"+side,inset)
	box.add_child(margin)
	return _row(margin)

func _control_host() -> Control:
	var host:=Control.new()
	host.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return host

func _mode(desk:bool) -> void:
	backdrop.visible=desk and shell.visible
	stage_area.visible=not desk
	shelf_trim.set_content_margin_all(16 if desk else 0)
	music.section("practice" if desk else "overture")

func _fit_library() -> void:
	house.fit_stage(stage_area.size,false)
	leaves.position=house.transform*Vector2(308,170)
	leaves.scale=house.scale
	leaves.size=Vector2(984,498)

func _page(dir:int) -> void:
	if turning: turning.kill()
	var target:=clampi(roundi(float(scroll.scroll_horizontal)/STRIDE)+dir,0,maxi(0,cards.get_child_count()-3))
	turning=create_tween()
	turning.tween_property(scroll,"scroll_horizontal",target*STRIDE,0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _pages(_value:=0.0) -> void:
	var bar:=scroll.get_h_scroll_bar()
	prev_btn.disabled=bar.value<1
	next_btn.disabled=bar.value+bar.page>=bar.max_value-1
	for button in [prev_btn,next_btn]:
		button.modulate.a=0.0 if prev_btn.disabled and next_btn.disabled else (0.32 if button.disabled else 1.0)
	var count:=cards.get_child_count()
	var first:=roundi(bar.value/STRIDE)+1
	page_note.text="%02d – %02d   /   %02d" % [first,mini(first+2,count),count] if count>3 else ""

func _input(ev:InputEvent) -> void:
	if opening or not content.is_visible_in_tree() or delete_dialog.visible or sharing.busy():
		_press=Vector2.INF
		_dragging=false
		return
	if ev.device==InputEvent.DEVICE_ID_EMULATION: return
	if ev is InputEventMouseButton and not ev.pressed and ev.button_index!=MOUSE_BUTTON_LEFT: return
	if not ev is InputEventMouse and not ev is InputEventScreenTouch and not ev is InputEventScreenDrag: return
	var at:Vector2=house.transform.affine_inverse()*(ev.position-stage_area.global_position)
	var press:bool=ev is InputEventMouseButton or ev is InputEventScreenTouch
	if press and ev.pressed:
		if ev is InputEventMouseButton and ev.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if scroll.get_global_rect().has_point(ev.position):
				_page(1 if ev.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
				get_viewport().set_input_as_handled()
			return
		if ev is InputEventMouseButton and ev.button_index!=MOUSE_BUTTON_LEFT: return
		if not content.get_global_rect().has_point(ev.position):
			var m:=house.house.motion
			var hit:=m.hit(at)
			if hit.begins_with("house:piece:"):
				var i:=hit.get_slice(":",2).to_int()
				m.swings[i]=house.clock
				music.cue("chime",pow(2.0,m.NOTES_BY_PIECE[i]/12.0))
			elif hit=="house:director":
				m.nod_at=house.clock
				music.cue("director")
			elif hit.begins_with("house:fan:"):
				m.fan=hit.get_slice(":",2).to_int()
				m.cheer_at=house.clock
				music.cue("clap",1.0,-6.0)
		if scroll.get_global_rect().has_point(ev.position) and cards.get_child_count()>0 and cards.get_child(0) is Volume:
			if turning: turning.kill()
			_press=at
			_from_x=scroll.scroll_horizontal
			_dragging=false
			_book=_book_at(ev.position)
			if _book: _book.hold(true)
			get_viewport().set_input_as_handled()
	elif _press.is_finite():
		get_viewport().set_input_as_handled()
		if at.distance_to(_press)>10: _dragging=true
		if _dragging and _book:
			_book.hold(false)
			_book=null
		if press:
			_press=Vector2.INF
			if _dragging: _page(0)
			elif _book:
				_book.hold(false)
				if not ev.canceled and _book==_book_at(ev.position): read_program(_book.book_id)
			_book=null
			_dragging=false
		elif _dragging: scroll.scroll_horizontal=roundi(_from_x+_press.x-at.x)

func _book_at(point:Vector2) -> Volume:
	if scroll.get_global_rect().has_point(point):
		for book in cards.get_children():
			if book is Volume and book.get_global_rect().has_point(point): return book
	return null

# The theatre forwards Android Back to this layer while it owns the screen.
var _previous_back_quit:bool

func _enter_tree() -> void:
	_previous_back_quit=get_tree().quit_on_go_back
	get_tree().quit_on_go_back=false

func _exit_tree() -> void:
	get_tree().quit_on_go_back=_previous_back_quit

func open(stage, shelf: Library) -> void:
	set_process(false)
	theatre = stage
	library = shelf
	previous_mode = theatre.process_mode
	previous_audio = theatre.sound.stream_paused
	theatre.pointer.cancel()
	theatre.sound.stream_paused = true
	theatre.process_mode = Node.PROCESS_MODE_DISABLED
	theatre.hide()
	layer = 40
	backdrop=Art.install(_control_host())
	backdrop.desk=true
	add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shelf_trim=WorkshopSkin.plate(Color.TRANSPARENT,Color.TRANSPARENT,20,0)
	shell.add_theme_stylebox_override("panel",shelf_trim)
	shell.theme=WorkshopSkin.theme_for(true)
	music=preload("res://workshop/ui/workshop_audio.gd").mount(shell,theatre.sound.enabled)
	shell.add_child(stage_area)
	stage_area.clip_contents=true
	house.install(stage_area)
	add_child(curtain)
	dim.color=Color("07151c76")
	dim.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage_area.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage_area.add_child(leaves)
	stage_area.move_child(house.house,-1)
	stage_area.resized.connect(_fit_library)
	shell.visibility_changed.connect(func(): backdrop.visible=shell.visible and is_instance_valid(editor))
	_fit_library()
	_mode(false)
	house.house.pull(1.0,false)
	content.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_DISABLED
	leaves.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left=-76
	content.offset_right=76
	content.offset_top=-52
	content.offset_bottom=28
	content.add_theme_constant_override("separation",14)
	content.visibility_changed.connect(func(): dim.visible=content.visible)
	var top := _inset_row(content,138)
	top.add_theme_constant_override("separation",10)
	top.custom_minimum_size.y=72
	Marquee.style(_button(top,"‹ 主菜单",close),"plain",160)
	var banner:=Art.ribbon(top,"剧 本 工 坊",32)
	Ticket.masthead(banner)
	banner.add_theme_font_size_override("font_size",34)
	top.add_spacer(false)
	top.move_child(top.get_child(-1),1)
	banner.custom_minimum_size.x=358
	top.add_spacer(false)
	Marquee.style(_button(top,"＋ 新建剧本",edit.bind(""),true),"new",160)
	banner.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	sharing.shelf = library
	sharing.proof.theme=shell.theme
	await get_tree().process_frame
	add_child(sharing)
	add_child(delete_dialog)
	delete_dialog.theme = shell.theme
	delete_dialog.title = "删除本地剧本"
	delete_dialog.ok_button_text = "确认删除"
	delete_dialog.cancel_button_text = "取消"
	delete_dialog.dialog_autowrap = true
	WorkshopSkin.button(delete_dialog.get_ok_button(),true,11)
	WorkshopSkin.button(delete_dialog.get_cancel_button(),false,11)
	sharing.slips(delete_dialog)
	delete_dialog.confirmed.connect(_delete_confirmed)
	delete_dialog.canceled.connect(func(): pending_delete = {})
	sharing.message.connect(func(text,error):
		if program.active(): theatre.say(text.left(26),4)
		notice.text=text
		notice.add_theme_color_override("font_color",WorkshopSkin.ROSE if error else WorkshopSkin.MINT)
		music.cue("hush" if error else "chime",1.0,-5.0))
	sharing.imported.connect(func(_id):
		filter.clear()
		refresh())
	var options := _inset_row(content,GUTTER+28)
	options.add_theme_constant_override("separation",8)
	heading=_label(options,"我的作品",25,"ffe3a4")
	heading.add_theme_constant_override("outline_size",6)
	heading.add_theme_color_override("font_outline_color",Ticket.INK)
	options.add_spacer(false)
	var strip:=PanelContainer.new()
	strip.add_theme_stylebox_override("panel",WorkshopSkin.plate(Color("10292eef"),Color("bb9051"),0))
	options.add_child(strip)
	var tools:=_row(strip)
	tools.add_theme_constant_override("separation",2)
	filter = LineEdit.new()
	filter.placeholder_text = "搜索剧名"
	filter.clear_button_enabled = true
	Marquee.search(filter)
	filter.custom_minimum_size.x=224
	filter.text_changed.connect(func(_v): scroll.scroll_horizontal=0; _populate())
	tools.add_child(filter)
	filter.hide()
	var search:=_button(tools,"搜索",_toggle_search)
	Marquee.style(search,"paper",78)
	search.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	filter.visibility_changed.connect(func(): search.text="收起" if filter.visible else "搜索")
	var import_btn:=_button(tools,"导入作品包",sharing.choose)
	Marquee.style(import_btn,"paper",135)
	import_btn.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	var mute := _button(tools,"有声" if theatre.sound.enabled else "静音",func():
		theatre.sound.enabled=not theatre.sound.enabled
		theatre.sound.stream_paused=true
		music.enabled=theatre.sound.enabled)
	mute.pressed.connect(func(): mute.text="有声" if theatre.sound.enabled else "静音")
	Marquee.style(mute,"paper",76)
	mute.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	var rail:=_row(content)
	rail.add_theme_constant_override("separation",4)
	rail.size_flags_vertical=Control.SIZE_EXPAND_FILL
	prev_btn=_button(rail,"‹",_page.bind(-3))
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	rail.add_child(scroll)
	next_btn=_button(rail,"›",_page.bind(3))
	for btn in [prev_btn,next_btn]:
		Marquee.style(btn,"arrow",GUTTER-4)
	cards.size_flags_vertical=Control.SIZE_EXPAND_FILL
	cards.alignment=BoxContainer.ALIGNMENT_CENTER
	cards.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation",GAP)
	# A short shelf, centered under the actual number of books.
	scroll.draw.connect(func():
		if not cards.get_child_count() or not cards.get_child(0) is Volume: return
		var width:=minf(scroll.size.x-6,cards.get_child_count()*STRIDE+40)
		var base:=Vector2((scroll.size.x-width)*0.5,(scroll.size.y+cards.get_child(0).size.y)*0.5-4)
		scroll.draw_rect(Rect2(base,Vector2(width,10)),Ticket.INK)
		scroll.draw_rect(Rect2(base,Vector2(width,3)),Color("eab772")))
	scroll.add_child(cards)
	scroll.get_h_scroll_bar().value_changed.connect(_pages)
	scroll.get_h_scroll_bar().changed.connect(_pages)
	leaves.add_child(page_note)
	page_note.position=Vector2(0,522)
	page_note.size=Vector2(984,36)
	page_note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	page_note.add_theme_font_size_override("font_size",20)
	page_note.add_theme_color_override("font_color",Color("ffe3a4"))
	page_note.add_theme_constant_override("outline_size",6)
	page_note.add_theme_color_override("font_outline_color",Ticket.INK)
	page_note.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.visibility_changed.connect(_sync_footer)
	notice.minimum_size_changed.connect(_sync_footer)
	leaves.add_child(notice)
	notice.position=Vector2(40,522)
	notice.size=Vector2(904,40)
	notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size",19)
	notice.add_theme_constant_override("outline_size",7)
	notice.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
	notice.text="；".join(library.issues).left(220)
	house.house.add_child(murmur)
	murmur.mouse_filter=Control.MOUSE_FILTER_IGNORE
	murmur.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	murmur.position=Vector2(480,759)
	murmur.size=Vector2(640,56)
	murmur.add_theme_font_size_override("font_size",27)
	murmur.add_theme_color_override("font_color",Color("fff0bf"))
	murmur.add_theme_color_override("font_outline_color",Color("161a21"))
	murmur.add_theme_constant_override("outline_size",8)
	await _populate(true)
	if not is_inside_tree(): return
	set_process(true)

func _process(dt:float) -> void:
	if not opening:
		if not content.is_visible_in_tree() or curtain.moving or filter.visible or delete_dialog.visible or sharing.busy() or not get_window().has_focus():
			murmur.hide()
			return
		idle_time-=dt
		if idle_time<=0:
			idle_time=randf_range(13.0,23.0)
			var motion=house.house.motion
			if reaction%2==0:
				motion.nod_at=house.clock
				music.cue("director",1.0,-9.0)
			else:
				motion.fan=randi_range(0,5)
				motion.cheer_at=house.clock
				music.cue("scattered_claps",1.0,-7.0)
			murmur.text=["导演：下一场，谁来打头阵？","观众：我押一个大团圆。","导演：灯光就位，等你的本子。","观众：前排的帽子，往下挪挪！","导演：别急，开场前还能改。","观众：今天有加演吗？"][reaction]
			reaction=(reaction+1)%6
			murmur.show()
			murmur.modulate.a=0
			var fade:=create_tween()
			fade.tween_property(murmur,"modulate:a",1.0,0.2)
			fade.tween_interval(2.5)
			fade.tween_property(murmur,"modulate:a",0.0,0.4)
		return
	_opening_time+=dt
	var amount:=1.0-smoothstep(0.0,0.337,_opening_time)
	house.house.pull(amount,false)
	if amount<=0:
		opening=false
		content.mouse_behavior_recursive=Control.MOUSE_BEHAVIOR_INHERITED

func _sync_footer() -> void:
	page_note.visible=content.visible and notice.text.is_empty()

func _toggle_search() -> void:
	filter.visible=not filter.visible
	if filter.visible:
		filter.grab_focus()
		filter.edit()
	elif not filter.text.is_empty():
		filter.clear()
		scroll.scroll_horizontal=0
		_populate()

func refresh() -> void:
	library.refresh()
	notice.text = "；".join(library.issues).left(220)
	_populate()

func _populate(staged:=false) -> void:
	if turning: turning.kill()
	_press=Vector2.INF
	_book=null
	for card in cards.get_children():
		cards.remove_child(card)
		card.queue_free()
	var query := filter.text.strip_edges().to_lower()
	var ordered := library.entries.keys().filter(func(key): return not library.entries[key].builtin)
	ordered.sort_custom(func(a,b):
		var left:int=library.entries[a].get("modified",0)
		var right:int=library.entries[b].get("modified",0)
		return left>right if left!=right else a<b)
	ordered.append_array(library.entries.keys().filter(func(key): return library.entries[key].builtin))
	for id in ordered:
		var data: Dictionary = library.entries[id]
		if query!="" and not data.title.to_lower().contains(query): continue
		var paper:=Volume.new(data,cards.get_child_count())
		cards.add_child(paper)
		if not staged and cards.get_child_count()<=4: Art.reveal(paper,cards.get_child_count()*0.036)
		if staged and cards.get_child_count()%3==0:
			await get_tree().process_frame
			if leaving: return
	scroll.queue_redraw()
	heading.text=("找到 %d 部" if query!="" else "我的作品  ·  %d 部")%cards.get_child_count()
	_pages.call_deferred()
	if cards.get_child_count()==0:
		if query.is_empty() and library.issues.is_empty():
			_first_play()
			return
		var hint:="没有找到匹配的剧本，试试其他剧名" if not query.is_empty() else "未能加载作品，请查看下方提示"
		var prompt:=_label(cards,hint,24)
		prompt.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		prompt.add_theme_constant_override("outline_size",7)
		prompt.add_theme_color_override("font_outline_color",Ticket.INK)
		if query!="":
			var reset:=_button(cards,"清空搜索",func():
				filter.clear()
				_populate())
			reset.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			Marquee.style(reset,"plain",140)

func _first_play() -> void:
	var plate:=PanelContainer.new()
	plate.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	plate.add_theme_stylebox_override("panel",WorkshopSkin.plate(Color("10292ef5"),Color("bb9051"),28))
	cards.add_child(plate)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",16)
	plate.add_child(column)
	var title:=_label(column,"写下你的第一出戏",34,"ffe3a4")
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var hint:=_label(column,"从空白剧本开始，或导入已有的作品包。",21)
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var actions:=_row(column)
	actions.alignment=BoxContainer.ALIGNMENT_CENTER
	Marquee.style(_button(actions,"＋ 新建剧本",edit.bind(""),true),"new",178)
	Marquee.style(_button(actions,"导入作品包",sharing.choose),"paper",178)

func _ask_delete(item: Dictionary) -> void:
	if item.builtin: return
	pending_delete = item
	delete_dialog.dialog_text = "删除《%s》？\n删除后无法撤销，已导出的作品包不受影响。" % item.title
	delete_dialog.popup_centered_clamped(Vector2i(560,224))
	delete_dialog.get_cancel_button().grab_focus()

func _delete_confirmed() -> void:
	if pending_delete.is_empty(): return
	var item := pending_delete
	pending_delete = {}
	var problem := library.delete_local(item.id,item.digest)
	_close_program()
	if problem=="": _populate()
	else: refresh()
	sharing.message.emit("已删除《%s》" % item.title if problem=="" else problem,problem!="")

func edit(id: String) -> void:
	curtain.cross(_edit.bind(id),music)

func _edit(id:String) -> void:
	var source := Doc.new()
	if id!="":
		var problem := library.open(id,source)
		if problem!="":
			notice.text = problem
			return
	editor = load(WORKBENCH_PATH).new()
	_mode(true)
	editor.local_library = library
	editor.preferred_skin = theatre.skin_index
	editor.back_requested.connect(_return_to_list)
	editor.visibility_changed.connect(_editor_visibility)
	content.hide()
	editor.doc = source
	editor.act_id = source.book.entry
	shell.add_child(editor)

func _editor_visibility() -> void:
	if is_instance_valid(editor): shell.visible = editor.visible

func _return_to_list() -> void:
	curtain.cross(_restore_list,music)

func _restore_list() -> void:
	editor.visibility_changed.disconnect(_editor_visibility)
	editor.queue_free()
	editor = null
	_mode(false)
	content.show()
	Art.reveal(content)
	refresh()

func read_program(id:String) -> void:
	if program.active() or opening or leaving or is_instance_valid(editor): return
	curtain.cross(_read.bind(id),music)

func _read(id:String) -> void:
	var error:=program.select(theatre,id,library)
	if error!="":
		refresh()
		notice.text=error
		return
	if turning: turning.kill()
	old_bill=theatre.workshop_bill
	old_state=theatre.show_run.state
	old_title=theatre.get_node("Title").visible
	old_caption=theatre.subtitle
	old_duration=theatre.speech_left
	shell.hide()
	theatre.workshop_bill=program
	theatre.show_run.state="bill"
	theatre.get_node("Title").hide()
	theatre.get_node("StagePaper").edition=""
	theatre.pointer.reset_selection()
	theatre.get_node("House").pull(0.0,false)
	theatre.say("",0)
	theatre.process_mode=previous_mode
	theatre.sound.stream_paused=previous_audio
	theatre.show()
	theatre.sound.cue("paper")
	var paper=theatre.get_node("StagePaper")
	paper.modulate.a=0.0
	create_tween().tween_property(paper,"modulate:a",1.0,0.15)

func program_command(key:String) -> bool:
	if delete_dialog.visible or sharing.busy() or is_instance_valid(program.public_show): return true
	match key:
		"leave_bill": curtain.cross(_close_program,theatre.sound)
		"shelf_edit":
			var id:=program.id
			curtain.cross(func():
				_close_program()
				_edit(id),theatre.sound)
		"shelf_export": sharing.export_from(program.id)
		"shelf_delete": _ask_delete(program.item)
		"perform":
			var error:=program.launch(theatre)
			if error!="": theatre.say(error,4)
			else: program.public_show.closed.connect(_close_program,CONNECT_ONE_SHOT)
		_: return false
	return true

func _close_program() -> void:
	if not program.active(): return
	theatre.pointer.cancel()
	theatre.hide()
	theatre.process_mode=Node.PROCESS_MODE_DISABLED
	theatre.sound.stream_paused=true
	program.clear(theatre)
	theatre.get_node("StagePaper").modulate.a=1.0
	theatre.workshop_bill=old_bill
	old_bill=null
	theatre.show_run.state=old_state
	theatre.get_node("Title").visible=old_title
	theatre.say(old_caption,old_duration)
	shell.show()

func back(navigate:=true) -> void:
	if leaving or opening or curtain.moving or is_instance_valid(program.public_show): return
	if delete_dialog.visible:
		delete_dialog.hide()
		pending_delete = {}
		return
	if sharing.busy(): return
	if program.active():
		curtain.cross(_close_program,theatre.sound)
		return
	if is_instance_valid(editor):
		if is_instance_valid(editor.show_host) or editor.exchange.busy(): return
		if is_instance_valid(editor.studio._layer): return
		if navigate and editor.step_back(): return
		editor._guard(_return_to_list)
	elif navigate and filter.visible: _toggle_search()
	else: close()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and shell.visible:
		get_viewport().set_input_as_handled()
		back()

func close() -> void:
	if leaving or is_instance_valid(program.public_show): return
	if curtain.moving: return
	leaving = true
	curtain.cross(_leave,music)

func _leave() -> void:
	_close_program()
	theatre.workshop_foyer = null
	theatre.process_mode = previous_mode
	theatre.show()
	theatre.sound.stream_paused = previous_audio
	shell.hide()
	backdrop.hide()
	if curtain.moving:
		while curtain.moving: await get_tree().process_frame
	queue_free()
