@tool
extends RefCounted
## 用词组编辑同一个分支。只保留界面选择，草稿和历史仍由 Document 管理。
const Schema=preload("res://workshop/core/schema.gd")
const Palette=preload("res://workshop/ui/workshop_skin.gd")
const Art=preload("res://workshop/ui/playbill_art.gd")
const KINDS={"bag":"挎包特写","door":"入口门特写","area":"进入区域","auto":"立即","timeout":"事件时间到","show_timeout":"整场时间到","result":"任务结果","fall":"演员摔倒","hand_prop":"持物手势","close_to":"走近演员","support":"伸手扶肩","action":"动作达成","face":"表情达成","voice":"说出台词","aside":"说了别的话","noise":"发出杂声","take_prop":"拿起道具","hold_prop":"持有道具","lift_prop":"抬离支撑面","detail":"道具特写","read":"读信","variable":"变量比较","all":"同时满足","each":"分别完成（不限顺序）","any":"任意一个","not":"条件不成立","sequence":"按顺序完成"}
const GROUPS={
	"表演":["action","face","voice","fall","aside","noise"],
	"道具":["take_prop","hold_prop","lift_prop","hand_prop","read","detail","bag","door"],
	"走位":["area","close_to","support","result"],
	"时间":["auto","timeout","show_timeout"],
	"组合":["all","any","each","sequence","not","variable"]}
const VERBS={"action":"做动作","face":"做表情","voice":"说台词","take_prop":"拿起","hold_prop":"拿着","lift_prop":"举起","fall":"摔倒","noise":"发出杂声","aside":"说别的话","timeout":"等几秒","auto":"立即","show_timeout":"全剧时间到"}
const TARGETS={"action":"动作","face":"表情","voice":"台词","take_prop":"道具","hold_prop":"道具","lift_prop":"道具"}
const SIMPLE=["action","face","voice","take_prop","hold_prop","lift_prop","fall","noise","aside","timeout","auto","show_timeout"]
const Catalog=preload("res://workshop/assets/catalog.gd")
var face_mode:=""
var field:=""
var group:=""
var active:=""
var adding:=""
var advanced:=false

static func rows(b:Dictionary,act:Dictionary,kind:String) -> Array:
	if kind.ends_with("_prop"): return act.opening.props
	var asset_type:="line" if kind=="voice" else kind
	return b.assets.filter(func(asset): return asset.kind==asset_type)

static func words(b:Dictionary,act:Dictionary,c:Dictionary) -> Dictionary:
	var out:={}
	if c.kind not in ["auto","timeout","show_timeout"]:
		out.actor=Schema.find(b.roles,c.get("role","")).get("name","任意演员" if c.get("role","")=="" else "选择演员")
	out.verb=VERBS.get(c.kind,KINDS.get(c.kind,"条件"))
	if TARGETS.has(c.kind):
		var item:=Schema.find(rows(b,act,c.kind),c.get("ref",""))
		out.target=item.get("name","选择"+TARGETS[c.kind])
		if c.kind=="voice" and not item.get("data",{}).get("words",[]).is_empty(): out.target="".join(item.data.words)
		if c.kind=="face" and not item.is_empty():
			var data:=Catalog.expand(item)
			out.verb="笼统表情" if data.has("mood") else "固定表情"
			out.target=data.get("mood",item.name)
	return out

static func category(kind:String) -> String:
	for tab in GROUPS:
		if kind in GROUPS[tab]: return tab
	return "表演"

func open(w,id:String,rid:String,part:String) -> void:
	var cue:=Schema.find(w._act(w.doc.book).events,id)
	var branch:=Schema.find(cue.get("routes",[]),rid)
	if cue.is_empty() or cue.has("link"): return
	face_mode=""
	adding=id if rid=="" else ""
	active=rid
	group=category(branch.get("when",{}).get("kind","action"))
	field=part
	advanced=false
	w.edit_cue(id,"new_route" if rid=="" else rid)

func _show(w,part:String) -> void:
	field=part
	w.props.get_parent().scroll_vertical=0
	w._inspect("event")
	Art.reveal(w.props)

func _category(w,tab:String) -> void:
	group=tab
	_show(w,"verb")

func _flow(w) -> HFlowContainer:
	var flow:=HFlowContainer.new()
	flow.add_theme_constant_override("h_separation",6)
	flow.add_theme_constant_override("v_separation",6)
	w.props.add_child(flow)
	return flow

func _pick(w,parent:Control,text:String,cb:Callable,selected:=false,wide:=false) -> Button:
	var btn:Button=w._button(parent,text,cb,selected)
	if w.graph.visible:
		if wide: w.Ticket.choice(btn,selected)
		else: w.Ticket.tool(btn,selected)
	btn.add_theme_font_size_override("font_size",17)
	btn.mouse_filter=Control.MOUSE_FILTER_PASS
	btn.custom_minimum_size.y=44
	btn.tooltip_text=text
	if wide:
		btn.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		btn.alignment=HORIZONTAL_ALIGNMENT_LEFT
	else:
		btn.clip_text=true
		btn.custom_minimum_size.x=clampf(text.length()*18+24,64,230)
	return btn

func _choose_kind(w,b:Dictionary,cue:Dictionary,route:Dictionary,kind:String) -> void:
	if route.is_empty():
		adding=""
		w.add_route(cue.id,kind)
		return
	face_mode=""
	var c:Dictionary=route.when
	if c.kind==kind:
		_show(w,"target" if TARGETS.has(kind) else "next" if kind in SIMPLE else "details")
		return
	var previous:=c.duplicate(true)
	field="target" if TARGETS.has(kind) else "next"
	if kind not in SIMPLE: field="details"
	w._change_condition(b,cue,c,kind)
	if c.has("role") and previous.has("role"): c.role=previous.role
	if TARGETS.has(kind) and previous.has("ref") and not Schema.find(rows(b,w._act(b),kind),previous.ref).is_empty(): c.ref=previous.ref
	w.doc.commit(b)

func _verbs(w,b:Dictionary,cue:Dictionary,route:Dictionary) -> void:
	w._label(w.props,"什么时候继续？",w.GOLD,20)
	var tabs:=_flow(w)
	for tab in GROUPS:
		var btn:=_pick(w,tabs,tab,_category.bind(w,tab),tab==group)
		btn.custom_minimum_size.x=55
		btn.add_theme_font_size_override("font_size",15)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	w.props.add_child(grid)
	for kind in GROUPS[group]:
		var label:String=VERBS.get(kind,KINDS[kind])
		if kind in ["take_prop","hold_prop","lift_prop"]: label+="道具"
		if kind=="each": label="分别完成"
		if kind=="hand_prop": label="持物手势"
		var btn:=_pick(w,grid,label,_choose_kind.bind(w,b,cue,route,kind),route.get("when",{}).get("kind")==kind,true)
		btn.alignment=HORIZONTAL_ALIGNMENT_CENTER
		btn.custom_minimum_size.y=54
		if w.graph.visible: Art.unfold(btn,grid.get_child_count()*0.033)

func _set_ref(w,b:Dictionary,c:Dictionary,prop:String,id:String) -> void:
	c[prop]=id
	var route:=Schema.find(Schema.find(w._act(b).events,w.key).routes,active)
	if not route.get("to","").is_empty() and (not TARGETS.has(c.kind) or c.get("ref","")!=""):
		w.doc.commit(b)
		w.close_panel()
		return
	if prop=="role" and TARGETS.has(c.kind) and c.get("ref","")=="": field="target"
	else: field="next"
	w.doc.commit(b)
	_show(w,field)

func _mode(w,value:String) -> void:
	face_mode=value
	_show(w,"target")

func _choose_mood(w,b:Dictionary,c:Dictionary,mood:String) -> void:
	_set_ref(w,b,c,"ref",mood_asset(b,mood))

static func mood_asset(b:Dictionary,mood:String) -> String:
	# Each reference keeps its own choice. Never overwrite a shared face asset.
	var id:=""
	for asset in b.assets:
		if asset.kind=="face" and asset.data=={"builtin":mood} and not asset.has("link"):
			id=asset.id
			break
	if id.is_empty():
		id=Schema.uid("face")
		b.assets.append({"kind":"face","id":id,"name":mood,"data":{"builtin":mood}})
	return id

func _faces(w,b:Dictionary,c:Dictionary,r:Dictionary,items:Array) -> void:
	var selected:=Catalog.expand(Schema.find(items,c.get("ref","")))
	if face_mode=="" and not selected.is_empty(): face_mode="mood" if selected.has("mood") else "fixed"
	var row:HBoxContainer=w._row(w.props)
	for mode in ["mood","fixed"]:
		var btn:=_pick(w,row,"笼统表情" if mode=="mood" else "固定表情",_mode.bind(w,mode),face_mode==mode,true)
		btn.alignment=HORIZONTAL_ALIGNMENT_CENTER
	if face_mode=="":
		w._label(w.props,"笼统：只看情绪，如微笑、难过。",w.GOLD,16)
		w._label(w.props,"固定：演员对照蓝色虚影摆五官。",w.MINT,16)
	elif face_mode=="mood":
		w._label(w.props,"选情绪，五官可以自由发挥",w.GOLD,16)
		var grid:=GridContainer.new()
		grid.columns=3
		w.props.add_child(grid)
		for mood in Catalog.Legacy.MOODS:
			var btn:=_pick(w,grid,mood,_choose_mood.bind(w,b,c,mood),selected.get("mood")==mood,true)
			btn.alignment=HORIZONTAL_ALIGNMENT_CENTER
	else:
		w._label(w.props,"特写会显示蓝色虚影",w.MINT,16)
		_pick(w,w.props,"＋ 摆一个新表情",w._make_condition_asset.bind("face",r,[]),false,true)
		for item in items:
			if not Catalog.expand(item).has("mood"):
				_pick(w,w.props,item.name,_set_ref.bind(w,b,c,"ref",item.id),item.id==c.get("ref",""),true)

func _dest(w,b:Dictionary,r:Dictionary,id:String) -> void:
	r.to=id
	if id!="@end": r.erase("winners")
	w.doc.commit(b)
	if id!="@end" or b.roles.size()==1: w.close_panel()

func _next(w,b:Dictionary,cue:Dictionary,r:Dictionary) -> void:
	w._label(w.props,"接下来演什么？",w.GOLD,20)
	if r.to=="": _pick(w,w.props,"＋ 写下一段",w.continue_story.bind(cue.id,r.id),true,true)
	elif w.graph.visible:
		var actions:=_flow(w)
		if w.story.locations.has(r.to): _pick(w,actions,"查看下一段",w._locate.bind(r.to))
		_pick(w,actions,"断开连线",_dest.bind(w,b,r,"")).add_theme_color_override("font_color",Palette.ROSE)
	var exits:=_flow(w)
	for exit in w.Graph.EXITS:
		_pick(w,exits,w.Graph.EXITS[exit],_dest.bind(w,b,r,exit),r.to==exit)
	if r.to=="@end" and r.mode=="jump" and (b.roles.size()>1 or r.has("winners")):
		w._winner_choices(b,r)
	var list:=VBoxContainer.new()
	if w.story.locations.size()>6:
		var search:=LineEdit.new()
		search.placeholder_text="搜索幕名或段落"
		search.custom_minimum_size.y=42
		w.props.add_child(search)
		search.text_changed.connect(func(value):
			for item in list.get_children(): item.visible=value.strip_edges() in item.tooltip_text)
	w.props.add_child(list)
	for part in b.acts:
		for dest in part.events:
			var label:String=part.name+"  /  "+dest.name
			if dest.id==cue.id: label+="（重复本段）"
			_pick(w,list,label,_dest.bind(w,b,r,dest.id),r.to==dest.id,true)
	if r.to!="" and not w.graph.visible: _pick(w,w.props,"暂不连接",_dest.bind(w,b,r,""),false,true).flat=true

func draw(w,b:Dictionary,cue:Dictionary,r:Dictionary) -> void:
	if r.is_empty():
		_verbs(w,b,cue,r)
		return
	var c:Dictionary=r.when
	if active!=r.id:
		face_mode=""
		active=r.id
		field="target" if TARGETS.has(c.kind) else "details" if c.kind not in SIMPLE else "verb"
		group=category(c.kind)
		advanced=false
	var act:Dictionary=w._act(b)
	var simple:bool=c.kind in SIMPLE
	var sentence:=_flow(w)
	var parts:=words(b,act,c) if simple else {"verb":KINDS.get(c.kind,"条件")}
	for part in parts:
		_pick(w,sentence,parts[part],_show.bind(w,part),field==part)
	if not simple and field=="next": _pick(w,w.props,"编辑条件",_show.bind(w,"details"),false,true)
	var label:String=w.Graph.EXITS.get(r.to,w.story.locations.get(r.to,"选择下一段"))
	var prefix:String={"insert":"插入","parallel":"同时"}.get(r.mode,"然后")
	_pick(w,w.props,prefix+"  →  "+label,_show.bind(w,"next"),field=="next",true)
	w.props.add_child(HSeparator.new())
	if field=="verb": _verbs(w,b,cue,r)
	elif field=="actor":
		w._label(w.props,"谁来演？",w.GOLD,20)
		var cast:=_flow(w)
		for actor in b.roles: _pick(w,cast,actor.name,_set_ref.bind(w,b,c,"role",actor.id),c.get("role","")==actor.id)
		_pick(w,cast,"任意演员",_set_ref.bind(w,b,c,"role",""),c.get("role","")=="")
	elif field=="target" and c.kind=="face":
		_faces(w,b,c,r,rows(b,act,"face"))
	elif field=="target" and TARGETS.has(c.kind):
		w._label(w.props,"选择"+TARGETS[c.kind],w.GOLD,20)
		var items:=rows(b,act,c.kind)
		for item in items:
			var title:String=item.name
			if c.kind=="voice": title+="   "+"".join(item.data.get("words",[]))
			_pick(w,w.props,title,_set_ref.bind(w,b,c,"ref",item.id),item.id==c.get("ref",""),true)
		if c.kind in ["action","face"]: _pick(w,w.props,"＋ 制作新"+TARGETS[c.kind],w._make_condition_asset.bind(c.kind,r,[]),false,true)
		elif c.kind=="voice": _pick(w,w.props,"＋ 写一句新台词",w._line_for_condition.bind(b,c),false,true)
		else: _pick(w,w.props,"＋ 去舞台摆放道具",w._switch_view.bind(true),false,true)
	elif field=="next": _next(w,b,cue,r)
	if (not simple and field=="details") or (c.kind=="timeout" and field!="verb"):
		w._condition(b,cue,r,c,0,[],false)
	elif field=="verb" and not simple:
		_pick(w,w.props,"返回当前条件",_show.bind(w,"details"),false,true)
	w.props.add_child(HSeparator.new())
	var foot:HBoxContainer=w._row(w.props)
	_pick(w,foot,"收起设置" if advanced else "更多设置",func(): advanced=not advanced; _show(w,field)).flat=true
	_pick(w,foot,"删除分支",func(): w._ask("删除这条分支？",func(): cue.routes.erase(r); w.doc.commit(b); w.close_panel())).flat=true
	if advanced:
		w._branch_options(b,r)
		if c.kind in ["action","face","hold_prop","lift_prop"]: w._hold_time(b,c)
