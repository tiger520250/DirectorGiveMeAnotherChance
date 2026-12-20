@tool
extends RefCounted
const WorkshopSkin=preload("res://workshop/ui/workshop_skin.gd")
## 同一组控件切换可见性，保留当前焦点、滚动位置、选中事件和撤销记录。
var panes:Array[Control]=[]
var buttons:Array[Button]=[]
var strip:HBoxContainer
var selected:=1
var compact:=false
var wide:=false
var folded:=false
var inspector_open:=false
var paired_outline:=false
var pending_focus:=false
var owner_view:Control
var toolbars:Array[ScrollContainer]=[]
var views:HBoxContainer
var joined:=false

func tools(parent:Control,top_level:=true) -> HBoxContainer:
	var viewport:=ScrollContainer.new()
	viewport.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	viewport.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	viewport.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	viewport.follow_focus=true
	parent.add_child(viewport)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	viewport.add_child(row)
	if top_level: toolbars.append(viewport)
	return row

func install(desk:Control, left:Control, center:Control, right:Control, tabs:HBoxContainer) -> void:
	views=tabs
	owner_view=desk
	panes.assign([left,center,right])
	strip=HBoxContainer.new()
	desk.add_child(strip)
	desk.move_child(strip,toolbars.back().get_index()+1)
	for i in 3:
		var tab:=Button.new()
		tab.text=["目录与素材","工作台","编辑"][i]
		tab.custom_minimum_size.y=44
		tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tab.focus_mode=Control.FOCUS_CLICK
		tab.pressed.connect(show_page.bind(i))
		tab.gui_input.connect(func(event):
			if event is InputEventScreenTouch and not event.pressed and not event.canceled and Rect2(Vector2.ZERO,tab.size).has_point(event.position):
				show_page(i))
		strip.add_child(tab)
		buttons.append(tab)
	desk.resized.connect(_resize)
	_resize()

func _resize() -> void:
	var narrow:=owner_view.size.x<1040 or OS.has_feature("mobile")
	owner_view.add_theme_constant_override("separation",2 if narrow else 8)
	if owner_view.get("status") is Label:
		owner_view.status.add_theme_font_size_override("font_size",14 if narrow else 16)
		owner_view.status.add_theme_stylebox_override("normal",WorkshopSkin.plate(Color("0c171d"),WorkshopSkin.EDGE,0 if narrow else 4))
	owner_view.outline_toggle.visible=not narrow and not wide
	strip.visible=narrow
	compact=narrow
	paired_outline=narrow and owner_view.size.x>=820
	# On landscape phones the four page tabs replace the redundant middle button.
	if joined!=paired_outline:
		joined=paired_outline
		var host:Control=strip if joined else panes[1]
		views.reparent(host,false)
		host.move_child(views,1 if joined else 0)
		views.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		views.size_flags_stretch_ratio=4.0 if joined else 1.0
	show_page(selected)
	if compact and selected==1: _request_focus()

func show_page(index:int) -> void:
	if compact and index==1 and selected!=1: _request_focus()
	selected=index
	var side_by_side:=compact and owner_view.size.x>=1160 and index==2
	views.visible=not joined or index==1 or side_by_side
	buttons[1].visible=not joined or not views.visible
	if compact and index==2 and owner_view.layout_view.clean: owner_view._toggle_guides()
	if compact and index==2 and not inspector_open:
		inspector_open=true
		owner_view._inspect(owner_view.panel)
	# Hide the nested split as well: an empty expanding split still reserves space.
	var together:=paired_outline and index==0
	panes[1].get_parent().visible=not compact or index!=0 or together
	panes[0].size_flags_horizontal=Control.SIZE_EXPAND_FILL if compact and index==0 and not together else Control.SIZE_FILL
	panes[2].size_flags_horizontal=Control.SIZE_EXPAND_FILL if compact and not side_by_side else Control.SIZE_FILL
	panes[2].custom_minimum_size.x=clampf(owner_view.size.x*0.32,390,510) if side_by_side else (360 if owner_view.local_library else 315)
	for i in panes.size():
		panes[i].visible=(not compact and (i!=2 or inspector_open) and (i!=0 or not (wide or folded))) or (compact and (i==index or (together and i==2) or (side_by_side and i==1)))
		var skin:=WorkshopSkin.button_style("pressed" if i==index else "normal",i==index,5)
		for state in ["normal","pressed","hover","hover_pressed"]:
			buttons[i].add_theme_stylebox_override(state,skin)
			buttons[i].add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color("fff0bf") if i==index else Color("dfd7e4"))

func _request_focus() -> void:
	if pending_focus: return
	pending_focus=true
	owner_view.get_tree().process_frame.connect(_reveal,CONNECT_ONE_SHOT)

func _reveal() -> void:
	pending_focus=false
	if not is_instance_valid(owner_view) or not compact or selected!=1: return
	var graph=owner_view.graph
	if not graph.is_visible_in_tree() or graph.cards.is_empty(): return
	var id:String=owner_view.key
	if not graph.cards.has(id): id=graph.cards.keys()[0]
	var card:GraphNode=graph.cards[id]
	var at:Vector2=card.position_offset*graph.zoom-graph.scroll_offset
	var safe:=Rect2(12,56,graph.size.x-24,graph.size.y-70)
	if not safe.has_point(at) or not safe.has_point(at+Vector2(minf(165,card.size.x*graph.zoom),30)):
		graph.scroll_offset=card.position_offset*graph.zoom-Vector2(maxf(18,(graph.size.x-card.size.x*graph.zoom)*0.5),maxf(60,(graph.size.y-card.size.y*graph.zoom)*0.5))
