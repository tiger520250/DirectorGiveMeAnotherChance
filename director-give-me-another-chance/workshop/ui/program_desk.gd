@tool
extends VBoxContainer
const Leaf=preload("res://workshop/ui/program_leaf.gd")
const Ticket=preload("res://workshop/ui/ticket_print.gd")
const Casting=preload("res://workshop/core/casting.gd")
const Schema=preload("res://workshop/core/schema.gd")
var form:=VBoxContainer.new()
var preview:=Leaf.new()
var fields:Array[LineEdit]=[]
var pages:Array[Dictionary]=[]
var page:=0
var acts:=OptionButton.new()
var turn:=Button.new()
var desk:Control
var updating:=false
var part_id:=""
var seat:=OptionButton.new()
var role_id:=""
var book_id:=""

func role_for(book:Dictionary,act_id:String) -> String:
	if book.id!=book_id or role_id=="": return ""
	var part:=Schema.find(book.acts,act_id)
	for actor in part.get("opening",{}).get("actors",[]):
		if actor.role==role_id: return role_id
	return ""

func mount(owner_view:Control,parent:Control) -> void:
	desk=owner_view
	parent.add_child(self)
	hide()
	size_flags_vertical=SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	var bar:=HBoxContainer.new()
	add_child(bar)
	acts.fit_to_longest_item=false
	acts.size_flags_horizontal=SIZE_EXPAND_FILL
	acts.custom_minimum_size.y=44
	acts.item_selected.connect(func(i):
		var part:Dictionary=desk.doc.book.acts[i]
		desk._chapter(part.id,part.scenes[0].id))
	bar.add_child(acts)
	seat.fit_to_longest_item=false
	seat.size_flags_horizontal=SIZE_EXPAND_FILL
	seat.custom_minimum_size.y=44
	seat.tooltip_text="改变本次试演的角色，不修改正式选角"
	seat.item_selected.connect(func(i):
		role_id=seat.get_item_metadata(i)
		preview.actor=Schema.find(desk.doc.book.roles,role_id).get("name",role_id)
		preview.queue_redraw())
	bar.add_child(seat)
	turn.pressed.connect(func():
		page=(page+1)%pages.size()
		_paint())
	Ticket.tool(turn)
	bar.add_child(turn)
	var area:=BoxContainer.new()
	area.size_flags_vertical=SIZE_EXPAND_FILL
	add_child(area)
	area.resized.connect(func(): area.vertical=area.size.x<740 and area.size.y>=460)
	preview.size_flags_horizontal=SIZE_EXPAND_FILL
	preview.size_flags_vertical=SIZE_EXPAND_FILL
	preview.size_flags_stretch_ratio=1.5
	area.add_child(preview)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	scroll.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	area.add_theme_constant_override("separation",18)
	var frame:=PanelContainer.new()
	frame.size_flags_horizontal=SIZE_EXPAND_FILL
	frame.size_flags_vertical=SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel",preload("res://workshop/ui/workshop_skin.gd").plate(Color("102d34f5"),Color("b28b4b"),14,5))
	area.add_child(frame)
	frame.add_child(scroll)
	form.size_flags_vertical=SIZE_EXPAND_FILL
	form.alignment=BoxContainer.ALIGNMENT_CENTER
	form.size_flags_horizontal=SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation",14)
	scroll.add_child(form)
	var heading:Label=desk._label(form,"戏单文案",desk.MINT,21)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	form.add_child(HSeparator.new())
	for i in 3:
		var label:=desk._label(form,["01   剧情    ·    发生了什么","02   动作    ·    玩家要做什么","03   台词    ·    玩家要说什么"][i],desk.GOLD,16) as Label
		label.size_flags_vertical=SIZE_SHRINK_CENTER
		var field:=LineEdit.new()
		field.placeholder_text=["留空沿用开场提示","写下演员要做的事","写下要说的台词"][i]
		field.custom_minimum_size.y=46
		field.add_theme_font_size_override("font_size",17)
		field.clear_button_enabled=true
		field.add_theme_stylebox_override("normal",preload("res://workshop/ui/workshop_skin.gd").plate(Color("193e43"),Color("37605d"),9,3))
		field.add_theme_stylebox_override("focus",preload("res://workshop/ui/workshop_skin.gd").plate(Color("214c4d"),desk.GOLD,9,3))
		field.text_changed.connect(_write.bind(i))
		field.text_submitted.connect(func(_v): field.release_focus())
		field.focus_exited.connect(func(): desk.doc.finish_edit())
		form.add_child(field)
		fields.append(field)
	var tip:Label=desk._label(form,"只改开演提示。过关条件请到「写剧情」设置。",desk.MINT,16)
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tip.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	form.add_child(HSeparator.new())
	var rehearse:=Button.new()
	rehearse.text="试演本幕"
	rehearse.custom_minimum_size.y=50
	Ticket.tool(rehearse)
	rehearse.pressed.connect(desk._preview.bind("act"))
	form.add_child(rehearse)

func display(book:Dictionary,part:Dictionary) -> void:
	if part.id!=part_id: page=0
	part_id=part.id
	acts.clear()
	for item in book.acts:
		acts.add_item(item.name)
		if item.id==part_id: acts.select(acts.item_count-1)
	for i in fields.size():
		var text:String=part.get(Leaf.KEYS[i],"")
		if fields[i].text!=text: fields[i].text=text
	if book_id!=book.id:
		role_id=""
		book_id=book.id
	seat.clear()
	var roles:=Casting.solo(book)
	var fallback:String=roles.keys()[0] if not roles.is_empty() else ""
	for actor in part.opening.actors:
		var label:String=Schema.find(book.roles,actor.role).get("name",actor.role)
		seat.add_item("试演角色 · "+label)
		seat.set_item_metadata(seat.item_count-1,actor.role)
		if actor.role==fallback: seat.select(seat.item_count-1)
	for i in seat.item_count:
		if seat.get_item_metadata(i)==role_id: seat.select(i)
	seat.disabled=seat.item_count<2
	preview.actor=Schema.find(book.roles,seat.get_item_metadata(seat.selected)).get("name","未登场") if seat.item_count else "未登场"
	_proof(part)

func _proof(part:Dictionary) -> void:
	pages=Leaf.pages_for(part,Schema.find(part.events,part.entry),preview.regular,preview.bold)
	page=mini(page,pages.size()-1)
	_paint()

func _paint() -> void:
	turn.visible=pages.size()>1
	turn.disabled=pages.size()<2
	turn.text="第 %d / %d 页"%[page+1,pages.size()]+("  ›" if pages.size()>1 else "")
	preview.proof=pages[page]
	preview.queue_redraw()

func _write(text:String,index:int) -> void:
	var book:Dictionary=desk.doc.book.duplicate(true)
	var part:=Schema.find(book.acts,part_id)
	if part.is_empty(): return
	part[Leaf.KEYS[index]]=text
	if not part.has("bill_action"): part.bill_action=""
	updating=true
	desk.doc.commit(book,"program/"+part_id+"/"+str(index))
	updating=false
	page=0
	_proof(part)
