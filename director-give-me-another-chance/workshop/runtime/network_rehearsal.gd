extends RefCounted
## Read-only: no pause/force/possession controls and no remote debug traffic.
const Schema=preload("res://workshop/core/schema.gd")
const History=preload("res://workshop/core/trial_history.gd")
var view:PanelContainer
var info:Label
var next_refresh:=0.0
var original:Dictionary
var recorded:=false

func attach(house,book:Dictionary,host:bool) -> void:
	var back=house.toolbar.get_child(0)
	back.text="‹ 退出试演"
	if not host: return
	original=book.duplicate(true)
	view=PanelContainer.new()
	house.gui.add_child(view)
	view.position=Vector2(20,76)
	view.size=Vector2(410,365)
	var card:=StyleBoxFlat.new()
	card.bg_color=Color("251d2af3")
	card.set_corner_radius_all(10)
	card.set_content_margin_all(14)
	view.add_theme_stylebox_override("panel",card)
	var box:=VBoxContainer.new()
	view.add_child(box)
	var row:=HBoxContainer.new()
	box.add_child(row)
	var label:=Label.new()
	label.text="同台试演 · 实时判定"
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color",Color("ffce8c"))
	label.add_theme_font_size_override("font_size",20)
	row.add_child(label)
	house._button(row,"换边",func(): view.position.x=20.0 if view.position.x>25.0 else maxf(20.0,view.get_viewport_rect().size.x-view.size.x-20.0))
	house._button(row,"收起",view.hide)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	info=Label.new()
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("font_size",18)
	info.add_theme_color_override("font_color",Color("f8ebd4"))
	scroll.add_child(info)
	house.play.inspector=view
	view.hide()
	house._button(house.toolbar,"查看判定",func():
		view.visible=not view.visible
		next_refresh=0.0)

func refresh(house,dt:float) -> void:
	if not is_instance_valid(view) or not view.visible: return
	next_refresh-=dt
	if next_refresh>0: return
	next_refresh=0.2
	var run=house.play.runner
	var part:=Schema.find(original.acts,run.act_id)
	var lines:=PackedStringArray()
	lines.append("%s   ·   %.1f 秒"%[part.get("name",""),run.total_elapsed])
	if run.finished: lines.append("已谢幕 · 走过 %d 条分支"%run.coverage.size())
	for frame in run.inspect_frames():
		if frame.routes.is_empty() and frame.event_id=="@rules": continue
		var cue:=Schema.find(part.events,frame.event_id)
		lines.append("\n%s  ·  %.1f 秒%s"%[cue.get("name","剧情规则"),frame.elapsed," · 暂停中" if frame.suspended else ""])
		for row in frame.routes:
			lines.append(house._describe(row.test,"",cue))
	info.text="\n".join(lines)

func store(run) -> Error:
	if recorded or original.is_empty() or run.coverage.is_empty(): return OK
	var data:Dictionary={}
	var err:=History.accumulate(original,{"natural":run.coverage,"assisted":{}},data)
	recorded=err==OK
	return err
