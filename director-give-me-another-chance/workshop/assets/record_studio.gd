extends PanelContainer
signal saved(asset: Dictionary)
signal cancelled
const Tape=preload("res://workshop/core/recording.gd")
const Replay=preload("res://workshop/runtime/playback.gd")
const Storage=preload("res://workshop/core/preview_exchange.gd")
var stage:=preload("res://workshop/assets/stage.gd").new()
var title:=LineEdit.new()
var status:=Label.new()
var draft: Dictionary
var recorder: Tape
var replay: Replay
var record: Button
var preview: Button
var save: Button
var ticket:=""
var toolbar:=BoxContainer.new()
var actions:=HBoxContainer.new()
var paper:=StyleBoxFlat.new()

func _fit_toolbar() -> void:
	# The panel's own minimum size may already exceed a narrow viewport.
	var width:=get_viewport_rect().size.x
	var compact:=width<640.0
	toolbar.vertical=compact
	paper.set_content_margin_all(10 if compact else 18)
	status.add_theme_font_size_override("font_size",17 if compact else 21)
	for button_node in actions.get_children():
		button_node.custom_minimum_size.x=78 if compact else 102
		button_node.add_theme_font_size_override("font_size",16 if compact else 20)
		button_node.size_flags_horizontal=SIZE_EXPAND_FILL if compact else SIZE_FILL
	actions.size_flags_horizontal=SIZE_FILL


func button(parent: Control,text: String,fn: Callable) -> Button:
	var b:=Button.new()
	b.text=text
	b.custom_minimum_size=Vector2(102,48)
	b.add_theme_font_size_override("font_size",20)
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

var meter:=ProgressBar.new()

func _meter(total:float,ink:Color) -> void:
	meter.max_value=maxf(total,0.01)
	meter.value=0
	meter.add_theme_stylebox_override("fill",preload("res://workshop/ui/workshop_skin.gd").plate(ink,ink,0,0))
	meter.show()

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme=preload("res://workshop/ui/workshop_skin.gd").theme_for(true)
	paper.bg_color=preload("res://workshop/ui/workshop_skin.gd").INK
	paper.set_content_margin_all(18)
	add_theme_stylebox_override("panel",paper)
	var box:=VBoxContainer.new()
	add_child(box)
	var row:=HBoxContainer.new()
	box.add_child(toolbar)
	row.size_flags_horizontal=SIZE_EXPAND_FILL
	toolbar.add_child(row)
	toolbar.add_child(actions)
	button(row,"取消",_cancel)
	title.placeholder_text="录制名称"
	title.size_flags_horizontal=SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size",22)
	row.add_child(title)
	record=button(actions,"开始录制",_record)
	preload("res://workshop/ui/workshop_skin.gd").button(record,true)
	record.set_meta(&"cue","pop")
	preview=button(actions,"回看",_review)
	save=button(actions,"保存录制",_save)
	stage.size_flags_vertical=SIZE_EXPAND_FILL
	box.add_child(stage)
	stage.show_target=false
	save.set_meta(&"cue","pencil")
	var music = preload("res://workshop/ui/workshop_audio.gd").mount(self)
	music.actor(self,stage.body)
	preload("res://workshop/ui/stage_print.gd").entrance(self)
	status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color",Color("f5c686"))
	meter.show_percentage=false
	meter.custom_minimum_size.y=8
	meter.hide()
	box.add_child(meter)
	box.add_child(status)
	get_viewport().size_changed.connect(_fit_toolbar)
	_fit_toolbar()
	title.text_submitted.connect(func(_text):title.release_focus())
	if get_tree().current_scene!=self: return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--asset-ticket="): continue
		var token:=arg.trim_prefix("--asset-ticket=")
		if not token.begins_with("edit_") or not token.is_valid_ascii_identifier() or token.length()>60: break
		ticket="res://workshop/assets/.exchange/"+token
		edit(Storage.read_file(ticket+".in.json"))
		return
	get_tree().quit(2)

func edit(asset: Dictionary) -> void:
	draft=asset.duplicate(true)
	title.text=draft.get("name","")
	_idle()

func _idle() -> void:
	meter.hide()
	var valid:=Tape.validate(draft.get("data",{}))==""
	preview.disabled=not valid
	save.disabled=not valid
	preview.text="回看"
	record.text="重新录制" if valid else "开始录制"
	stage.mouse_filter=MOUSE_FILTER_STOP
	status.text="已录制 %.1f 秒 · 可回看或重新录制"%draft.data.duration if valid else "开始录制后，直接拖动演员表演 · 最长 90 秒"

func _record() -> void:
	if recorder:
		var data:=recorder.stop()
		recorder=null
		stage.cancel_drag()
		var problem:=Tape.validate(data)
		if problem=="": draft.data=data
		_idle()
		if problem!="": status.text=problem+("，已保留上一次录制" if not save.disabled else "")
		return
	if replay: _review()
	title.release_focus()
	stage.reset()
	recorder=Tape.new()
	recorder.start(stage.body)
	record.text="停止录制"
	_meter(90,Color("ff7454"))
	preview.disabled=true
	save.disabled=true

func _review() -> void:
	if replay:
		replay.stop()
		replay=null
		_idle()
		return
	stage.reset()
	stage.mouse_filter=MOUSE_FILTER_IGNORE
	preview.text="停止回看"
	_meter(draft.data.duration,Color("85d8c4"))
	replay=Replay.new()
	replay.begin(stage.body,draft.data,{})

func _physics_process(dt: float) -> void:
	if recorder:
		recorder.advance(dt)
		meter.value=recorder.elapsed
		status.text="●  录制中   %.1f / 90 秒"%recorder.elapsed
		if recorder.full: _record()
	elif replay:
		var result:=replay.advance(dt)
		meter.value=replay.time
		status.text="回看   %.1f / %.1f 秒"%[replay.time,draft.data.duration]
		if result!="":
			var at:=replay.first_offset
			_review()
			status.text="回看完成" if result=="success" else ("首次偏离 · %.1f 秒"%at if at>=0 else "回放被打断")

func _save() -> void:
	if title.text.strip_edges()=="" or Tape.validate(draft.data)!="":
		status.text="请填写名称并录下一次动作"
		return
	draft.name=title.text.strip_edges()
	if ticket!="":
		if Storage.write_file(ticket+".out.json",{"status":"saved","asset":draft})!=OK:
			status.text="写入失败，请重新保存"
			return
		get_tree().quit()
	else: saved.emit(draft)

func _cancel() -> void:
	if ticket!="":
		Storage.write_file(ticket+".out.json",{"status":"cancelled"})
		get_tree().quit()
	else: cancelled.emit()
