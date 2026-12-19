@tool
extends RefCounted
## 两种作用域共用工作台分支编辑器；只把当前选中的规则展开。
const Schema=preload("res://workshop/core/schema.gd")
var global_scope:=false
var selected:=""

func locate(desk,row:Dictionary) -> void:
	global_scope=row.get("global_rule",false)
	selected=row.rule
	if desk.layout_view.visible: desk._switch_view(false)
	if row.act!="" and row.act!=desk.act_id:
		var act:=Schema.find(desk.doc.book.acts,row.act)
		if not act.is_empty():
			desk._go(act.id,act.scenes[0].id,"rules")
			return
	desk._inspect("rules")

func add(desk,b:Dictionary,act:Dictionary,rows:Array,create_event:=true) -> void:
	var target:=""
	if create_event:
		var part:=Schema.event(desk.scene_id,"观众鼓掌",Vector2(60,120+act.events.size()*200))
		part.effects.append({"kind":"applause"})
		part.routes.append(Schema.route({"kind":"auto"},"@return"))
		act.events.append(part)
		target=part.id
	var cond:={"kind":"fall","role":b.roles[0].id}
	for asset in b.assets:
		if asset.kind=="action":
			cond={"kind":"action","role":b.roles[0].id,"ref":asset.id}
			break
	var rule:=Schema.route(cond,target,"parallel")
	selected=rule.id
	if global_scope and b.acts.size()>1:
		rule.by_act={}
		for other in b.acts:
			if other.id!=act.id: rule.by_act[other.id]=""
	rows.append(rule)
	desk.doc.commit(b)

func show_panel(desk,b:Dictionary,act:Dictionary) -> void:
	var props=desk.props
	var bar=desk._row(props)
	for whole in [false,true]:
		desk._button(bar,"全剧规则" if whole else "本幕规则",func():
			global_scope=whole
			selected=""
			desk._inspect("rules"),whole==global_scope)
	var rows:Array=b.rules if global_scope else act.rules
	desk._label(props,"每幕重新判断" if global_scope else act.name+" · 全幕有效",desk.MINT,16)
	desk._button(props,"＋ 添加反应和掌声事件",add.bind(desk,b,act,rows),true)
	desk._button(props,"＋ 连接已有事件",add.bind(desk,b,act,rows,false))
	if rows.is_empty():
		desk._label(props,"可以随时响应动作，不用切换主线。",desk.MINT,14).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		return
	var current:=Schema.find(rows,selected)
	if current.is_empty():
		current=rows[0]
		selected=current.id
	var options:={}
	for i in rows.size():
		var route:Dictionary=rows[i]
		var label:String=route.get("to","")
		for part in b.acts:
			var target:=Schema.find(part.events,label)
			if not target.is_empty():
				label=target.name
				break
		options[route.id]="%d · %s"%[i+1,desk.Graph.EXITS.get(label,label if label!="" else "待连接")]
	desk._option("选择规则",options,selected,func(id):selected=id;desk._inspect("rules"))
	var index:=rows.find(current)
	var buttons=desk._row(props)
	for delta in [-1,1]:
		if index+delta<0 or index+delta>=rows.size(): continue
		desk._button(buttons,"上移" if delta<0 else "下移",func():
			rows.remove_at(index)
			rows.insert(index+delta,current)
			desk.doc.commit(b))
	var actual:String=current.get("by_act",{}).get(act.id,current.to)
	if actual!="" and not actual.begins_with("@"):
		if b.acts.any(func(a):return not Schema.find(a.events,actual).is_empty()):
			desk._button(buttons,"编辑反应事件",desk._locate.bind(actual))
		else: desk._label(props,"原事件已删除，请重新选择去向。",desk.MINT,14)
	desk._branch(b,{"id":"@rules","routes":rows,"seconds":0,"locals":{}},current)
	if not global_scope: return
	desk._label(props,"逐幕指定去向",desk.MINT,16)
	for part in b.acts:
		var targets:={"@default":"使用上方去向","":"本幕停用"}
		if not current.has("winners") and current.when.kind!="show_timeout":
			for event in part.events: targets[event.id]=event.name
		var chosen:String=current.get("by_act",{}).get(part.id,"@default")
		if not targets.has(chosen): targets[chosen]="去向失效，请重新选择"
		desk._option(part.name,targets,chosen,func(v):
			if not current.has("by_act"): current.by_act={}
			if v=="@default": current.by_act.erase(part.id)
			else: current.by_act[part.id]=v
			if current.by_act.is_empty(): current.erase("by_act")
			desk.doc.commit(b))
