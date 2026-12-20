@tool
extends Control
## Layout shares the stage coordinate system. Only commit after release, not on individual pixels.
const Challenges=preload("res://workshop/core/challenge_gates.gd")
const Beams=preload("res://workshop/core/beams.gd")
const Opening = preload("res://workshop/core/opening.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Ticket=preload("res://workshop/ui/ticket_print.gd")
const Props=preload("res://workshop/ui/prop_print.gd")
const Cast=preload("res://workshop/ui/cast_print.gd")
const Placement=preload("res://workshop/ui/stage_placement.gd")
var apron:=preload("res://workshop/ui/stage_apron.gd").new()
var _stack:=[]
var _extra_boxes:={}
var _titles:={}
var _hover:=""
var _sample:=""
var _drop:=Vector2.ZERO
var _previous:=""
var _priority:=""
const Span=preload("res://workshop/core/stage_span.gd")
var span:=1504.0
var offset_x:=0.0
var shown_act:=""
# 镜头仅用于编辑，视野中心按舞台坐标保存；offset_x 仍是新增物件使用的整屏左沿。
const CENTER:=Vector2(752,423)
const MIN_ZOOM:=0.55
const MAX_ZOOM:=4.0
signal zoom_changed(value:float)
signal zone_resized(id:String,bounds:Rect2)
var clean:=false
var _handles:Dictionary={}
var _grip:=Vector2.ZERO
var _initial:=Rect2()
var _resized:=Rect2()
var _touches:Dictionary={}
var _pinch:=false
var _snap_y:=INF

func cancel_input() -> bool:
	var popup_open:=_overlap.visible
	if popup_open: _overlap.hide()
	if _pointer==-2 and _touches.is_empty(): return popup_open
	_cancel_gesture()
	_touches.clear()
	_pinch=false
	return true

func set_clean(value:bool) -> void:
	cancel_input()
	clean=value
	if value: expanded_map=false
	clear_sample()
	_fit_stage()

# Drag is measured from the original edge, even for a handle inset below the drape.
func _zone_handles(box:Rect2) -> void:
	var center:=box.get_center()
	var top:float=(apron.transform*Vector2(800,139)).y
	for x in [-1,0,1]:
		for y in [-1,0,1]:
			var corner:=Vector2(x,y)
			if corner==Vector2.ZERO: continue
			var at:Vector2=center+box.size*corner*0.5
			if y<0: at.y=maxf(at.y,minf(top,center.y-12))
			if not _on_stage(at): continue
			_handles[corner]=at
			draw_rect(Rect2(at-Vector2(8,8),Vector2(16,16)),Ticket.INK)
			draw_rect(Rect2(at-Vector2(5,5),Vector2(10,10)),Color("ffcd65"))
	if _grip!=Vector2.ZERO:
		var text:="%d × %d"%[roundi(_resized.size.x),roundi(_resized.size.y)]
		var base:=center-Vector2(64,15)
		draw_rect(Rect2(base,Vector2(128,30)),Ticket.SEA)
		draw_string(get_theme_default_font(),base+Vector2(0,21),text,HORIZONTAL_ALIGNMENT_CENTER,128,17,Ticket.CREAM)

func _handle_at(at:Vector2,touch:bool) -> Vector2:
	var radius:=24.0 if touch else 13.0
	var closest:=Vector2.ZERO
	for handle in _handles:
		var distance:=at.distance_to(_handles[handle])
		if distance<radius:
			closest=handle
			radius=distance
	return closest

func _stretch(at:Vector2) -> void:
	var delta:=((at-_gesture.origin)/fit()).round()
	var a:=_initial.position
	var b:=_initial.end
	if _grip.x<0: a.x=clampf(a.x+delta.x,0,b.x-40)
	if _grip.x>0: b.x=clampf(b.x+delta.x,a.x+40,span)
	if _grip.y<0: a.y=clampf(a.y+delta.y,0,b.y-40)
	if _grip.y>0:
		b.y=clampf(b.y+delta.y,a.y+40,688)
		if 688-b.y<8/fit(): b.y=688
	_resized=Rect2(a,b-a)
	queue_redraw()

func _snap(kind:String,at:Vector2) -> Vector2:
	_snap_y=INF
	if Input.is_key_pressed(KEY_SHIFT) or Opening.Registry.lookup(kind).decorative(): return at
	var half:Vector2=Opening.Registry.lookup(kind).size*0.5
	var tolerance:=minf(24,12/fit())
	var bottom:=at.y+half.y
	if absf(bottom-688)<tolerance: _snap_y=688
	for base in opening.props:
		if Opening.Registry.lookup(base.kind).platform<=0 or not Placement.loose(base) or base in _stack or base.id==_drag: continue
		var dim:Vector2=Opening.Registry.lookup(base.kind).size
		var y:float=base.y+dim.y/2-Opening.Registry.lookup(base.kind).platform
		if absf(at.x-base.x)>=dim.x/2 or y<half.y*2: continue
		if absf(bottom-y)<minf(tolerance,absf(bottom-_snap_y)): _snap_y=y
	if is_finite(_snap_y): at.y=_snap_y-half.y
	return at

func _two_fingers(ev:InputEvent) -> bool:
	if ev is InputEventScreenTouch:
		if ev.pressed and not ev.canceled:
			_touches[ev.index]=ev.position
			if _touches.size()==2:
				_cancel_gesture()
				_pinch=true
		else:
			_touches.erase(ev.index)
			if _pinch:
				_pinch=not _touches.is_empty()
				return true
	elif _touches.has(ev.index):
		var last:Vector2=_touches[ev.index]
		_touches[ev.index]=ev.position
		if _pinch and _touches.size()==2:
			var ids:=_touches.keys()
			var other:Vector2=_touches[ids[1] if ids[0]==ev.index else ids[0]]
			var distance:=last.distance_to(other)
			if distance>12:
				zoom_at(ev.position.distance_to(other)/distance,(other+last)*0.5)
				_set_focus(_focus+(last-ev.position)*0.5/fit())
	return _pinch

var zoom_factor:=1.0
var _focus:=CENTER
var _pan_at:=Vector2.ZERO
var _panning:=false
var _seek:=false
var _middle:=false
var _stamps:={}

func _set_focus(at:Vector2) -> void:
	# 只允许在放大后查看舞台高处；镜头下沿最多到原来的台板位置。
	var floor_focus:=688.0-(688.0-CENTER.y)/zoom_factor
	var ceiling_focus:=minf(floor_focus,CENTER.y/zoom_factor)
	_focus=at.clamp(Vector2(0,ceiling_focus),Vector2(span,floor_focus))
	offset_x=clampf(_focus.x-CENTER.x,0.0,span-Span.PAGE)
	_sync_world()
	queue_redraw()

func pan_to(value:float) -> void:
	_set_focus(CENTER+Vector2(clampf(value,0.0,span-Span.PAGE),0))

func reset_view() -> void:
	if _pointer!=-2: return
	zoom_factor=1.0
	pan_to(offset_x)
	zoom_changed.emit(zoom_factor)

func zoom_at(ratio:float,at:=Vector2.INF) -> void:
	if _pointer!=-2 or _sample!="": return
	# 按钮以台板为缩放锚点，滚轮仍以鼠标为锚点。
	if not at.is_finite(): at=apron.transform*Vector2(800,688)
	var point:=(at-origin())/fit()
	zoom_factor=clampf(zoom_factor*ratio,MIN_ZOOM,MAX_ZOOM)
	if absf(zoom_factor-1.0)<0.001: zoom_factor=1.0
	_set_focus(point-(at-_anchor())/fit())
	zoom_changed.emit(zoom_factor)

func center_on(id:String) -> void:
	_priority=id
	if _pointer!=-2 or not _boxes.has(id): return
	var point:Vector2=_boxes[id].get_center()
	if zoom_factor>1: _set_focus(point)
	else:
		pan_to(point.x-CENTER.x)
		# 清单里选中靠近帷幕的物件时，将它移到台口可见区域。
		var box:Rect2=_boxes[id]
		var top:=origin()+box.position*fit()
		var end:=origin()+box.end*fit()
		for corner in [top,end,Vector2(top.x,end.y),Vector2(end.x,top.y)]:
			if not _on_stage(corner):
				var room:=maxf(0,400.0/zoom_factor-box.size.x*0.5)
				_set_focus(Vector2(clampf(_focus.x,point.x-room,point.x+room),CENTER.y))
				break

func reveal(point:Vector2) -> void:
	var at:=origin()+point*fit()
	if not _on_stage(at) or not Rect2(Vector2.ZERO,size).grow(-38).has_point(at): _set_focus(point)

var _map:=Control.new()
const MAP_LEFT:=82.0
var expanded_map:=false
var _hold:=Timer.new()
var _overlap:=PanelContainer.new()
var _layers:=VBoxContainer.new()

signal picked(id: String)
signal moved(id: String, point: Vector2)
var opening: Dictionary
var names := {}
var selected := ""
var _gesture:=preload("res://workshop/ui/workshop_gesture.gd").new()
var _drag := ""
var _shift := Vector2.ZERO
var _boxes := {}
var _pointer := -2
var _start := Vector2.ZERO
var _preview := Vector2.ZERO

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(180,175)
	clip_contents = true
	apron.install(self)
	_map.name="StageMap"
	_map.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_map.draw.connect(_draw_map)
	add_child(_map)
	_hold.one_shot=true
	_hold.wait_time=0.45
	_hold.timeout.connect(_show_overlap)
	add_child(_hold)
	_overlap.hide()
	_overlap.add_theme_stylebox_override("panel",preload("res://workshop/ui/workshop_skin.gd").surface(8))
	add_child(_overlap)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_overlap.add_child(scroll)
	_layers.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(_layers)
	resized.connect(_fit_stage)
	_fit_stage()
	moved.connect(func(_id,_point): apron.cheer())
	mouse_exited.connect(func(): _hover="";tooltip_text="";queue_redraw())

var _cast:={}
var _actors:={}
var shown_scene:Dictionary={}
func show_plan(part: Dictionary, roles: Array, selection: String,scene:Dictionary={},assets:Array=[],preferred:=0) -> void:
	_overlap.hide()
	shown_scene=scene
	opening = part.opening
	var old_span:=span
	span=Span.width(opening)
	apron.set_scene(opening,scene)
	var changed:bool=shown_act!=part.get("id","")
	if changed or span!=old_span:
		cancel_input()
		expanded_map=false
		_fit_stage()
	if changed:
		shown_act=part.get("id","")
		zoom_factor=1.0
		pan_to(0.0)
		zoom_changed.emit(zoom_factor)
	else: _set_focus(_focus)
	_stamps.clear()
	for gate in opening.get("gates",[]):
		_stamps[gate.id]=preload("res://workshop/ui/gate_stamp.gd").new(Schema.find(assets,gate.ref))
	names.clear()
	_cast.clear()
	_actors=Opening._actors(opening)
	if selection!=_priority: _priority=""
	_hover=""
	tooltip_text=""
	mouse_default_cursor_shape=CURSOR_MOVE
	for role in roles:
		names[role.id] = role.name
	for actor in opening.actors:
		var role:=Schema.find(roles,actor.role)
		_cast[actor.role]=Cast.new(actor,assets,1 if role.get("control")=="npc" else preferred)
	selected = selection
	queue_redraw()

func _fit_stage() -> void:
	_overlap.hide()
	var h:=clampf(size.y*0.1,48 if OS.has_feature("mobile") else 40,56)
	if expanded_map: h=clampf(size.y*0.24,72,140)
	if span<=Span.PAGE or clean: h=0
	_map.visible=span>Span.PAGE and not clean
	_map.position=Vector2(0,size.y-h)
	_map.size=Vector2(size.x,h)
	apron.fit_stage(Vector2(size.x,maxf(1,size.y-h)))
	_sync_world()
	queue_redraw()

# 舞台物件、台板与景片使用同一世界坐标，外幕和观众只读容器尺寸。
func _sync_world() -> void:
	var world:=Transform2D(0,Vector2.ONE*fit(),0,origin())
	apron.camera=apron.transform.affine_inverse()*world
	apron.queue_redraw()

func _base() -> float: return apron.scale.x
func fit() -> float: return _base()*zoom_factor
func _anchor() -> Vector2: return apron.transform*Vector2(800,CENTER.y)
func origin() -> Vector2: return _anchor()-_focus*fit()
func _on_map(at:Vector2) -> bool: return _map.visible and _map.get_rect().has_point(at)
func _on_stage(at:Vector2) -> bool:
	var local:=apron.transform.affine_inverse()*at
	if not Rect2(0,0,1600,719).has_point(local): return false
	var frame:Sprite2D=apron.house.get_node("Frame")
	return not frame.is_pixel_opaque(local)

func _marker(id: String, rect: Rect2, title: String) -> void:
	_boxes[id] = rect
	_titles[id]=title

func clear_sample() -> void:
	_sample=""
	_snap_y=INF
	queue_redraw()

func sample_at(kind:String,at:Vector2) -> Vector2:
	var point:=(at-origin())/fit()
	if clean or _pointer!=-2 or not _on_stage(at) or not Rect2(0,0,span,722).has_point(point):
		clear_sample()
		return Vector2.INF
	_sample=kind
	var half:Vector2=Opening.Registry.lookup(kind).size*0.5
	_drop=_snap(kind,point.clamp(half,Vector2(span,688)-half))
	queue_redraw()
	return _drop

func _corners(box:Rect2,active:bool) -> void:
	var r:=box.grow(5)
	var ink:=Color("ffdb70") if active else Color("fff3c3b9")
	var length:=minf(15,minf(r.size.x,r.size.y)*0.32)
	for x in [-1,1]:
		for y in [-1,1]:
			var corner:Vector2=r.get_center()+Vector2(x,y)*r.size*0.5
			var line:=PackedVector2Array([corner-Vector2(length*x,0),corner,corner-Vector2(0,length*y)])
			draw_polyline(line,Color("201921"),5.5,true)
			draw_polyline(line,ink,3.0,true)

# 名签使用画布坐标，不改变演员、道具的拾取范围。
func _clear_tag(tag:Rect2,placed:Array[Rect2]) -> bool:
	for other in placed:
		if other.grow(2).intersects(tag): return false
	var mid:=tag.get_center()
	for x in [tag.position.x,mid.x,tag.end.x]:
		for y in [tag.position.y,mid.y,tag.end.y]:
			if not _on_stage(Vector2(x,y)): return false
	return true

func _nameplates() -> void:
	var ids:=_cast.keys()
	for id in [_hover,selected]:
		if id!="" and _boxes.has(id):
			ids.erase(id)
			ids.push_front(id)
	var placed:Array[Rect2]=[]
	var font:=get_theme_default_font()
	var px:=16 if size.x>=660 else 14
	for id in ids:
		if not _boxes.has(id): continue
		var bounds:Rect2=_boxes[id]
		var box:=Rect2(origin()+bounds.position*fit(),bounds.size*fit())
		if not box.intersects(Rect2(Vector2.ZERO,size)): continue
		var label:String=_titles[id]
		if label.length()>11: label=label.left(10)+"…"
		var w:=maxf(58,font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+24)
		var h:=float(px+12)
		var at:=Vector2(box.get_center().x-w/2,box.position.y-h-10)
		if not Schema.find(opening.get("areas",[]),id).is_empty():
			# 通高判定区的顶边在帷幕后，名称放进可见的框内。
			at.y=maxf(at.y,(apron.transform*Vector2(800,146)).y)
		var tag:=Rect2()
		var base:=Rect2(at.round(),Vector2(w,h))
		for shift in [Vector2.ZERO,Vector2(w*0.45,0),Vector2(-w*0.45,0),Vector2(0,-h-6),Vector2(w*0.65,-h-6),Vector2(-w*0.65,-h-6)]:
			var candidate:=Rect2(base.position+shift,base.size)
			if _clear_tag(candidate.grow(3),placed):
				tag=candidate
				break
		if not tag.has_area(): continue
		placed.append(tag)
		var active:bool=id==selected or id==_drag
		draw_rect(tag.grow(2),Ticket.INK)
		draw_rect(tag,Ticket.SEAL if active else Ticket.SEA)
		draw_rect(tag,Color("ffd47c"),false,1.4)
		var baseline:=tag.get_center().y+(font.get_ascent(px)-font.get_descent(px))*0.5
		draw_string(font,Vector2(tag.position.x,roundf(baseline)),label,HORIZONTAL_ALIGNMENT_CENTER,w,px,Ticket.CREAM)

func _guides() -> void:
	draw_set_transform(Vector2.ZERO)
	if clean: return
	if is_finite(_snap_y) and (_sample!="" or _drag!=""):
		var at:=origin()+(_drop if _sample!="" else _preview)*fit()
		at.y=origin().y+_snap_y*fit()
		draw_line(at-Vector2(86,0),at+Vector2(86,0),Color("94f6ce"),3,true)
	if _sample!="":
		var dim:Vector2=Opening.Registry.lookup(_sample).size
		Props.paint(self,_sample,origin()+_drop*fit(),fit())
		_corners(Rect2(origin()+(_drop-dim/2)*fit(),dim*fit()),true)
		return
	_nameplates()
	for id in [selected,_hover]:
		if not _boxes.has(id): continue
		var r:Rect2=_boxes[id]
		var box:=Rect2(origin()+r.position*fit(),r.size*fit())
		_corners(box,id==selected)
		if id==selected and not Schema.find(opening.get("areas",[]),id).is_empty(): _zone_handles(box)
		if id==_drag and _gesture.moved and r.end.y<687:
			draw_dashed_line(Vector2(box.get_center().x,box.end.y+3),Vector2(box.get_center().x,origin().y+688*fit()),Color("ffd973ad"),1.5,5)
		if id==selected and _hover==selected: break

# Only interrupt a normal tap/drag when at least two actual silhouettes overlap.
func _show_overlap() -> void:
	if _drag=="" or _gesture.moved or _grip!=Vector2.ZERO: return
	var point:=(_gesture.origin-origin())/fit()
	var hits:=[]
	for id in _boxes:
		if _boxes[id].has_point(point) or (_extra_boxes.has(id) and _extra_boxes[id].has_point(point)):
			hits.push_front(id)
	if hits.size()<2: return
	cancel_input()
	# Use the existing canvas rather than opening another window during a touch.
	for child in _layers.get_children():
		_layers.remove_child(child)
		child.queue_free()
	for id in hits:
		var choice:=Button.new()
		choice.text=_titles[id]
		choice.clip_text=true
		choice.custom_minimum_size.y=52
		choice.mouse_filter=MOUSE_FILTER_PASS
		choice.pressed.connect(_choose_layer.bind(id))
		_layers.add_child(choice)
	_overlap.size=Vector2(minf(260,size.x-8),minf(18+56*hits.size(),size.y*0.65))
	_overlap.position=(_gesture.origin+Vector2(20,14)).clamp(Vector2(4,4),size-_overlap.size-Vector2(4,4))
	_overlap.show()
	_layers.get_parent().scroll_vertical=0

func _choose_layer(id:String) -> void:
	_overlap.hide()
	if not _boxes.has(id): return
	selected=id
	_priority=id
	picked.emit(id)
	queue_redraw()

func _hit(point:Vector2,touch:bool) -> String:
	var keys:=_boxes.keys()
	keys.reverse()
	if keys.has(selected) and (_priority==selected or not Schema.find(opening.get("beams",[])+opening.get("gates",[]),selected).is_empty()):
		keys.erase(selected)
		keys.push_front(selected)
	var radius:=clampf((12.0 if touch else 4.0)/fit(),6.0,48.0)
	for margin in [0.0,radius]:
		for id in keys:
			if _boxes[id].grow(margin).has_point(point): return id
			# 台灯是书桌的一部分，不扩大整张桌子的点击区域。
			if _extra_boxes.has(id) and _extra_boxes[id].has_point(point): return id
	return ""

func item_at(item:Dictionary) -> Vector2:
	var point:=Vector2(item.x,item.y)
	if item.id==_drag: return _preview
	if _drag!="" and _stack.has(item): return point+_preview-_start
	var wearer:String=item.get("bag","")
	if _actors.has(wearer):
		var at:float=_preview.x if wearer==_drag else _actors[wearer].x
		return Vector2(at-42,458)
	var grips:=Opening.grips(item)
	if grips.is_empty(): return point
	var center:=Vector2.ZERO
	for grip in grips:
		if not _cast.has(grip.role) or grip.hand not in [0,1]: return point
		var x:float=_preview.x if grip.role==_drag else _actors[grip.role].x
		center+=Vector2(x,0)+_cast[grip.role].points[int(grip.hand)]
	return center/grips.size()

func _draw() -> void:
	_handles.clear()
	_boxes.clear()
	_extra_boxes.clear()
	_titles.clear()
	_map.queue_redraw()
	if opening.is_empty(): return
	draw_set_transform(origin(),0,Vector2.ONE*fit())
	var furniture := []
	var loose := []
	for item in opening.props:
		var data := Opening.Registry.lookup(item.kind)
		if not data: continue
		if data.decorative():
			var point := item_at(item)
			Props.paint(self,item.kind,origin()+point*fit(),fit())
			draw_set_transform(origin(),0,Vector2.ONE*fit())
			_marker(item.id,Rect2(point-data.size/2,data.size),item.name)
		elif data.platform>0:
			furniture.append(item)
		else:
			loose.append(item)
	if not clean:
		for page in range(1,int(span/Span.PAGE)):
			var left:=page*Span.PAGE
			draw_dashed_line(Vector2(left,0),Vector2(left,688),Color("f4dfb385"),3,14)
	if not clean and shown_scene.get("level",0)!=0:
		var level_label:String=preload("res://workshop/core/scenery.gd").LEVELS.get(str(int(shown_scene.level)),"")
		draw_string(get_theme_default_font(),Vector2(offset_x+180,135),level_label,HORIZONTAL_ALIGNMENT_LEFT,-1,28,Color("95e1c7"))
	for area in opening.get("areas",[]):
		var zone:=preload("res://workshop/core/areas.gd").rect(area)
		if area.id==_drag:
			if _grip!=Vector2.ZERO: zone=_resized
			else: zone.position=_preview-zone.size*0.5
		var ink:=Color("8aedd4") if area.id==selected else Color("f9d086")
		if not clean:
			draw_rect(zone,Color(ink,0.13 if area.id==selected else 0.045))
			if area.id==selected: draw_rect(zone,ink,false,4,true)
			else:
				var corners:=[zone.position,Vector2(zone.end.x,zone.position.y),zone.end,Vector2(zone.position.x,zone.end.y)]
				for i in 4: draw_dashed_line(corners[i],corners[(i+1)%4],ink,3,14)
		if area.get("finish",false):
			draw_line(Vector2(zone.position.x,160),Vector2(zone.position.x,688),Color("ffc24b"),7,true)
			for j in 6:
				for k in 3: draw_rect(Rect2(zone.position.x+j*17,166+k*17,17,17),Color("21202d") if (j+k)%2 else Color("fff3cb"))
		_marker(area.id,zone,("终点 · " if area.get("finish",false) else "判定区 · ")+area.name)
	for gate in opening.get("gates",[]):
		var gx:float=_preview.x if _drag==gate.id else gate.x
		var gold:=Color("ffc24b")
		var ink:=Color("191822")
		draw_rect(Rect2(gx-46,268,92,420),ink)
		draw_rect(Rect2(gx-40,274,80,406),Color("97262a"))
		for side in [-1,1]: draw_line(Vector2(gx+32*side,0),Vector2(gx+32*side,304),gold,5,true)
		for n in 4: draw_polyline(PackedVector2Array([Vector2(gx-24,495+n*46),Vector2(gx,513+n*46),Vector2(gx+24,495+n*46)]),gold,9,true)
		draw_circle(Vector2(gx,362),100,ink,true,-1,true)
		draw_circle(Vector2(gx,362),88,gold,true,-1,true)
		_stamps[gate.id].paint(self,origin()+Vector2(gx,362)*fit(),fit(),ink)
		draw_set_transform(origin(),0,Vector2.ONE*fit())
		var count:=Challenges.refs(gate).size()
		if count>1:
			draw_circle(Vector2(gx+73,429),32,ink,true,-1,true)
			draw_string(get_theme_default_font(),Vector2(gx+42,440),str(count),HORIZONTAL_ALIGNMENT_CENTER,62,32,gold)
		_marker(gate.id,Rect2(gx-99,255,198,433),gate.name)
	for beam in opening.get("beams",[]):
		var box:=Beams.bounds(beam)
		if _drag==beam.id: box.position=_preview-box.size*0.5
		Beams.Art.paint(self,box.get_center().x,beam.width,box.end.y,0.0)
		if not clean and selected==beam.id:
			var foot:=Vector2(box.get_center().x,688)
			draw_dashed_line(Vector2(foot.x,box.end.y),foot,Color("95e1c7"),4,13)
			var note:="净高 %d"%roundi(688-box.end.y)
			draw_string(get_theme_default_font(),foot+Vector2(10,-26),note,HORIZONTAL_ALIGNMENT_LEFT,-1,26,Color("95e1c7"))
		_marker(beam.id,box,beam.name)
	for door in opening.get("doors",[]):
		var center:float=_preview.x if _drag==door.id else door.x+24.5
		var at:=Vector2(center-973.5,0)
		var canvas:=Transform2D(0.0,Vector2.ONE*fit(),0.0,origin()+at*fit())
		preload("res://theatre/door.gd").paint(self,1.0 if door.get("open",false) else 0.0,0,0,canvas)
		draw_set_transform(origin(),0,Vector2.ONE*fit())
		_marker(door.id,Rect2(center-49,159,98,529),door.name+(" · 个人" if door.get("personal",false) else " · 共享"))
	for actor in opening.actors:
		var x: float = _preview.x if actor.role==_drag else actor.x
		var stamp:Cast=_cast[actor.role]
		stamp.paint(self,Transform2D(0,Vector2.ONE*fit(),0,origin()+Vector2(x,0)*fit()))
		draw_set_transform(origin(),0,Vector2.ONE*fit())
		_marker(actor.role,Rect2(stamp.bounds.position+Vector2(x,0),stamp.bounds.size),names.get(actor.role,"未绑定"))
	for item in furniture + loose:
		var point:=item_at(item)
		var dim: Vector2 = Opening.Registry.lookup(item.kind).size
		var rect := Rect2(point-dim*0.5,dim)
		if item.get("bag","")!="" and item.id!=_drag:
			rect=Rect2(point-Vector2(63,45),Vector2(126,90))
			draw_line(point+Vector2(82,-109),point,Color("ffbf39"),10,true)
			draw_rect(rect,Color("753d29"))
			draw_rect(rect,Color("f7c35c"),false,4,true)
			draw_circle(point,11,Color("ffca4e"))
		else:
			Props.paint(self,item.kind,origin()+point*fit(),fit())
			draw_set_transform(origin(),0,Vector2.ONE*fit())
		_marker(item.id,rect,item.get("name",item.kind))
		var extra := Opening.Registry.lookup(item.kind).extra_bounds
		if extra.has_area(): _extra_boxes[item.id]=Rect2(point+extra.position,extra.size)

	_guides()

# 导览条独占观众席下方的空间，不会盖住前排或跟随布置镜头缩放。
func _draw_map() -> void:
	if span<=Span.PAGE or _map.size.x<MAP_LEFT+24: return
	var font:=get_theme_default_font()
	var w:=_map.size.x-MAP_LEFT-12
	var h:=_map.size.y
	var sx:=w/span
	var sy:=(h-28)/688.0
	_map.draw_rect(Rect2(Vector2.ZERO,_map.size),Color("101c22"))
	_map.draw_rect(Rect2(0,1,MAP_LEFT-10,h-2),Ticket.SEA)
	_map.draw_string(font,Vector2(0,h*0.5+6),"收起 ▾" if expanded_map else "全览 ▴",HORIZONTAL_ALIGNMENT_CENTER,MAP_LEFT-10,16,Ticket.CREAM)
	var x0:=maxf(0,(apron.position.x-origin().x)/fit())
	var x1:=minf(span,(apron.position.x+1600*_base()-origin().x)/fit())
	var viewport:=Rect2(MAP_LEFT+x0*sx,2,(x1-x0)*sx,h-4)
	_map.draw_rect(viewport,Color("58dac13b"))
	for page in int(span/Span.PAGE):
		var x:=MAP_LEFT+page*Span.PAGE*sx
		_map.draw_line(Vector2(x,3),Vector2(x,h-4),Color("f9d68754"),1)
		var label:="第 %d 屏"%(page+1) if Span.PAGE*sx>58 else str(page+1)
		_map.draw_string(font,Vector2(x,h-5),label,HORIZONTAL_ALIGNMENT_CENTER,Span.PAGE*sx,15,Ticket.CREAM)
	for id in _boxes:
		var box:Rect2=_boxes[id]
		var ink:=Color("8ef1d5") if names.has(id) else Color("ffc052")
		if id==selected: ink=Color("ff8062")
		if expanded_map:
			var rect:=Rect2(Vector2(MAP_LEFT,5)+box.position*Vector2(sx,sy),(box.size*Vector2(sx,sy)).max(Vector2(4,4)))
			_map.draw_rect(rect,Color(ink,0.28))
			_map.draw_rect(rect,ink,false,1.6)
		else:
			_map.draw_circle(Vector2(MAP_LEFT+box.get_center().x*sx,h*0.3),5 if names.has(id) else 3,ink,true,-1,true)
	_map.draw_rect(viewport,Color("85d8c4"),false,1.5)

func _seek_to(screen_x:float) -> void:
	var x:float=(screen_x-MAP_LEFT)*span/maxf(1,_map.size.x-MAP_LEFT-12)
	var edge:=CENTER.x/maxf(1.0,zoom_factor)
	_set_focus(Vector2(clampf(x,edge,span-edge),_focus.y))

func _cancel_gesture() -> void:
	_hold.stop()
	if _drag!="": selected=_previous
	_grip=Vector2.ZERO
	_snap_y=INF
	_stack=[]
	_drag=""
	_pointer=-2
	_panning=false
	_middle=false
	_seek=false
	queue_redraw()

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT or (what==NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		cancel_input()

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode==KEY_ESCAPE and _pointer!=-2:
		_cancel_gesture()
		accept_event()
		return
	# Android sends a synthetic click after the touch; do not toggle the map twice.
	if ev is InputEventMouse and ev.device==InputEvent.DEVICE_ID_EMULATION: return
	var touch := ev is InputEventScreenTouch or ev is InputEventScreenDrag
	if not touch and not ev is InputEventMouse: return
	if _overlap.visible:
		if (ev is InputEventScreenTouch or ev is InputEventMouseButton) and ev.pressed: _overlap.hide()
		accept_event()
		return
	if touch and _two_fingers(ev):
		accept_event()
		return
	if ev is InputEventMouseButton:
		if ev.button_index==MOUSE_BUTTON_RIGHT and ev.pressed and cancel_input():
			accept_event()
			return
		if ev.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if ev.pressed: zoom_at(1.2 if ev.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.2,ev.position)
			accept_event()
			return
		if ev.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]: return
		if _pointer!=-2 and _middle!=(ev.button_index==MOUSE_BUTTON_MIDDLE): return
	var id: int = ev.index if touch else -1
	if _pointer != -2 and id != _pointer: return
	var point: Vector2 = (ev.position-origin())/fit()
	var button:=ev is InputEventMouseButton or ev is InputEventScreenTouch
	if button and ev.canceled:
		_cancel_gesture()
		accept_event()
		return
	if _panning:
		if button and not ev.pressed:
			_panning=false
			_pointer=-2
			if not clean and not _seek and not _middle and not _gesture.moved:
				selected=""
				picked.emit("")
				queue_redraw()
			_middle=false
		elif _seek: _seek_to(ev.position.x)
		elif _gesture.crossed(ev.position): _set_focus(_pan_at+(_gesture.origin-ev.position)/fit())
		accept_event()
		return
	if button:
		if ev.pressed:
			_middle=not touch and ev.button_index==MOUSE_BUTTON_MIDDLE
			if _on_map(ev.position):
				if ev.position.x<MAP_LEFT:
					expanded_map=not expanded_map
					_fit_stage()
					accept_event()
					return
				_pointer=id
				_panning=true
				_seek=true
				_seek_to(ev.position.x)
				accept_event()
				return
			_gesture.begin(ev.position,touch)
			var pan_only:=clean or _middle or (not touch and Input.is_key_pressed(KEY_SPACE))
			var k:="" if pan_only or not _on_stage(ev.position) else _hit(point,touch)
			_grip=Vector2.ZERO if pan_only else _handle_at(ev.position,touch)
			if _grip!=Vector2.ZERO and _boxes.has(selected):
				k=selected
				_initial=_boxes[k]
				_resized=_initial
			else: _grip=Vector2.ZERO
			_priority=""
			_hover=""
			if k!="":
				if _grip==Vector2.ZERO: _hold.start()
				var base:=Schema.find(opening.props,k)
				_stack=Placement.stack(opening,base) if not base.is_empty() else []
				_previous=selected
				_drag=k
				_pointer=id
				selected=k
				_preview=_boxes[k].get_center()
				if _cast.has(k): _preview.x-=_cast[k].bounds.get_center().x
				_start=_preview
				_shift=_preview-point
				queue_redraw()
			else:
				_pointer=id
				_panning=true
				_seek=false
				_pan_at=_focus
		elif _drag != "":
			_hold.stop()
			var key := _drag
			_drag = ""
			_pointer = -2
			_snap_y=INF
			_stack=[]
			if _grip!=Vector2.ZERO:
				_grip=Vector2.ZERO
				if _initial!=_resized: zone_resized.emit(key,_resized)
			else:
				picked.emit(key)
				if _preview.distance_to(_start)>0.01: moved.emit(key,_preview)
			queue_redraw()
	elif _drag != "":
		if not _boxes.has(_drag):
			_cancel_gesture()
			return
		if not _gesture.crossed(ev.position):
			accept_event()
			return
		if _grip!=Vector2.ZERO:
			_stretch(ev.position)
			accept_event()
			return
		var half: Vector2 = _boxes[_drag].size*0.5
		if not _stack.is_empty(): half=Opening.Registry.lookup(_stack[0].kind).size*0.5
		_preview = (point+_shift).clamp(Vector2(half.x,half.y),Vector2(span,688)-half)
		if not Schema.find(opening.get("doors",[]),_drag).is_empty(): _preview=Vector2(clampf(_preview.x,534.5,span-269.5),_start.y)
		if not Schema.find(opening.get("beams",[]),_drag).is_empty(): _preview.y=clampf(_preview.y,Beams.MIN_BOTTOM-half.y,Beams.MAX_BOTTOM-half.y)
		if not Schema.find(opening.get("gates",[]),_drag).is_empty(): _preview=Vector2(clampf(_preview.x,Challenges.MIN_X,span-Challenges.MIN_X),_start.y)
		if not _stack.is_empty(): _preview=_snap(_stack[0].kind,_preview)
		if _stack.size()>1: _preview=Placement.constrain(_stack,_preview,span)
		if names.has(_drag): _preview=Vector2(clampf(point.x+_shift.x,190,span-190),_start.y)
		queue_redraw()
	elif not touch and not clean:
		var id_under_mouse:=_hit(point,false) if _on_stage(ev.position) else ""
		if _hover==id_under_mouse: return
		_hover=id_under_mouse
		mouse_default_cursor_shape=CURSOR_DRAG if _hover!="" else CURSOR_MOVE
		tooltip_text=_titles.get(_hover,"")
		queue_redraw()
	accept_event()
