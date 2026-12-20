extends Control
## 游戏内 add_child 后调用 edit。宿主管理关闭、历史及保存到作品。
signal saved(asset: Dictionary)
signal cancelled
const Schema = preload("res://workshop/core/schema.gd")
const Score = preload("res://workshop/assets/scorer.gd")
const Catalog = preload("res://workshop/assets/catalog.gd")
const Stage = preload("res://workshop/assets/stage.gd")
const GOLD := Stage.GOLD
const INK := Stage.INK
const PAPER := Stage.PAPER
const JADE := Stage.JADE
var stage := Stage.new()
var draft := {}
var title := LineEdit.new()
var save: Button
var area := BoxContainer.new()
var settings := VBoxContainer.new()
var scroll := ScrollContainer.new()
var verdict := Label.new()
var meter := ProgressBar.new()
var hint := Label.new()
var held := 0.0
var _copy := false
var _bad := ""
var _pending := {}
var _flip := false
var _foot_note:Label
var quick:=VBoxContainer.new()
var _weight_boxes:={}
var _contacts:={}
var _auto_toggle:CheckButton
var _auto_summary:Label
var _quick_feet:Label
var _quick_contacts:Array[Button]=[]
var _neutral := PackedVector2Array()
var _auto_weight := false
var _completed := 0.0
var _kind_label := Label.new()

const StudioSkin = preload("res://workshop/ui/workshop_skin.gd")
const Print = preload("res://workshop/ui/stage_print.gd")
var _has_target := false
var _advanced := false
var _capture_button: Button
var _tools: HBoxContainer
var _sound: AudioStreamPlayer
var _panel := PanelContainer.new()
var _score_ready := false
var _stamp := Node2D.new()
var _sample := Control.new()
var _feedback := VBoxContainer.new()

func _fill(c: Control) -> void:
	c.size_flags_horizontal = SIZE_EXPAND_FILL

func _label(parent: Control, text: String, color := PAPER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color",color)
	parent.add_child(l)
	return l

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	return row

func _button(parent: Control, text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 48
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_physics_priority = 10
	theme = StudioSkin.theme_for(true)
	theme.set_constant("separation","VBoxContainer",10)
	var bg := ColorRect.new()
	bg.color = StudioSkin.INK
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	add_child(stack)
	stack.set_anchors_and_offsets_preset(PRESET_FULL_RECT,PRESET_MODE_MINSIZE,14)
	var header := _row(stack)
	header.add_child(_kind_label)
	_kind_label.add_theme_color_override("font_color",GOLD)
	_kind_label.add_theme_font_size_override("font_size",27)
	title.placeholder_text = "素材名称"
	_fill(title)
	header.add_child(title)
	_button(header,"取消",_cancel)
	save = _button(header,"保存",_save)
	StudioSkin.button(save,true,10)
	save.set_meta(&"cue","pencil")
	title.text_submitted.connect(func(_text): title.release_focus())
	stack.add_child(area)
	area.add_theme_constant_override("separation",16)
	area.size_flags_vertical = SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	area.add_child(left)
	_fill(left)
	left.size_flags_vertical = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 2.2
	left.add_child(stage)
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	_feedback.add_child(verdict)
	verdict.clip_text = true
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verdict.add_theme_font_size_override("font_size",19)
	verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.add_child(meter)
	meter.show_percentage = false
	meter.custom_minimum_size.y = 8
	meter.add_theme_stylebox_override("fill",StudioSkin.plate(JADE,JADE,0,1))
	meter.add_theme_stylebox_override("background",StudioSkin.plate(StudioSkin.PANEL,StudioSkin.EDGE,0,1))
	_tools = _row(left)
	_capture_button = _button(_tools,"定格为目标",_capture)
	_capture_button.set_meta(&"cue","pop")
	StudioSkin.button(_capture_button,true)
	_button(_tools,"重置演员",_reset)
	_button(_tools,"翻转预览",_mirror)
	_button(_tools,"隐藏目标",_toggle).name = "Toggle"
	for b in _tools.get_children(): _fill(b)
	left.add_child(hint)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color",GOLD)
	area.add_child(_panel)
	_panel.add_theme_stylebox_override("panel",StudioSkin.surface(14))
	_panel.size_flags_vertical = SIZE_EXPAND_FILL
	_fill(_panel)
	var rail := VBoxContainer.new()
	_panel.add_child(rail)
	rail.add_child(_feedback)
	_feedback.add_child(_sample)
	_sample.mouse_filter = MOUSE_FILTER_IGNORE
	_sample.add_child(_stamp)
	_sample.resized.connect(_stamp.queue_redraw)
	_stamp.draw.connect(_draw_target)
	rail.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_fill(scroll)
	var contents:=VBoxContainer.new()
	scroll.add_child(contents)
	_fill(contents)
	contents.add_child(quick)
	quick.hide()
	contents.add_child(settings)
	stage.joint_tapped.connect(_pick_joint)
	_fill(settings)
	_sound = preload("res://workshop/ui/workshop_audio.gd").mount(self)
	_sound.actor(self,stage.body)
	Print.entrance(self)
	resized.connect(_resize)
	_resize()
	if not _pending.is_empty(): _open(_pending)

func _resize() -> void:
	area.vertical = size.x<990 and size.y>size.x*0.8
	_sample.custom_minimum_size.y = clampf(size.y*0.18,88,170)
	_sample.visible = size.y>=630 and not area.vertical
	theme.default_font_size = 16 if size.x<950 else (18 if size.x<1250 else 20)
	_panel.custom_minimum_size.x = 0 if area.vertical else minf(454,size.x*0.43)
	for b in _tools.get_children(): b.add_theme_font_size_override("font_size",14 if size.x<860 else theme.default_font_size)
	_kind_label.visible = size.x>=620

func _draw_target() -> void:
	if not _has_target or _bad!="": return
	var paired:bool=draft.data.get("mirror",false)
	var width:=_sample.size.x/(2 if paired else 1)
	var height:=_sample.size.y-32
	if width<10 or height<10: return
	if paired:
		_stamp.draw_line(Vector2(width,10),Vector2(width,height+18),Color(GOLD,0.35),1)
	for i in (2 if paired else 1):
		var flip:bool=i==1 if paired else stage.mirrored
		var center:=Vector2(width*(i+0.5),height*0.5+5)
		var tint:=JADE if flip else GOLD
		var caption:="左右镜像" if flip else "原始目标"
		if not paired and flip: caption+=" · 仅预览"
		_stamp.draw_string(get_theme_default_font(),Vector2(i*width,height+25),caption,HORIZONTAL_ALIGNMENT_CENTER,width,16,tint)
		if stage.face_mode and stage.face_rule:
			var scale_by:=minf(height/146.0,width/144.0)
			_stamp.draw_set_transform(center-Vector2(72,73)*scale_by,0,Vector2.ONE*scale_by)
			_stamp.draw_texture_rect(stage.body.rig.skin.head,Rect2(0,0,144,146),false)
			stage.mirror.paint.draw_face(_stamp,Catalog.face_rule(draft.data.face,flip).target())
		elif stage.model.size()>=15:
			var pose=stage.model if flip==stage.mirrored else Catalog.Session.Eval.mirror(stage.model)
			var bounds:=Rect2(pose[0],Vector2.ZERO)
			for point in pose: bounds=bounds.expand(point)
			bounds=bounds.grow(60)
			var ratio:=minf(height/bounds.size.y,width/bounds.size.x)
			_stamp.draw_set_transform(center-bounds.get_center()*ratio,0,Vector2.ONE*ratio)
			Stage.Icon.draw(_stamp,pose,7,tint)
			Stage.Icon.draw(_stamp,pose,0,INK)
		_stamp.draw_set_transform(Vector2.ZERO)

func edit(asset: Dictionary) -> void:
	_pending = asset.duplicate(true)
	if is_node_ready(): _open(_pending)

func _open(asset: Dictionary) -> void:
	_pending = {}
	_completed = 0.0
	var kind: String = asset.get("kind","")
	var face := kind=="face"
	stage.marked_joint=-1
	stage.set_mode(face)
	_auto_weight = kind=="action" and asset.get("data")=={}
	if kind=="action": _neutral = Catalog.unpack(Catalog.capture(kind,stage.body).points)
	_advanced = false
	_has_target = asset.get("data",{})!={}
	stage.show_target = _has_target
	_kind_label.text = "表情工坊" if face else "动作工坊"
	var d := Catalog.expand(asset).duplicate(true)
	if asset.get("data")=={}: d = Catalog.capture(kind,stage.body)
	_copy = asset.get("data") is Dictionary and asset.data.has("builtin")
	draft = {"kind":kind,"name":asset.get("name",""),"id":asset.get("id",""),"data":d}
	title.text = draft.name
	_bad = Score.validate(kind,d)
	if _bad=="": stage.reference(d)
	_rebuild()
	scroll.scroll_vertical = 0

func _official(key: String) -> void:
	_open({"kind":draft.kind,"id":"","name":Catalog.names(draft.kind)[key]+" · 副本","data":{"builtin":key}})

func _reset() -> void:
	stage.reset()
	held = 0

func _toggle() -> void:
	stage.show_target = not stage.show_target
	find_child("Toggle",true,false).text = "隐藏目标" if stage.show_target else "显示目标"

func _mirror() -> void:
	if _bad!="": return
	stage.mirrored = not stage.mirrored
	_tools.get_child(2).text="还原预览" if stage.mirrored else "翻转预览"
	stage.reference(draft.data)
	_stamp.queue_redraw()

func _capture() -> void:
	if draft.is_empty() or _bad!="": return
	var snapshot := Catalog.capture(draft.kind,stage.body)
	var d: Dictionary = draft.data
	if draft.kind=="face":
		d.face = snapshot.face
		d.erase("mood")
	elif d.has("event") or d.has("training") or d.has("kneel") or d.has("upright"):
		# 基础动作的示例不代表它的动态规则。重拍时明确切换到相似度。
		snapshot.threshold = d.threshold
		snapshot.seconds = d.seconds
		snapshot.mirror = d.mirror
		draft.data = snapshot
	else:
		d.points = snapshot.points
		d.ends = snapshot.ends
		d.kneeling = snapshot.kneeling
	if _auto_weight: _focus_weights(draft.data)
	stage.mirrored = false
	stage.reference(draft.data)
	_has_target = true
	if not stage.show_target: _toggle()
	_rebuild()

func _cancel() -> void:
	stage.cancel_drag()
	cancelled.emit()

func _save() -> void:
	if draft.is_empty() or _bad!="": return
	if not _has_target: _capture()
	var out := draft.duplicate(true)
	out.name = title.text.strip_edges()
	if out.name=="":
		title.grab_focus()
		return
	if Score.validate(out.kind,out.data)!="": return
	if _copy or out.id=="": out.id = Schema.uid(out.kind)
	stage.cancel_drag()
	saved.emit(out)

func _number(row: Control, value: float, hi: float, step: float, write: Callable) -> void:
	var n := SpinBox.new()
	n.max_value = hi
	n.step = step
	n.value = value
	n.custom_minimum_size = Vector2(108,48)
	n.alignment=HORIZONTAL_ALIGNMENT_CENTER
	n.value_changed.connect(func(v):
		write.call(v)
		held = 0)
	row.add_child(n)

func _flag(parent: Control, text: String, value: bool, write: Callable) -> void:
	var c := CheckButton.new()
	c.custom_minimum_size.y = 48
	c.text = text
	c.button_pressed = value
	c.toggled.connect(func(v):
		write.call(v)
		held = 0)
	parent.add_child(c)

func _choice(row: Control, options: Array, index: int, write: Callable) -> OptionButton:
	var box := OptionButton.new()
	box.custom_minimum_size.y = 48
	for item in options: box.add_item(item)
	box.select(index)
	box.item_selected.connect(func(i):
		write.call(i)
		held = 0)
	row.add_child(box)
	return box

func _rebuild() -> void:
	held = 0
	quick.hide()
	stage.joint_rules={}
	_contacts.clear()
	_weight_boxes.clear()
	_auto_toggle=null
	_auto_summary=null
	_quick_feet=null
	for child in settings.get_children():
		settings.remove_child(child)
		child.queue_free()
	save.text = "另存为" if _copy else ("保存目标" if _has_target else "保存当前")
	_capture_button.text = "更新目标" if _has_target else "定格为目标"
	_tools.get_child(2).text="还原预览" if stage.mirrored else "翻转预览"
	for i in [2,3]: _tools.get_child(i).visible = _has_target
	_tools.get_child(3).text = "隐藏目标" if stage.show_target else "显示目标"
	hint.text = "试摆后点「更新目标」重新定格。" if _has_target else ("拖动五官调整表情" if stage.face_mode else "轻点部位改判定，拖动摆姿势，长按选择重叠部位。")
	_feedback.visible = _has_target and _bad==""
	_stamp.queue_redraw()
	_score_ready = false
	Print.ticket(settings,"表情判定" if stage.face_mode else "动作判定")
	var names := Catalog.names(draft.kind)
	var official := _choice(settings,["套用已有示例…"]+names.values(),0,func(i):
		if i>0: _official(names.keys()[i-1]))
	official.get_popup().max_size.y = 540
	if _bad!="":
		_label(settings,_bad,StudioSkin.ROSE).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var d: Dictionary = draft.data
	if d.has("event"):
		_label(settings,"完成即触发 · "+Catalog.Legacy.MOVES[d.event],GOLD)
		_label(settings,"采集新参考会改用静态姿势评分。")
		Score.watch(stage.body).reset()
		return
	var row := _row(settings)
	if not d.has("mood"):
		if draft.kind=="face": _label(settings,"固定表情 · 蓝色虚影对照",JADE)
		_label(row,"达标分",GOLD)
		_number(row,d.threshold,100,1,func(v): d.threshold=v)
	row = _row(settings)
	_label(row,"保持秒数",GOLD)
	_number(row,d.seconds,600,0.01,func(v): d.seconds=v)
	if d.has("mood"):
		_label(settings,"笼统表情 · "+d.mood,JADE)
		_button(settings,"改成固定表情",func():
			d.erase("mood")
			_rebuild())
		return
	_flag(settings,"接受左右镜像",d.mirror,func(v):
		d.mirror=v
		_stamp.queue_redraw()
		if draft.kind=="action": _describe_feet(d))
	if draft.kind=="action":
		_foot_note=_label(settings,"",JADE)
		_foot_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		_foot_note.add_theme_font_size_override("font_size",17)
		_foot_note.add_theme_stylebox_override("normal",StudioSkin.plate(StudioSkin.PANEL,StudioSkin.EDGE,8,1))
		_describe_feet(d)
		_flag(settings,"重心须在支撑范围内",d.stable,func(v): d.stable=v)
	var advanced := VBoxContainer.new()
	var fold := _button(settings,"",func():
		_advanced = not _advanced
		advanced.visible = _advanced
		_show_fold(advanced))
	fold.name = "Advanced"
	settings.add_child(advanced)
	advanced.visible = _advanced
	_show_fold(advanced)
	if draft.kind=="face":
		_label(advanced,"参与评分的五官",GOLD)
		var grid := GridContainer.new()
		grid.columns = 2
		advanced.add_child(grid)
		for i in Catalog.Face.NAMES.size():
			_flag(grid,Catalog.Face.NAMES[i],i in d.parts,func(v): _include(d.parts,i,v))
		return
	if d.has("training") or d.has("upright") or d.has("kneel"):
		_label(settings,"保留官方判定 · 重新采集会改用相似度",JADE)
		_button(settings,"用参考姿势自定权重",_custom)
	if d.has("upright"): _flag(settings,"上身直立",d.upright,func(v): d.upright=v)
	_relations(d,advanced)
	_joints(d,advanced)
	stage.joint_rules=d
	_show_joint()

func _show_fold(advanced: Control) -> void:
	var fold := advanced.get_parent().get_node("Advanced") as Button
	fold.text = ("−  " if _advanced else "＋  ") + ("指定评分五官" if stage.face_mode else "关节、着地与位置关系")

func _custom() -> void:
	var d: Dictionary = draft.data
	for field in ["training","upright","kneel"]: d.erase(field)
	d.weights.fill(1.0)
	_rebuild()

func _include(list: Array, i: int, yes: bool) -> void:
	list.erase(i)
	if yes: list.append(i)

func _relations(d: Dictionary, holder: Control) -> void:
	var bar := _row(holder)
	_fill(_label(bar,"空间关系 · 全部满足",GOLD))
	_button(bar,"＋ 关系",func():
		if d.relations.size()<16:
			d.relations.append({"a":0,"op":"above","b":8,"gap":52})
			_rebuild())
	for r in d.relations:
		var row := _row(holder)
		_choice(row,Catalog.JOINTS,r.a,func(v): r.a=v)
		_choice(row,Score.OPS.values(),Score.OPS.keys().find(r.op),func(v): r.op=Score.OPS.keys()[v])
		_choice(row,Catalog.JOINTS,r.b,func(v): r.b=v)
		_number(row,r.gap,1024,1,func(v): r.gap=v)
		_button(row,"删",func():
			d.relations.erase(r)
			_rebuild())

# 仅在编辑器采集时推断，保存普通权重，回放、联机均不依赖初始站姿。
func _focus_weights(d: Dictionary) -> void:
	var pose := Catalog.unpack(d.points)
	for i in pose.size():
		var change := Score.joint_error(pose,_neutral,i)
		d.weights[i] = 1.0 + roundf(change*change*12.0)

func _focus_mode(enabled: bool) -> void:
	_auto_weight = enabled
	if enabled: _focus_weights(draft.data)
	_rebuild()

func _joints(d: Dictionary, holder: Control) -> void:
	var training := d.has("training")
	_label(holder,"着地要求" if training else "关节评分与着地要求",GOLD)
	if not training:
		if not d.has("upright") and not d.has("kneel"):
			_flag(holder,"采集时自动突出动作重点",_auto_weight,_focus_mode)
			_auto_toggle=holder.get_child(-1)
			if _auto_weight:
				var names := PackedStringArray()
				for i in d.weights.size():
					if d.weights[i]>1.0: names.append(Catalog.JOINTS[i])
				var summary := _label(holder,"接近站姿 · 全身评分" if names.is_empty() else "重点："+"、".join(names),JADE)
				_auto_summary=summary
				summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var bar := _row(holder)
		for label in ["全身","腿不计分","只判条件"]:
			_button(bar,label,func():
				_auto_weight = false
				d.weights.fill(0.0 if label=="只判条件" else 1.0)
				if label=="腿不计分":
					for i in [2,3,4,5,13,14]: d.weights[i]=0.0
				_rebuild())
		_label(holder,"权重为 0 不计姿势分，着地要求仍须满足。",PAPER).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var header:=_row(holder)
	_label(header,"部位",GOLD).custom_minimum_size.x=86
	if not training: _label(header,"权重",GOLD).custom_minimum_size.x=108
	_label(header,"着地要求",GOLD)
	for i in Catalog.JOINTS.size():
		if training and i not in Catalog.CONTACTS: continue
		var row := _row(holder)
		_label(row,Catalog.JOINTS[i]).custom_minimum_size.x = 86
		if not training: _number(row,d.weights[i],100,0.1,func(v):
			d.weights[i]=v
			if _auto_weight: _focus_mode(false)
			elif stage.marked_joint==i: _show_joint())
		if not training: _weight_boxes[i]=row.get_child(-1)
		if i in Catalog.CONTACTS:
			var sel := 1 if i in d.required else (0 if i in d.allowed else 2)
			var contact:=_choice(row,["不限","须着地","须离地"],sel,func(v):
				_include(d.required,i,v==1)
				_include(d.allowed,i,v!=2)
				if stage.marked_joint==i and not _quick_contacts.is_empty(): _quick_contacts[v].button_pressed=true
				_describe_feet(d))
			_contacts[i]=contact
			_fill(contact)

func _pick_joint(i:int) -> void:
	if _bad!="" or stage.face_mode or draft.is_empty() or draft.data.has("event"): return
	stage.marked_joint=i
	_show_joint()
	scroll.scroll_vertical=0

func _show_joint() -> void:
	_quick_contacts.clear()
	_quick_feet=null
	for child in quick.get_children():
		quick.remove_child(child)
		child.queue_free()
	var i:=stage.marked_joint
	quick.visible=i>=0
	if i<0: return
	var d:Dictionary=draft.data
	var head:=_row(quick)
	var picker:=_choice(head,Catalog.JOINTS,i,_pick_joint)
	_fill(picker)
	picker.add_theme_color_override("font_color",GOLD)
	_button(head,"完成",func():
		stage.marked_joint=-1
		_show_joint())
	if not d.has("training"):
		var row:=_row(quick)
		_label(row,"评分权重",GOLD)
		_number(row,d.weights[i],100,0.1,func(v):
			d.weights[i]=v
			_auto_weight=false
			if is_instance_valid(_auto_toggle): _auto_toggle.set_pressed_no_signal(false)
			_weight_boxes[i].set_value_no_signal(v)
			if is_instance_valid(_auto_summary): _auto_summary.hide())
		var spin:=row.get_child(-1) as SpinBox
		_fill(spin)
		_button(row,"不计分" if spin.value>0 else "计分",func(): spin.value=0.0 if spin.value>0 else 1.0)
		var toggle:=row.get_child(-1) as Button
		spin.value_changed.connect(func(v): toggle.text="不计分" if v>0 else "计分")
	else: _label(quick,"训练动作沿用原有评分",PAPER)
	if i in Catalog.CONTACTS:
		var options:=_row(quick)
		var group:=ButtonGroup.new()
		for j in 3:
			var button:=_button(options,["不限","须着地","须离地"][j],func():
				_contacts[i].select(j)
				_contacts[i].item_selected.emit(j))
			button.toggle_mode=true
			button.button_group=group
			_quick_contacts.append(button)
			button.button_pressed=_contacts[i].selected==j
			_fill(button)
			var color:Color=[GOLD,JADE,StudioSkin.ROSE][j]
			for state in ["pressed","hover_pressed"]:
				button.add_theme_stylebox_override(state,StudioSkin.plate(color,INK,6,2))
				button.add_theme_color_override("font_"+state+"_color",INK)
		if i in [2,3]:
			_quick_feet=_label(quick,_foot_note.text,JADE)
			_quick_feet.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	quick.add_child(HSeparator.new())

func _describe_feet(d:Dictionary) -> void:
	var right:="着地" if 2 in d.required else ("不限" if 2 in d.allowed else "离地")
	var left:="着地" if 3 in d.required else ("不限" if 3 in d.allowed else "离地")
	var text:="右脚%s，左脚%s"%[right,left]
	if right==left: text="双脚"+right
	elif d.mirror and right!="不限" and left!="不限": text="一脚着地，另一脚离地，左右均可"
	elif d.mirror: text+="，也可左右对调"
	_foot_note.text=text+"。\n"+("镜像时，整套动作一起左右对调。" if d.mirror else "按演员自身的左右判定。")

	if is_instance_valid(_quick_feet): _quick_feet.text=_foot_note.text

func _physics_process(dt: float) -> void:
	if not is_visible_in_tree() or draft.is_empty(): return
	save.disabled = _bad!="" or title.text.strip_edges()=="" or Score.validate(draft.kind,draft.data)!=""
	if not _has_target or _bad!="": return
	var result := Score.evaluate(draft,stage.body)
	var valid: bool = result.matched and stage.mirror.selected<0
	if not valid or result.flip!=_flip: held = 0
	_flip = result.flip
	if valid: held = minf(result.seconds,held+dt)
	meter.value = 100*held/result.seconds if result.seconds>0 else (100 if valid else 0)
	var reason: String = result.reason
	if draft.data.has("event"):
		_completed = 1.0 if valid else maxf(0,_completed-dt)
	if valid: reason = "达标" if held+0.000001>=result.seconds else "保持 %.2f / %.2f 秒" % [held,result.seconds]
	elif stage.mirror.selected>=0: reason = "松手检查表情"
	if _completed>0:
		verdict.text = "100 分    已完成"
		return
	if valid and result.flip: reason="镜像 · "+reason
	verdict.text = "%.1f 分    %s" % [result.score,reason]
	verdict.add_theme_color_override("font_color",JADE if valid else PAPER)
	if not valid: _score_ready = true
	if _score_ready and valid and held>=result.seconds:
		_sound.cue("chime",1.0,-5.0)
		_score_ready = false
