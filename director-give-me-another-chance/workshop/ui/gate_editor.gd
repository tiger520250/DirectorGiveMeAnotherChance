@tool
extends RefCounted
## 选择时先浏览完整训练库，落笔时只把选中的素材写进剧本。
const Spec=preload("res://workshop/core/challenge_gates.gd")
const Catalog=preload("res://workshop/assets/catalog.gd")
const Schema=preload("res://workshop/core/schema.gd")
const Stamp=preload("res://workshop/ui/gate_stamp.gd")
const Ticket=preload("res://workshop/ui/ticket_print.gd")
const KINDS={"action":"动作","face":"表情","line":"口令"}

static func show_steps(desk,b:Dictionary,gate:Dictionary) -> void:
	var ids:=Spec.refs(gate)
	var head=desk._row(desk.props)
	desk._label(head,"依次完成后开门",desk.GOLD,17)
	if ids.size()<Spec.MAX_STEPS and gate.ref!="":
		var add=desk._button(head,"＋ 下一步",pick.bind(desk,b,gate,ids.size(),"action"))
		Ticket.tool(add,true)
		add.custom_minimum_size.y=39
	for i in ids.size():
		var row=desk._row(desk.props)
		var asset:=Schema.find(b.assets,ids[i])
		var kind:String=asset.get("kind","action")
		var warning:=Spec.asset_issue(asset)
		var title:String="选择要求" if warning!="" else ("说「"+"".join(asset.data.words)+"」" if kind=="line" else asset.name)
		var button=desk._stage_tool(row,"%02d   %s  ›"%[i+1,title],pick.bind(desk,b,gate,i,kind if KINDS.has(kind) else "action"),warning!="")
		button.name="Goal%d"%i
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text="更换第 %d 步 · "%(i+1)+(warning if warning!="" else Spec.caption(asset))
		if i>0:
			var up=desk._button(row,"↑",_move.bind(desk,b,gate,i))
			up.tooltip_text="上移一步"
			Ticket.tool(up)
		if ids.size()>1:
			var remove=desk._button(row,"×",_remove.bind(desk,b,gate,i))
			remove.tooltip_text="移除这一步"
			Ticket.tool(remove)
		if warning!="" and ids[i]!="": desk._label(desk.props,warning,Color("ffb48e"),14)

static func _move(desk,b:Dictionary,gate:Dictionary,index:int) -> void:
	var ids:=Spec.refs(gate)
	var previous=ids[index-1]
	ids[index-1]=ids[index]
	ids[index]=previous
	Spec.set_refs(gate,ids)
	desk.doc.commit(b)

static func _remove(desk,b:Dictionary,gate:Dictionary,index:int) -> void:
	var ids:=Spec.refs(gate)
	ids.remove_at(index)
	Spec.set_refs(gate,ids)
	desk.doc.commit(b)

static func _select(desk,b:Dictionary,gate:Dictionary,index:int,asset:Dictionary) -> void:
	if not asset.has("id"):
		asset.id=Schema.uid(asset.kind)
		b.assets.append(asset)
	var ids:=Spec.refs(gate)
	if index==ids.size(): ids.append(asset.id)
	elif ids[index]==asset.id:
		desk._inspect("layout")
		return
	else: ids[index]=asset.id
	Spec.set_refs(gate,ids)
	desk.doc.commit(b)

static func bind_created(b:Dictionary,route:String,asset:Dictionary) -> bool:
	var address=JSON.parse_string(route.trim_prefix("@gate:"))
	if not address is Array or address.size()!=5 or asset.kind!=address[2]: return false
	var act:=Schema.find(b.acts,address[0])
	var gate:=Schema.find(act.get("opening",{}).get("gates",[]),address[1])
	if gate.is_empty() or Spec.refs(gate)!=address[3]: return false
	var ids:=Spec.refs(gate)
	var index:=int(address[4])
	if index<0 or index>ids.size() or index>=Spec.MAX_STEPS: return false
	if index==ids.size(): ids.append(asset.id)
	else: ids[index]=asset.id
	Spec.set_refs(gate,ids)
	return true

static func pick(desk,b:Dictionary,gate:Dictionary,index:int,kind:String) -> void:
	var panel:Control=desk.props
	desk._clear(panel)
	panel.get_parent().scroll_vertical=0
	var head=desk._row(panel)
	Ticket.tool(desk._button(head,"‹ 返回",desk._inspect.bind("layout")))
	desk._label(head,"第 %d 步  ·  选择要求"%(index+1),desk.GOLD,17)
	var tabs=desk._row(panel)
	for k in KINDS:
		desk._stage_tool(tabs,KINDS[k],pick.bind(desk,b,gate,index,k),kind==k)
	var ids:=Spec.refs(gate)
	var current:String=ids[index] if index<ids.size() else ""
	var builtins:={}
	var own:=[]
	for asset in b.assets:
		if asset.kind!=kind or Spec.asset_issue(asset)!="": continue
		if kind!="line" and asset.data.has("builtin") and asset.data.size()==1:
			if not builtins.has(asset.data.builtin) or asset.id==current: builtins[asset.data.builtin]=asset
		else: own.append(asset)
	if kind=="line":
		var row=desk._row(panel)
		var text:=LineEdit.new()
		text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		text.placeholder_text="用空格分词，如 让我 过去"
		Ticket.ruled(text)
		row.add_child(text)
		var save:=func():
			var words:=preload("res://workshop/core/lines.gd").split(text.text)
			var line:={"kind":"line","name":"".join(words),"data":{"words":words}}
			var warning:=Spec.asset_issue(line)
			if warning!="": desk._note(warning,true);return
			for other in own:
				if other.data.words==words: line=other;break
			_select(desk,b,gate,index,line)
		Ticket.tool(desk._button(row,"采用",save),true)
		text.text_submitted.connect(func(_value):save.call())
	else:
		var ticket:="@gate:"+JSON.stringify([desk.act_id,gate.id,kind,ids,index])
		Ticket.tool(desk._button(panel,"＋ 摆动作" if kind=="action" else "＋ 做表情",desk._make_asset.bind(kind,ticket)))
	if not own.is_empty():
		desk._label(panel,"本剧素材")
		for asset in own:
			var title:String="".join(asset.data.words) if kind=="line" else asset.name
			desk._stage_tool(panel,title,_select.bind(desk,b,gate,index,asset),asset.id==current)
	if kind!="line":
		desk._label(panel,"训练室动作" if kind=="action" else "表情库")
		var grid:=GridContainer.new()
		grid.columns=2
		panel.add_child(grid)
		var names:=Catalog.names(kind)
		for key in names:
			var asset:Dictionary=builtins.get(key,{"kind":kind,"name":names[key],"data":{"builtin":key}})
			var active:bool=asset.get("id")==current
			var btn=desk._stage_tool(grid,asset.name,_select.bind(desk,b,gate,index,asset),active)
			btn.name="Pick_"+key
			btn.tooltip_text=asset.name
			btn.add_theme_font_size_override("font_size",15)
			for state in ["normal","hover","pressed","hover_pressed"]: btn.get_theme_stylebox(state).content_margin_left=44
			btn.alignment=HORIZONTAL_ALIGNMENT_LEFT
			Stamp.new(asset).stamp(btn,active)
	desk.Art.reveal(panel)
