@tool
extends ScrollContainer
## A readable projection of the same scene, never an alternative source of truth.
const Schema=preload("res://workshop/core/schema.gd")
const PaperSkin=preload("res://workshop/ui/workshop_skin.gd")
const Art=preload("res://workshop/ui/playbill_art.gd")
const Graph=preload("res://workshop/ui/event_graph.gd")
const Cues=preload("res://workshop/ui/cues.gd")
const Ink=Color("302321")
const Red=Color("902f22")
const Teal=Color("104945")
var pages:=VBoxContainer.new()
var locations:={}
var badges:={}
var numbers:={}
var cards:={}
var current:=""
var last_scene:=""
var focused:=""
var desk

func _ready() -> void:
	size_flags_vertical=SIZE_EXPAND_FILL
	horizontal_scroll_mode=SCROLL_MODE_DISABLED
	follow_focus=true
	pages.size_flags_horizontal=SIZE_EXPAND_FILL
	pages.add_theme_constant_override("separation",14)
	add_child(pages)

func _text(parent:Control,value:String,color:Color,px:int) -> Label:
	var label:Label=desk._label(parent,value,color,px)
	label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return label

func _link(parent:Control,caption:String,action:Callable,color:Color,px:int=18) -> Button:
	var btn:Button=desk._button(parent,caption,action)
	btn.mouse_filter=MOUSE_FILTER_PASS
	btn.add_theme_font_size_override("font_size",px)
	btn.custom_minimum_size.y=42 if desk.local_library else 34
	for state in ["normal","hover","pressed","focus"]:
		var normal:bool=state=="normal"
		var plate:=PaperSkin.plate(Color(color,0.045 if normal else 0.15),Color(color,0.4 if normal else 0.85),6,0)
		plate.set_border_width_all(0)
		plate.border_width_bottom=1 if normal else 2
		btn.add_theme_stylebox_override(state,plate)
	for key in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]: btn.add_theme_color_override(key,color)
	return btn

func _long(btn:Button) -> void:
	btn.size_flags_horizontal=SIZE_EXPAND_FILL
	btn.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	btn.alignment=HORIZONTAL_ALIGNMENT_LEFT

func condition(c:Dictionary,act:Dictionary,cue:Dictionary) -> String:
	return _describe(c,act,cue,false)

func _describe(c:Dictionary,act:Dictionary,cue:Dictionary,nested:bool) -> String:
	var book:Dictionary=desk.doc.book
	var kind:String=c.kind
	if kind in ["all","each","any","sequence","not"]:
		var parts:=PackedStringArray()
		var actor_id:=""
		for child in c.get("children",[]):
			var part:=_describe(child,act,cue,true)
			var who:String=child.get("role","")
			if who!="" and who==actor_id and kind in ["all","sequence"]:
				part=part.trim_prefix(Schema.find(book.roles,who).get("name",""))
			parts.append(part)
			actor_id=who
		var joiner:String={"all":" 且 ","each":"、","any":" 或 ","sequence":" 再 ","not":""}[kind]
		if not nested and kind in ["all","any","sequence"]: return joiner.join(parts)
		return str({"each":"分别完成","not":"不满足"}.get(kind,""))+"（"+joiner.join(parts)+"）"
	if kind=="timeout":
		var seconds:=float(c.get("seconds",0))
		return String.num(seconds if seconds>0 else cue.seconds,1).trim_suffix(".0")+" 秒后"
	if kind=="auto": return "立即"
	if kind=="show_timeout": return "全剧时间到"
	var actor:String=Schema.find(book.roles,c.get("role","")).get("name","任意演员")
	var verb:String={"take_prop":"拿起","hold_prop":"拿着","lift_prop":"抬起","face":"露出表情","voice":"说出","action":"做出动作","area":"进入","read":"读过","detail":"互动：","door":"操作门：","hand_prop":"手持","close_to":"靠近","support":"扶肩："}.get(kind,"")
	if kind in ["fall","aside","noise","bag"]: return actor+str({"fall":"摔倒","aside":"说了别的话","noise":"发出杂声","bag":"使用挎包"}[kind])
	if verb.is_empty(): return desk.graph._caption(c,act,cue)
	var ref:=str(c.get("ref",""))
	var target:="待选择"
	for rows in [book.assets,act.opening.props,act.opening.get("doors",[]),act.opening.get("areas",[]),book.roles]:
		var item:=Schema.find(rows,ref)
		if not item.is_empty():
			target=item.name
			if kind=="detail":
				var data := preload("res://props/core/prop_registry.gd").lookup(item.get("kind",""))
				if data:
					var result: String = {"completed":"完成","opened":"打开","cancelled":"退出"}.get(c.get("value","completed"),"互动")
					return actor+result+"「"+target+" · "+str(c.get("game",data.action_label))+"」"
			if kind=="voice" and not item.get("data",{}).get("words",[]).is_empty(): target="".join(item.data.words)
			break
	return actor+verb+"「"+target+"」"

# 目录和正文共用同一阅读顺序；环路只排一次，未连线的段落仍然可见。
static func scene_order(act:Dictionary,scene_id:String) -> Array[Dictionary]:
	var ordered:Array[Dictionary]=[]
	var events:Dictionary={}
	for cue in act.events:
		if cue.scene==scene_id: events[cue.id]=cue
	# Walk outgoing routes from the entry, then show disconnected groups. Cycles only print once.
	var starts:=events.keys()
	if events.has(act.entry): starts.push_front(act.entry)
	for start in starts:
		var todo:=[start]
		while not todo.is_empty():
			var id:String=todo.pop_back()
			if not events.has(id): continue
			var cue:Dictionary=events[id]
			events.erase(id)
			ordered.append(cue)
			for i in range(cue.routes.size()-1,-1,-1): todo.append(cue.routes[i].to)
	return ordered

func display(w,act:Dictionary,scene:Dictionary) -> void:
	desk=w
	var changed:bool=last_scene!=scene.id
	last_scene=scene.id
	var offset:=scroll_vertical
	desk._clear(pages)
	cards.clear()
	badges.clear()
	numbers.clear()
	locations.clear()
	for part in desk.doc.book.acts:
		for event in part.events:
			var prefix:=""
			if part.id!=act.id: prefix="转幕 · "+part.name+" · "
			elif event.scene!=scene.id: prefix="转场 · "+Schema.find(part.scenes,event.scene).get("name","其他场")+" · "
			locations[event.id]=prefix+event.name
	var heading:HBoxContainer=desk._row(pages)
	_text(heading,act.name+"   /   "+scene.name,PaperSkin.PAPER,23)
	desk._button(heading,"场次设置",desk.open_panel.bind("scene"))
	var ordered:=scene_order(act,scene.id)
	for i in ordered.size(): numbers[ordered[i].id]=i+1
	for cue in ordered: _page(act,cue)
	if cards.is_empty():
		_text(pages,"这一场还没有剧情。",PaperSkin.PAPER,22)
		desk._button(pages,"＋ 写第一段",desk._new_event,true)
	else:
		var foot:HBoxContainer=desk._row(pages)
		desk._button(foot,"＋ 独立事件",desk._new_event)
		desk._button(foot,"插入剧情片段",desk.open_panel.bind("pieces"))
		desk._button(foot,"查找",desk.open_panel.bind("find_event"))
	mark(desk.key)
	scroll_vertical=0 if changed else offset
	if changed: Art.reveal(pages)

func _accent(id:String,on:bool) -> void:
	if not cards.has(id): return
	var stroke:=PaperSkin.plate(PaperSkin.PAPER,PaperSkin.TAB if on else Color("956f41"),2,0)
	stroke.content_margin_left=8
	stroke.border_width_left=8 if on else 2
	stroke.shadow_size=3
	stroke.shadow_offset=Vector2(1,3)
	stroke.shadow_color=Color("100d1580")
	cards[id].add_theme_stylebox_override("panel",stroke)
	var tag:=PaperSkin.plate(PaperSkin.TAB if on else Teal,Color("9a6d34"),6,0)
	tag.content_margin_left=11
	tag.content_margin_right=11
	badges[id].add_theme_stylebox_override("normal",tag)

func mark(id:String) -> void:
	if current!=id: _accent(current,false)
	_accent(id,true)
	current=id
	if focused!=id and cards.has(id): reveal.call_deferred(id)
	focused=id

func _rule(parent:Control) -> void:
	var rule:=ColorRect.new()
	rule.color=Color("87552965")
	rule.custom_minimum_size.y=1
	rule.mouse_filter=MOUSE_FILTER_IGNORE
	parent.add_child(rule)

func _note(parent:Control,caption:String,body:String,ink:Color) -> void:
	var line:HBoxContainer=desk._row(parent)
	line.add_theme_constant_override("separation",12)
	var label:Label=desk._label(line,caption,ink,16)
	label.size_flags_horizontal=SIZE_SHRINK_BEGIN
	label.size_flags_vertical=SIZE_SHRINK_BEGIN
	label.custom_minimum_size=Vector2(86,28)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_stylebox_override("normal",PaperSkin.plate(Color(ink,0.09),Color.TRANSPARENT,3,0))
	_text(line,body,Ink,19)

func reveal(id:String) -> void:
	if not cards.has(id) or not is_visible_in_tree(): return
	var card:Control=cards[id]
	if card.size.y>size.y: scroll_vertical=int(card.position.y)
	else: ensure_control_visible(card)

func _page(act:Dictionary,cue:Dictionary) -> void:
	var panel:=PanelContainer.new()
	pages.add_child(panel)
	cards[cue.id]=panel
	var paper:=PanelContainer.new()
	paper.add_theme_stylebox_override("panel",PaperSkin.stock(18))
	panel.add_child(paper)
	var content:=VBoxContainer.new()
	content.add_theme_constant_override("separation",10)
	paper.add_child(content)
	var row:HBoxContainer=desk._row(content)
	var badge:=Art.ribbon(row,"%02d"%cards.size(),18)
	badges[cue.id]=badge
	_accent(cue.id,false)
	if cue.id==act.entry:
		var opening:Label=desk._label(row,"开幕",Red,16)
		opening.custom_minimum_size.x=36
		opening.size_flags_horizontal=SIZE_SHRINK_CENTER
	badge.size_flags_vertical=SIZE_SHRINK_CENTER
	var edit:Callable=desk.edit_cue.bind(cue.id,"")
	var title:=_link(row,cue.name if not cue.name.is_empty() else "未命名段落",edit,Ink,23)
	_long(title)
	title.flat=true
	if cue.seconds>0: _link(row,String.num(cue.seconds,1).trim_suffix(".0")+" 秒",edit,Red,16)
	_link(row,"编辑" if not cue.has("link") else "原片段",edit,Teal)
	_rule(content)
	if cue.prompt!="": _note(content,"演员提示",cue.prompt,Teal)
	var effects:=PackedStringArray()
	for fx in cue.effects: effects.append(str(Cues.EFFECTS.get(fx.kind,"舞台效果")))
	if not cue.timeline.is_empty(): effects.append("时间轴 · %d 处"%cue.timeline.size())
	if not effects.is_empty(): _note(content,"演出效果","、".join(effects),Red)
	if cue.routes.is_empty() and not cue.has("link"):
		_text(content,"演员要做什么？",Red,20)
		var choices:=HFlowContainer.new()
		choices.add_theme_constant_override("h_separation",10)
		choices.add_theme_constant_override("v_separation",8)
		content.add_child(choices)
		for pair in [["做动作","action"],["做表情","face"],["说台词","voice"],["拿道具","take_prop"],["等几秒","timeout"],["更多条件","auto"]]:
			var action:=_link(choices,pair[0],desk.route_words.open.bind(desk,cue.id,"","verb") if pair[1]=="auto" else desk.add_route.bind(cue.id,pair[1]),Teal,20)
			action.custom_minimum_size=Vector2(116,58)
			action.size_flags_horizontal=SIZE_EXPAND_FILL
			if pair[1]!="auto": PaperSkin.button(action,false,8)
	else:
		for route in cue.routes:
			var strip:=PanelContainer.new()
			var timeout:bool=route.when.kind in ["timeout","show_timeout"] or route.to=="@fail"
			var hue:=Red if timeout else Teal
			var edge:=PaperSkin.plate(Color(hue,0.055),hue,6,0)
			edge.set_border_width_all(0)
			edge.border_width_left=4
			strip.add_theme_stylebox_override("panel",edge)
			content.add_child(strip)
			var path:=BoxContainer.new()
			path.add_theme_constant_override("separation",8)
			strip.add_child(path)
			var result:=HBoxContainer.new()
			result.size_flags_horizontal=SIZE_EXPAND_FILL
			result.add_theme_constant_override("separation",8)
			path.resized.connect(func():
				var stacked:=path.size.x<620
				if path.vertical!=stacked: path.vertical=stacked)
			var test:=condition(route.when,act,cue)
			var change:Callable=desk.edit_cue.bind(cue.id,route.id)
			if route.when.kind in desk.route_words.SIMPLE and not cue.has("link") and route.when.kind not in ["timeout","show_timeout","auto"]:
				var phrase:=HFlowContainer.new()
				phrase.size_flags_horizontal=SIZE_EXPAND_FILL
				path.add_child(phrase)
				var words:Dictionary=desk.route_words.words(desk.doc.book,act,route.when)
				var lead:Label=desk._label(phrase,"如果",Teal,17)
				lead.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
				lead.size_flags_horizontal=SIZE_SHRINK_BEGIN
				lead.size_flags_vertical=SIZE_SHRINK_CENTER
				for part in words:
					var word:=_link(phrase,words[part],desk.route_words.open.bind(desk,cue.id,route.id,part),Teal,18)
					word.tooltip_text=words[part]
					word.clip_text=true
					word.custom_minimum_size.x=clampf(word.get_theme_font("font").get_string_size(words[part],HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+24,60,220)
			else:
				var left:=_link(path,("如果  " if route.when.kind not in ["auto","timeout","show_timeout"] else "")+test,change,Red if route.when.kind in ["timeout","show_timeout"] else Teal)
				_long(left)
			path.add_child(result)
			var mode:String={"insert":"插入","parallel":"同时"}.get(route.mode,"→")
			var arrow:Label=desk._label(result,mode,Red,20)
			arrow.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
			arrow.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			arrow.custom_minimum_size.x=32
			arrow.size_flags_horizontal=SIZE_SHRINK_CENTER
			var target:String=Graph.EXITS.get(route.to,locations.get(route.to,"选择去向" if route.to=="" else "目标已移除"))
			var go:Callable=desk.follow_story.bind(route.to) if locations.has(route.to) else change
			if route.to=="" and not cue.has("link"):
				target="＋ 接着写"
				go=desk.continue_story.bind(cue.id,route.id)
			if numbers.has(route.to): target="%02d   %s"%[numbers[route.to],target]
			_long(_link(result,target,go,Red if timeout or route.to=="" else Teal))
			if not cue.has("link"): _link(result,"换去向",desk.route_words.open.bind(desk,cue.id,route.id,"next"),Red,16)
	if cue.has("link"): return
	_rule(content)
	var actions:=HFlowContainer.new()
	actions.add_theme_constant_override("h_separation",14)
	content.add_child(actions)
	if cue.routes.is_empty():
		_link(actions,"＋ 接着写",desk.continue_story.bind(cue.id,""),Red)
		_link(actions,"直接谢幕",desk.add_route.bind(cue.id,"auto","@end"),Red)
	else:
		_link(actions,"＋ 添加分支",desk.route_words.open.bind(desk,cue.id,"","verb"),Red,17).flat=true
	_link(actions,"灯光与演出效果",desk.edit_cue.bind(cue.id,"effects"),Teal,17).flat=true
