extends CanvasLayer
## 邀约浮层属于当前房间，演出另起舞台。隐藏菜单不停止房间轮询。
const Exchange=preload("res://workshop/runtime/book_exchange.gd")
const Doc=preload("res://workshop/core/document.gd")
const Checks=preload("res://workshop/core/diagnostics.gd")
var room
var deal: Exchange
var active:=false
var live: Node
var shell: ColorRect
var page: VBoxContainer
var body: VBoxContainer
var foot: HBoxContainer
var note: Label
var previous_mode: int
var previous_room: int
var previous_audio: bool
var progress: ProgressBar
var showing_books:=false

func bind_room(owner_room) -> void:
	room=owner_room
	deal=room.exchange
	deal.changed.connect(refresh)
	deal.started.connect(_launch)
	layer=45
	hide()

func _panel(color:String,padding:int) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(color)
	style.set_content_margin_all(padding)
	style.set_corner_radius_all(12)
	return style

func _text(box:Control,caption:String,px:=23,tint:="f7e3be") -> Label:
	var label:=Label.new()
	box.add_child(label)
	label.text=caption
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",Color(tint))
	return label

func _button(box:Control,caption:String,callback:Callable,primary:=false) -> Button:
	var b:=Button.new()
	b.text=caption
	b.custom_minimum_size=Vector2(148,60)
	b.add_theme_font_size_override("font_size",23)
	preload("res://workshop/ui/workshop_skin.gd").button(b,primary,10)
	b.pressed.connect(callback)
	box.add_child(b)
	return b

func _open() -> void:
	if active: return
	active=true
	var stage=room.stage
	stage.workshop_foyer=self
	stage.pointer.cancel()
	room.panel_open=false
	previous_mode=stage.process_mode
	previous_room=room.process_mode
	previous_audio=stage.sound.stream_paused
	room.process_mode=Node.PROCESS_MODE_ALWAYS
	stage.process_mode=Node.PROCESS_MODE_DISABLED
	stage.sound.stream_paused=true
	shell=ColorRect.new()
	add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.color=Color("100b17be")
	shell.theme=preload("res://workshop/ui/workshop_skin.gd").theme_for(true)
	preload("res://workshop/ui/playbill_art.gd").install(shell)
	preload("res://workshop/ui/workshop_audio.gd").mount(shell,stage.sound.enabled)
	preload("res://workshop/ui/playbill_art.gd").reveal(shell)
	var panel:=PanelContainer.new()
	shell.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left=-415
	panel.offset_right=415
	panel.offset_top=-272
	panel.offset_bottom=272
	var paper:=preload("res://workshop/ui/workshop_skin.gd").surface(32)
	paper.border_color=Color("bb9065")
	paper.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel",paper)
	page=VBoxContainer.new()
	page.add_theme_constant_override("separation",15)
	panel.add_child(page)
	show()
	panel.pivot_offset=Vector2(415,272)
	panel.scale=Vector2(0.96,0.96)
	panel.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(panel,"scale",Vector2.ONE,0.18)

func _layout(title:String) -> void:
	_open()
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	progress=null
	_text(page,"剧  本  工  坊     /     双人同台     ·     "+("房主" if deal.host else "受邀演员"),19,"e7aa78")
	_text(page,title.left(20),36)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	body=VBoxContainer.new()
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",14)
	scroll.add_child(body)
	note=_text(page,"",20,"e7bd93")
	foot=HBoxContainer.new()
	foot.add_theme_constant_override("separation",16)
	page.add_child(foot)
	_button(foot,"返回舞台" if showing_books else "取消邀约",back)
	var spacer:=Control.new()
	spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)

func browse() -> void:
	if not deal.host or deal.phase not in ["","closed"]: return
	showing_books=true
	_layout("挑一出双人戏")
	var shelf=room.stage.workshop_shelf
	shelf.refresh()
	for item in shelf.entries.values():
		if item.min>2 or item.max<2: continue
		var row:=HBoxContainer.new()
		body.add_child(row)
		_text(row,item.title.left(19)+"\n"+item.type+"   ·   %d 幕"%item.acts,22)
		_button(row,"同台试演",invite.bind(item.id,true))
		_button(row,"邀请同伴",invite.bind(item.id),true)
	if not body.get_child_count():
		_text(body,"本机暂无支持双人同台的剧本",25)
		_text(body,"回到主菜单，在剧本工坊导入双人作品包，再邀请同伴。",20,"e7bd93")

func invite(id:String,rehearsal:=false) -> void:
	var doc:=Doc.new()
	var problem:String=room.stage.workshop_shelf.open(id,doc)
	if problem=="":
		for item in Checks.new().scan(doc.book):
			if not item.warning:
				problem=item.text
				break
	if problem=="": problem=deal.invite(doc.book,rehearsal)
	if problem!="": note.text=problem.left(60)

func _accept() -> void:
	var doc:=Doc.new()
	var shelf=room.stage.workshop_shelf
	shelf.refresh()
	deal.accept(doc.book if shelf.open(deal.book_id,doc)=="" else {})

func refresh() -> void:
	if deal.phase=="closed":
		dismiss()
		if room.stage: room.stage.say(deal.reason,2.6)
		return
	if deal.phase=="playing": return
	if deal.phase=="offer" and room.entrance>0: return
	showing_books=false
	_layout(("试演 · " if deal.is_rehearsal() else "")+"《"+deal.title+"》")
	match deal.phase:
		"offer":
			_text(body,"房主邀请你一起试演，会记录这次走过的剧情分支。" if deal.is_rehearsal() else "房主邀请你同台演出。",26)
			_text(body,"第 %d 版   ·   %.1f KB"%[deal.revision,deal.size/1024.0],22,"dbb38d")
			note.text="优先使用本机相同版本，临时接收的剧本不会写入剧库。"
			_button(foot,"接受邀请",_accept,true)
		"ready":
			var me:=0 if deal.host else 1
			var entry:=Exchange.Schema.find(deal.book.acts,deal.book.entry)
			_text(body,str(entry.get("synopsis","")).left(90),21,"e3c4a5")
			for part in deal.book.roles:
				if part.control!="player": continue
				var row:=HBoxContainer.new()
				body.add_child(row)
				var slot:=deal.cast.find(part.id)
				var state:=""
				if slot>=0: state=("你" if slot==me else "同伴")+(" · 已准备" if deal.prepared[slot] else " · 已选")
				_text(row,part.name.left(12),26)
				_text(row,state,21,"9bd9c1" if slot>=0 and deal.prepared[slot] else "e3c4a5")
				var pick:=_button(row,"让出角色" if slot==me else ("已占用" if slot>=0 else "出演"),deal.choose.bind("" if slot==me else part.id))
				pick.disabled=deal.prepared[me] or slot==1-me
			note.text="双方已准备，等待房主开演。" if deal.can_start() else "选好角色后，点「准备」。"
			_button(foot,"取消准备" if deal.prepared[me] else "准备",deal.confirm.bind(not deal.prepared[me]),not deal.prepared[me]).disabled=deal.cast[me]==""
			if deal.host: _button(foot,"开始试演" if deal.is_rehearsal() else "开演",deal.begin,true).disabled=not deal.can_start()
		_:
			_text(body,{"role_sending":"正在分发角色台词…","role_sent":"等待演员核对台词…","role_receiving":"正在接收你的角色台词…","role_verified":"台词已就绪，等待开演…","waiting":"等待同伴接受邀请…","sending":"正在发送剧本…","receiving":"正在接收剧本…"}.get(deal.phase,"正在核对剧本…"),25)
			if deal.phase in ["sending","receiving","role_sending","role_receiving"]:
				progress=ProgressBar.new()
				progress.max_value=deal.private_size if deal.phase.begins_with("role_") else deal.size
				body.add_child(progress)

func _process(_dt:float) -> void:
	if not active and deal.phase=="offer" and room.entrance<=0: refresh()
	if is_instance_valid(progress): progress.value=deal.buffer.size() if deal.phase=="role_receiving" else deal.offset

func _launch() -> void:
	hide()
	room.stage.hide()
	live=load("res://workshop/runtime/network_show.gd").new()
	add_child(live)
	shell.hide()
	live.start(room)

func back() -> void:
	if live: return # 演出中的返回由前景舞台处理
	if showing_books: dismiss()
	else: deal.cancel("对方已取消邀约")

func _unhandled_input(event:InputEvent) -> void:
	if active and not live and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()

func dismiss() -> void:
	if not active: return
	active=false
	if live:
		live.stop()
		live.queue_free()
		live=null
	hide()
	shell.queue_free()
	progress=null
	var stage=room.stage
	stage.workshop_foyer=null
	stage.show()
	stage.process_mode=previous_mode
	stage.sound.stream_paused=previous_audio
	room.process_mode=previous_room
