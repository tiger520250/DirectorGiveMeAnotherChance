@tool
extends GraphEdit
const WorkshopSkin=preload("res://workshop/ui/workshop_skin.gd")
## GraphEdit node names are local; story links always use IDs, never text or row indices.
const Ticket = preload("res://workshop/ui/ticket_print.gd")
const PaperTheatre = preload("res://workshop/ui/paper_theatre.gd")
const Card = preload("res://workshop/ui/event_card.gd")
const Art = preload("res://workshop/ui/playbill_art.gd")
signal picked(key: String)
signal path_requested(cue: String, branch: String, field: String)
signal extend_requested(cue: String, branch: String, point: Vector2)
signal dragging_path(active: bool)
var describe: Callable
var locations: Dictionary
var numbers: Dictionary
var scale_button:Button
var overview_button:Button
var _overview:=false
var _old_zoom:=1.0
var _old_scroll:=Vector2.ZERO
var _map_layer:=Control.new()
var _map_pointer:=-2
var _map_tap:=Gesture.new()
var _pressed_wire := {}
var _wire_start := Vector2.ZERO
var _dragging := false
var scenery:=PaperTheatre.new()
var _spark := ""
var _focus_key := ""
var _title_down := ""
var _title_point := Vector2.ZERO
signal edited(draft: Dictionary)
signal copy_selection(ids: Array)
signal paste_here
signal remove_selection(ids: Array)
signal create_at(point: Vector2)
const Gesture=preload("res://workshop/ui/workshop_gesture.gd")
const Schema = preload("res://workshop/core/schema.gd")
const KINDS := {"hand_prop":"持物手势","close_to":"走近演员","support":"伸手扶肩","bag":"挎包特写","door":"入口门","area":"进入区域","auto":"立即", "timeout":"超时", "show_timeout":"全场超时", "action":"动作", "face":"表情", "voice":"说出","aside":"说了别的话","noise":"发出杂声", "hold_prop":"持有","lift_prop":"抬离支撑面", "take_prop":"拿起", "fall":"摔倒", "read":"读过", "detail":"特写", "result":"反馈", "variable":"变量", "each":"分别完成", "all":"全部满足", "any":"满足任一", "not":"不满足", "sequence":"依次完成"}
const EXITS := {"@end":"谢幕", "@return":"返回", "@fail":"失败"}
const GOLD := Color("efc27a")
const JADE := Color("85d8c4")
const ROSE := Color("ff9786")
var book: Dictionary
var act_id := ""
var scene_id := ""
var cards := {}
var targets := {}
var _building := false

func mount(parent:Control) -> void:
	var frame:=Control.new()
	frame.name="StoryStage"
	frame.clip_contents=true
	frame.size_flags_vertical=Control.SIZE_EXPAND_FILL
	frame.custom_minimum_size=Vector2(240,212)
	parent.add_child(frame)
	scenery.name="PaperTheatre"
	frame.add_child(scenery)
	frame.add_child(self)
	frame.add_child(_map_layer)
	_map_layer.hide()
	_map_layer.gui_input.connect(_map_input)
	_map_layer.draw.connect(_draw_map)
	frame.resized.connect(_fit_opening)
	_fit_opening()

func _fit_opening() -> void:
	var area:=PaperTheatre.opening(get_parent_control().size)
	position=area.position
	size=area.size

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(160,120)
	right_disconnects = false
	resized.connect(_resize_graph)
	add_theme_color_override("activity",WorkshopSkin.AMBER)
	clip_contents=true
	visibility_changed.connect(_open_curtain)
	connection_to_empty.connect(_extend)
	connection_drag_started.connect(_begin_drag)
	connection_drag_ended.connect(_end_drag)
	gui_input.connect(_wire_input)
	snapping_distance = 16
	WorkshopSkin.graph(self)
	add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	show_grid = false
	show_grid_buttons=false
	show_minimap_button=false
	show_arrange_button=false
	show_zoom_buttons=false
	zoom_min=0.04
	_print_tools()
	minimap_enabled = false
	connection_request.connect(_connect_route)
	disconnection_request.connect(_disconnect_route)
	end_node_move.connect(_store_positions)
	node_selected.connect(func(node):
		if not _building and targets.has(node.name):
			_focus_key = targets[node.name]
			node.flash()
			picked.emit(_focus_key))
	copy_nodes_request.connect(func(): copy_selection.emit(selected_ids()))
	paste_nodes_request.connect(func(): paste_here.emit())
	delete_nodes_request.connect(func(_nodes): remove_selection.emit(selected_ids()))

# 保留 GraphEdit 的滚轮、捏合和布局算法，工具条只替换按钮外观与文案。
func _print_tools() -> void:
	var strip:=get_menu_hbox()
	strip.add_theme_constant_override("separation",1)
	_tool(strip,"−","缩小",func(): zoom=maxf(zoom_min,zoom/zoom_step))
	scale_button=_tool(strip,"100%","还原大小",func(): zoom=1.0)
	scale_button.custom_minimum_size.x=68
	draw.connect(_sync_zoom)
	_tool(strip,"+","放大",func(): zoom=minf(zoom_max,zoom*zoom_step))
	overview_button=_tool(strip,"全览","查看本场全部段落，再点返回原视野",_toggle_overview)
	_tool(strip,"整理","自动排列剧情",arrange_nodes)

func _toggle_overview() -> void:
	if cards.is_empty() or _dragging: return
	if _overview:
		dismiss_overview()
		return
	_old_zoom=zoom
	_old_scroll=scroll_offset
	_overview=true
	overview_button.text="返回"
	_fit_overview()

func _fit_overview() -> void:
	if not _overview or cards.is_empty(): return
	var bounds:=Rect2()
	for card in cards.values():
		var rect:=Rect2(card.position_offset,card.size.max(card.get_combined_minimum_size()))
		bounds=bounds.merge(rect) if bounds.has_area() else rect
	bounds=bounds.grow(36)
	var room:=size-Vector2(28,80)
	zoom=clampf(minf(room.x/bounds.size.x,room.y/bounds.size.y),zoom_min,1.0)
	scroll_offset=bounds.get_center()*zoom-Vector2(size.x*0.5,(size.y+44)*0.5)
	_map_layer.position=position+Vector2(0,52)
	_map_layer.size=Vector2(size.x,maxf(0,size.y-52))
	_map_layer.show()
	_map_layer.queue_redraw()

func dismiss_overview() -> bool:
	if not _overview: return false
	_overview=false
	_map_layer.hide()
	_map_pointer=-2
	overview_button.text="全览"
	zoom=_old_zoom
	scroll_offset=_old_scroll
	return true

func _map_rect(card:GraphNode) -> Rect2:
	return Rect2(card.position_offset*zoom-scroll_offset-Vector2(0,52),card.size*zoom)

func _draw_map() -> void:
	if not _overview or zoom>=0.55: return
	var font:=get_theme_default_font()
	for card in cards.values():
		var box:=_map_rect(card)
		var px:=clampi(floori(minf(box.size.x*0.38,box.size.y*0.68)),9,24)
		_map_layer.draw_rect(box,Ticket.CREAM)
		_map_layer.draw_rect(box.grow(-2),Ticket.SEAL if card.selected else Ticket.SEA)
		var base:=box.get_center().y+(font.get_ascent(px)-font.get_descent(px))*0.5
		_map_layer.draw_string(font,Vector2(box.position.x,base).round(),"%02d"%card.number,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,px,Ticket.CREAM)

func _map_hit(at:Vector2,touch:bool) -> String:
	var best:=""
	var distance:=INF
	for id in cards:
		var box:=_map_rect(cards[id])
		if box.has_point(at): return id
		if not touch: continue
		# Expand small targets without stealing direct hits on adjacent cards.
		var reach:=box.size.max(Vector2(52,52))*0.5
		if not Rect2(box.get_center()-reach,reach*2).has_point(at): continue
		var gap:=at.distance_squared_to(at.clamp(box.position,box.end))
		if gap<distance:
			distance=gap
			best=id
	return best

func _map_input(event:InputEvent) -> void:
	if event.device==InputEvent.DEVICE_ID_EMULATION: return
	var touch:=event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not event is InputEventMouse: return
	var pointer:int=event.index if touch else -1
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		if pointer==_map_pointer: _map_tap.crossed(event.position)
		elif not touch:
			var hover:=_map_hit(event.position,false)
			_map_layer.tooltip_text=cards[hover].title if hover!="" else ""
		return
	if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT: return
	if event.pressed:
		if _map_pointer!=-2: return
		_map_pointer=pointer
		_map_tap.begin(event.position,true)
		return
	if pointer!=_map_pointer: return
	_map_pointer=-2
	if event.canceled or _map_tap.crossed(event.position): return
	var id:=_map_hit(_map_tap.origin,touch)
	if id!="":
		_read_card(id)
		picked.emit(id)

func _read_card(id:String) -> void:
	if not _overview or not cards.has(id): return
	dismiss_overview()
	zoom=maxf(zoom,0.85)
	focus_event(id)

func _sync_zoom() -> void:
	var caption:="%d%%"%roundi(zoom*100)
	if scale_button.text!=caption: scale_button.text=caption

func _tool(strip:HBoxContainer,caption:String,hint:String,action:Callable) -> Button:
	var b:=Button.new()
	b.text=caption
	b.tooltip_text=hint
	b.custom_minimum_size=Vector2(60,48) if OS.has_feature("mobile") else Vector2(42,40)
	b.add_theme_font_size_override("font_size",16)
	Ticket.choice(b,false)
	Art.bind_button(b)
	if caption!="全览": b.pressed.connect(dismiss_overview)
	b.pressed.connect(action)
	strip.add_child(b)
	return b

func _open_curtain() -> void:
	if not is_visible_in_tree():
		_finger=-1
		_block_mouse=false
		dismiss_overview()
	if not is_visible_in_tree() or Engine.is_editor_hint(): return
	for card in cards.values():
		card.arrive()

func _card_input(ev: InputEvent, id: String) -> void:
	# GraphEdit only fires node_selected on a change, not on a second title tap.
	if not ev is InputEventMouseButton or ev.button_index!=MOUSE_BUTTON_LEFT or not cards.has(id): return
	if ev.pressed:
		_title_down = id if cards[id].selected and ev.position.y < 42 else ""
		_title_point = ev.global_position
	elif _title_down==id:
		_title_down = ""
		if ev.global_position.distance_to(_title_point)<=Gesture.TOUCH_DISTANCE: picked.emit(id)

# GraphEdit 传入已缩放的画布坐标。绘制、拖动和命中共用这条折线。
func _get_connection_line(from_position:Vector2,to_position:Vector2) -> PackedVector2Array:
	var a:=from_position/zoom
	var b:=to_position/zoom
	var gap:=b.x-a.x
	if gap>0 and gap<165 and absf(a.y-b.y)<300:
		return _bend([a,Vector2((a.x+b.x)*0.5,a.y),Vector2((a.x+b.x)*0.5,b.y),b])
	var exit_x:=a.x+23.0
	var enter_x:=b.x-23.0
	var lo:=minf(exit_x,enter_x)
	var hi:=maxf(exit_x,enter_x)
	var blocks:Array[Rect2]=[]
	for card in cards.values():
		var box:=Rect2(card.position_offset,card.size)
		if box.end.x<lo-8 or box.position.x>hi+8: continue
		blocks.append(box.grow(8))
	# 从两端的中线向上下寻找最近的水平空隙，合流分支错开。
	var middle:=(a.y+b.y)*0.5
	var above:=middle
	var below:=middle
	var lane:=clampf(floorf(absf(gap)/360.0)*6.0,0.0,12.0)
	for pass_index in blocks.size()+1:
		var moved:=false
		for box in blocks:
			if above>box.position.y and above<box.end.y:
				above=box.position.y-lane
				moved=true
			if below>box.position.y and below<box.end.y:
				below=box.end.y+lane
				moved=true
		if not moved: break
	var y:=above if middle-above<below-middle else below
	return _bend([a,Vector2(exit_x,a.y),Vector2(exit_x,y),Vector2(enter_x,y),Vector2(enter_x,b.y),b])

func _bend(points:Array) -> PackedVector2Array:
	var path:=PackedVector2Array([points.front()*zoom])
	for i in range(1,points.size()-1):
		var at:Vector2=points[i]
		var left:Vector2=points[i-1]-at
		var right:Vector2=points[i+1]-at
		var radius:=minf(13.0,minf(left.length(),right.length())*0.45)
		if radius<0.5: continue
		var start:=at+left.normalized()*radius
		var end:=at+right.normalized()*radius
		for step in 5:
			var t:=step*0.25
			path.append(start.lerp(at,t).lerp(at.lerp(end,t),t)*zoom)
	path.append(points.back()*zoom)
	return path

# Android sends the emulated left button before the touch. Keep it out of
# GraphEdit's box selection on blank paper; cards and ports remain native.
var _finger:=-1
var _pan:=Gesture.new()
var _pan_scroll:=Vector2.ZERO
var _touch_wire:={}
var _block_mouse:=false

# 素材窗口盖住剧情图时，不能在 GUI 分发前截走触摸。
func suspend_gestures(active:bool) -> void:
	_finger=-1
	_touch_wire={}
	_block_mouse=false
	_pressed_wire={}
	set_process_input(not active)

func _canvas_background(at:Vector2) -> bool:
	if _overview or _dragging or not Rect2(Vector2.ZERO,size-Vector2(16,16)).has_point(at): return false
	if get_menu_hbox().get_global_rect().grow(6).has_point(get_global_transform()*at): return false
	return Gesture.on_empty_canvas(self,at,cards.values())

func _input(ev:InputEvent) -> void:
	if not is_visible_in_tree() or Engine.is_editor_hint(): return
	if ev is InputEventMouse and ev.device==InputEvent.DEVICE_ID_EMULATION:
		if ev is InputEventMouseButton:
			if ev.button_index!=MOUSE_BUTTON_LEFT: return
			if ev.pressed: _block_mouse=_canvas_background(make_input_local(ev).position)
		if _block_mouse:
			get_viewport().set_input_as_handled()
			if ev is InputEventMouseButton and not ev.pressed: _block_mouse=false
		return
	if not ev is InputEventScreenTouch and not ev is InputEventScreenDrag: return
	if ev.device==InputEvent.DEVICE_ID_EMULATION: return
	var at:Vector2=make_input_local(ev).position
	if ev is InputEventScreenTouch and ev.pressed:
		if _finger!=-1 or not _canvas_background(at): return
		_finger=ev.index
		_pan.begin(at,true)
		_pan_scroll=scroll_offset
		_touch_wire=get_closest_connection_at_point(at,16.0)
	if ev.index!=_finger: return
	get_viewport().set_input_as_handled()
	if ev is InputEventScreenDrag:
		if _pan.crossed(at): scroll_offset=_pan_scroll+_pan.origin-at
	elif not ev.pressed:
		_finger=-1
		if not ev.canceled and not _pan.crossed(at) and not _touch_wire.is_empty():
			_edit_wire(_touch_wire)
		_touch_wire={}

func _wire_input(ev: InputEvent) -> void:
	if not ev is InputEventMouseButton or ev.button_index!=MOUSE_BUTTON_LEFT: return
	if ev.pressed:
		_pressed_wire = {}
		if _dragging or not Gesture.on_empty_canvas(self,ev.position,cards.values()): return
		var wire := get_closest_connection_at_point(ev.position,11.0)
		if not wire.is_empty():
			_pressed_wire = wire
			_wire_start = ev.position
			accept_event()
		elif ev.double_click: create_at.emit((ev.position+scroll_offset)/zoom)
	elif not _pressed_wire.is_empty():
		var wire := _pressed_wire
		_pressed_wire = {}
		if _dragging or ev.position.distance_to(_wire_start)>Gesture.TOUCH_DISTANCE: return
		accept_event()
		_edit_wire(wire)

func _edit_wire(wire:Dictionary) -> void:
	var cue:=_outgoing(wire.from_node,wire.from_port)
	if not cue.is_empty(): path_requested.emit(cue.id,cue.routes[wire.from_port].id,"next")

func _outgoing(src: StringName, port: int) -> Dictionary:
	if not targets.has(src): return {}
	var cue := Schema.find(Schema.find(book.acts,act_id).events,targets[src])
	if cue.has("link") or port<0 or port>=cue.get("routes",[]).size(): return {}
	return cue

func _begin_drag(src: StringName, port: int, output: bool) -> void:
	_pressed_wire = {}
	if not output or _outgoing(src,port).is_empty(): return
	_dragging = true
	scenery.look_up=true
	for card in cards.values(): card.highlight(card.name!=src)
	dragging_path.emit(true)

func _end_drag() -> void:
	if not _dragging: return
	_dragging = false
	scenery.look_up=false
	for card in cards.values(): card.highlight(false)
	dragging_path.emit(false)

func _extend(src: StringName, port: int, point: Vector2) -> void:
	var cue := _outgoing(src,port)
	if cue.is_empty() or not Rect2(Vector2.ZERO,size).has_point(point): return
	var drop := (point+scroll_offset)/zoom
	for id in cards:
		var card: GraphNode = cards[id]
		if Rect2(card.position_offset,card.size).has_point(drop):
			if id!=cue.id: _link(src,port,id)
			return
	if not Gesture.on_empty_canvas(self,point,cards.values()): return
	var route: Dictionary = cue.routes[port]
	_spark = route.id
	extend_requested.emit(cue.id,route.id,free_position(drop-Vector2(0,64)))

func _light_wire(level: float, src: StringName, port: int, dest: StringName) -> void:
	if is_node_connected(src,port,dest,0): set_connection_activity(src,port,dest,0,level)

func _celebrate(src: GraphNode, port: int, dest: Card) -> void:
	scenery.cheer()
	dest.flash()
	var dot := Polygon2D.new()
	dot.polygon = PackedVector2Array([Vector2(0,-7),Vector2(3,-2),Vector2(8,0),Vector2(3,2),Vector2(0,7),Vector2(-3,2),Vector2(-8,0),Vector2(-3,-2)])
	dot.antialiased=true
	dot.color=WorkshopSkin.AMBER
	dest.add_child(dot)
	var tween := dest.create_tween().set_parallel()
	tween.tween_method(_trace.bind(src,port,dest,dot),0.0,1.0,0.44).set_trans(Tween.TRANS_SINE)
	tween.tween_method(_light_wire.bind(src.name,port,dest.name),1.0,0.0,0.65)
	tween.chain().tween_callback(dot.queue_free)

func _trace(t:float, src:GraphNode, port:int, dest:GraphNode, dot:Polygon2D) -> void:
	if not is_instance_valid(src) or not src.is_inside_tree() or not dest.is_inside_tree(): return
	var points := get_connection_line((src.position_offset+src.get_output_port_position(port))*zoom,(dest.position_offset+dest.get_input_port_position(0))*zoom)
	if points.size()<2: return
	var length:=0.0
	for i in range(1,points.size()): length+=points[i-1].distance_to(points[i])
	var remaining:=length*t
	for i in range(1,points.size()):
		var span:=points[i-1].distance_to(points[i])
		if remaining<=span or i==points.size()-1:
			dot.position=points[i-1].move_toward(points[i],remaining)/zoom-dest.position_offset
			break
		remaining-=span
	dot.modulate.a=sin(t*PI)

func selected_ids() -> Array:
	var result := []
	for key in cards:
		if cards[key].selected: result.append(key)
	return result

# 新事件优先沿剧情方向放到当前卡片右侧。只读已有位置，不能重排手工布置。
func next_card_position(anchor:String) -> Vector2:
	var origin:=(scroll_offset+Vector2(52,60))/zoom
	var source:GraphNode=cards.get(anchor)
	if not source and not cards.is_empty(): source=cards.values().back()
	if source:
		var box:=Rect2(source.position_offset,source.size.max(source.get_combined_minimum_size()))
		if (box.size.x+Card.WIDTH+88)*zoom<=size.x-52:
			origin=Vector2(box.end.x+88,box.position.y)
		else:
			origin=Vector2(box.position.x,box.end.y+58)
	return free_position(origin)

func free_position(origin: Vector2) -> Vector2:
	var occupied:Array[Rect2]=[]
	for card in cards.values():
		occupied.append(Rect2(card.position_offset,card.size.max(card.get_combined_minimum_size())).grow(18))
	var slot:=Rect2(origin,Vector2(Card.WIDTH,162))
	occupied.sort_custom(func(a,b): return a.position.y<b.position.y)
	for rect in occupied:
		if rect.intersects(slot): slot.position.y=rect.end.y+24
	return slot.position

func mark_event(key: String) -> void:
	if not cards.has(key): return
	_focus_key = key
	_building = true
	set_selected(cards[key])
	_building = false
	cards[key].flash()

func reveal_event(key: String) -> void:
	if not cards.has(key): return
	var card: GraphNode = cards[key]
	var box := Rect2(card.position_offset*zoom-scroll_offset,card.size.max(card.get_combined_minimum_size())*zoom)
	if Rect2(Vector2(16,56),size-Vector2(32,72)).encloses(box): mark_event(key)
	else: focus_event(key)

func focus_event(key: String) -> void:
	mark_event(key)
	frame_event(key)

func _resize_graph() -> void:
	if _overview:
		_fit_overview.call_deferred()
		return
	if is_visible_in_tree() and cards.has(_focus_key) and not _dragging:
		frame_event.call_deferred(_focus_key)

func frame_event(key: String) -> void:
	dismiss_overview()
	if not cards.has(key): return
	_focus_key = key
	var card: GraphNode = cards[key]
	# Leave the right side of the canvas free for the selected card's outgoing paths.
	var focus_size := card.size.max(card.get_combined_minimum_size())
	var target := (card.position_offset+focus_size*0.5)*zoom - Vector2(maxf(size.x*0.33,minf(size.x*0.5,focus_size.x*zoom*0.5+20)),size.y*0.41)
	var bounds := Rect2(card.position_offset,focus_size)
	for current in cards.values():
		bounds = bounds.merge(Rect2(current.position_offset,current.size.max(current.get_combined_minimum_size())))
	if bounds.size.x*zoom<size.x-36: target.x = bounds.get_center().x*zoom-size.x*0.5
	else:
		# Keep the first and last cards inside the opening without wasting a third of it.
		var margin:=64.0 if size.x<1050 else 28.0
		target.x=clampf(target.x,bounds.position.x*zoom-margin,bounds.end.x*zoom-size.x+margin)
	if bounds.size.y*zoom<size.y-76: target.y = bounds.get_center().y*zoom-(size.y+42)*0.5
	target.y=minf(target.y,card.position_offset.y*zoom-56.0)
	scroll_offset = target

func _label(card: GraphNode, text: String, tint: Color) -> Label:
	var line := Label.new()
	line.text = text
	line.tooltip_text = text
	line.custom_minimum_size = Vector2(210,30)
	line.add_theme_font_size_override("font_size",16)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_theme_color_override("font_color",tint)
	card.add_child(line)
	return line

func _caption(c: Dictionary, act: Dictionary, cue:Dictionary={}) -> String:
	var what: String = KINDS.get(c.kind,c.kind)
	if c.kind=="result": what={"success":"交接或走位完成","interrupted":"任务被打断","busy":"演员正忙","unavailable":"目标不可用"}.get(c.get("value","success"),"任务结果")
	var ref := str(c.get("ref",c.get("key","")))
	if c.kind=="variable":
		var symbol:String={"==":"=","!=":"≠",">=":"≥","<=":"≤"}.get(c.get("op","=="),c.get("op","="))
		var value:String=preload("res://workshop/core/local_trial.gd").display(c.get("value",true))
		return preload("res://workshop/core/local_trial.gd").variable_label(book,ref,cue)+" "+symbol+" "+value
	if ref != "":
		var asset := Schema.find(book.assets,ref)
		if asset.is_empty(): asset = Schema.find(act.opening.props,ref)
		if asset.is_empty() and c.kind in ["door","area"]:
			asset=Schema.find(act.opening.get("doors" if c.kind=="door" else "areas",[]),ref)
		what += " · "+str(asset.get("name",asset.get("kind","缺少素材")))
		if c.kind=="detail":
			var prop := preload("res://props/core/prop_registry.gd").lookup(asset.get("kind",""))
			if prop and not prop.alternatives.is_empty(): what+=" · "+str(c.get("game",prop.action_label))
	var actor := Schema.find(book.roles,str(c.get("role","")))
	return what if actor.is_empty() else actor.name+"  ·  "+what

var checks: Dictionary={}

func show_scene(data: Dictionary, part_id: String, scene: String, chosen: Array) -> void:
	_building = true
	var switched := act_id != part_id or scene_id != scene
	if _overview: dismiss_overview()
	var previous := cards.duplicate()
	_pressed_wire = {}
	book = data
	act_id = part_id
	scene_id = scene
	clear_connections()
	for card in cards.values():
		remove_child(card)
		card.queue_free()
	cards.clear()
	targets.clear()
	var act := Schema.find(book.acts,act_id)
	for cue in act.events:
		if cue.scene != scene_id: continue
		var card := Card.new()
		card.number = numbers.get(cue.id,cards.size()+1)
		card.name = "Cue%d" % cards.size()
		card.title = "%02d  %s"%[card.number,cue.name if cue.name!="" else "未命名段落"]
		card.get_titlebar_hbox().tooltip_text=card.title
		card.position_offset = Vector2(cue.pos[0],cue.pos[1])
		Ticket.card(card,act.entry==cue.id,cue.has("link"))
		card.custom_minimum_size.x = Card.WIDTH
		card.add_theme_font_size_override("title_font_size",18)
		add_child(card)
		cards[cue.id] = card
		targets[card.name] = cue.id
		card.selected = chosen.has(cue.id)
		card.gui_input.connect(_card_input.bind(cue.id))
		var sub:="关联 · " if cue.has("link") else ("开幕 · " if act.entry==cue.id else "")
		if cue.seconds>0: sub+=String.num(cue.seconds,1).trim_suffix(".0")+" 秒   "
		var fallback := "%d 项演出指令" % cue.effects.size() if cue.effects.size()>0 else "点击标题编辑段落"
		_label(card,sub + (cue.prompt if cue.prompt != "" else fallback),Ticket.SEAL)
		card.set_slot(0,true,0,JADE,false,0,JADE)
		if is_visible_in_tree() and (switched or cue.id not in previous): card.arrive()
		for i in cue.routes.size():
			var branch: Dictionary = cue.routes[i]
			var col := ROSE if branch.to=="@fail" or branch.when.kind in ["timeout","show_timeout"] else JADE
			var text: String = describe.call(branch.when,act,cue) if describe.is_valid() else _caption(branch.when,act,cue)
			var prefix: String = {"parallel":"同时 · ","insert":"插入 · "}.get(branch.mode,"")
			var target: String = EXITS.get(branch.to,locations.get(branch.to,""))
			if numbers.has(branch.to): target="%02d  %s"%[numbers[branch.to],target]
			if target=="":
				col = GOLD
				target = "选择下一段" if branch.to=="" else "目标已移除"
			elif not branch.get("winners",[]).is_empty(): target+=" · %d 人胜出"%branch.winners.size()
			if not checks.is_empty():
				if checks.natural.has(branch.id): text="✓  "+text
				elif checks.assisted.has(branch.id): text="辅助 · "+text
				else: text="未试 · "+text
			card.add_path(i+1,text,"→  "+prefix+target,col,cue.has("link"),
				path_requested.emit.bind(cue.id,branch.id,"condition"),path_requested.emit.bind(cue.id,branch.id,"next"))
		if not cue.has("link"): card.add_footer(cue.routes.is_empty(),path_requested.emit.bind(cue.id,"","verb"))
	for cue in act.events:
		if not cards.has(cue.id): continue
		for i in cue.routes.size():
			var dest: String = cue.routes[i].to
			if cards.has(dest):
				connect_node(cards[cue.id].name,i,cards[dest].name,0)
				if cue.routes[i].id==_spark: _celebrate(cards[cue.id],i,cards[dest])
	_spark = ""
	if switched:
		scroll_offset = Vector2.ZERO
		if not cards.is_empty():
			_focus_key = chosen[0] if not chosen.is_empty() and cards.has(chosen[0]) else cards.keys()[0]
			if is_visible_in_tree(): frame_event.call_deferred(_focus_key)
	_building = false

func _store_positions() -> void:
	var draft := book.duplicate(true)
	var act := Schema.find(draft.acts,act_id)
	for cue in act.events:
		if cards.has(cue.id):
			var point: Vector2 = cards[cue.id].position_offset
			cue.pos = [point.x,point.y]
	if draft != book:
		book = draft
		edited.emit(draft)

func _connect_route(src: StringName, port: int, dest: StringName, _input: int) -> void:
	if targets.has(dest): _link(src,port,targets[dest])

func _disconnect_route(src: StringName, port: int, _dest: StringName, _input: int) -> void:
	_link(src,port,"")

func _link(src: StringName, port: int, destination: String) -> void:
	if not targets.has(src): return
	var draft := book.duplicate(true)
	var part := Schema.find(draft.acts,act_id)
	var cue := Schema.find(part.events,targets[src])
	if cue.has("link") or port < 0 or port >= cue.routes.size(): return
	var prev: String = cue.routes[port].to
	if prev == destination: return
	if cards.has(prev): disconnect_node(src,port,cards[prev].name,0)
	_spark = cue.routes[port].id
	cue.routes[port].to = destination
	if destination!="@end": cue.routes[port].erase("winners")
	if cards.has(destination): connect_node(src,port,cards[destination].name,0)
	book = draft
	edited.emit(draft)
