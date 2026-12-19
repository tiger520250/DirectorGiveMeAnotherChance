@tool
extends RefCounted
## An exit compiles into an ordinary area branch. No extra runtime state.
const Schema=preload("res://workshop/core/schema.gd")

static func connect_cues(act:Dictionary, zone_id:String, source_id:String, target_id:String, role_id:String) -> String:
	if act.is_empty(): return "请重新选择幕"
	var zone:=Schema.find(act.opening.get("areas",[]),zone_id)
	var source:=Schema.find(act.events,source_id)
	var target:=Schema.find(act.events,target_id)
	if zone.is_empty() or zone.get("finish",false): return "请选择剧情区域"
	if source.is_empty() or target.is_empty() or source.scene==target.scene: return "请选择另一场的事件"
	for route in source.routes:
		var condition:Dictionary=route.when
		if condition.kind!="area" or condition.get("ref","")!=zone_id: continue
		var other:String=condition.get("role","")
		if role_id==other or other=="" or role_id=="": return "已有相同区域的分支，请在出发事件里调整"
	source.routes.append(Schema.route({"kind":"area","ref":zone_id,"role":role_id,"seconds":0.0},target_id))
	return ""

static func show_options(desk, act:Dictionary, zone:Dictionary) -> void:
	if zone.get("finish",false): return
	var sources:={}
	var targets:={}
	for cue in act.events:
		if cue.scene==desk.scene_id: sources[cue.id]=cue.name
		else:
			var scene:=Schema.find(act.scenes,cue.scene)
			targets[cue.id]=scene.get("name","未知场次")+" · "+cue.name
	var uses := 0
	var actors:Dictionary = desk._names(desk.doc.book.roles)
	desk._label(desk.props,"走进这个框，会发生什么？",desk.MINT,16)
	for cue in act.events:
		for route in cue.routes:
			if route.when.kind!="area" or route.when.get("ref","")!=zone.id: continue
			var target:=Schema.find(act.events,route.to)
			var scene:=Schema.find(act.scenes,cue.scene)
			var who:String=actors.get(route.when.get("role",""),"任意演员")
			var seconds:=float(route.when.get("seconds",0))
			var stay:="停留 %g 秒"%seconds if seconds>0 else "进入"
			var destination:String=target.get("name",{"@end":"谢幕","@fail":"失败"}.get(route.to,"查看分支"))
			var row:Button=desk._button(desk.props,"在「%s · %s」时\n%s%s → %s"%[scene.get("name",""),cue.name,who,stay,destination],desk._locate.bind(cue.id))
			row.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			row.alignment=HORIZONTAL_ALIGNMENT_LEFT
			uses+=1
	var hint:Label=desk._label(desk.props,"点上面的记录，查看对应剧情分支。" if uses else "还没有直接使用本区的走位分支。",desk.GOLD,14)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	if sources.is_empty() or targets.is_empty(): return
	var toggle:=Button.new()
	toggle.text="＋ 新增跨场走位"
	toggle.custom_minimum_size.y=44
	desk.props.add_child(toggle)
	var first:int=desk.props.get_child_count()
	var cast:={"":"任意演员"}
	cast.merge(desk._names(desk.doc.book.roles))
	var pick:={"from":desk.key if sources.has(desk.key) else sources.keys()[0],"to":targets.keys()[0],"role":""}
	desk._option("仅在这段剧情中判定",sources,pick.from,func(value): pick.from=value)
	desk._option("进入者",cast,"",func(value): pick.role=value)
	desk._option("进入后转到",targets,pick.to,func(value): pick.to=value)
	var link:Button=desk._button(desk.props,"＋ 连接到另一场",func():
		var draft:Dictionary=desk.doc.book.duplicate(true)
		var section:=Schema.find(draft.acts,act.id)
		if section.is_empty() or (pick.role!="" and Schema.find(draft.roles,pick.role).is_empty()):
			desk._note("角色或幕已变化，请重新选择",true)
			return
		var error:=connect_cues(section,zone.id,pick.from,pick.to,pick.role)
		if error!="":
			desk._note(error,true)
			return
		desk.doc.commit(draft)
		desk._note("出口已连接，可在出发事件中调整分支"))
	link.name="ConnectSceneExit"
	var form:Array=desk.props.get_children().slice(first)
	for control in form: control.hide()
	toggle.pressed.connect(func():
		var expanded:bool=not link.visible
		for control in form: control.visible=expanded
		toggle.text="收起新增选项" if expanded else "＋ 新增跨场走位"
		if expanded: desk.props.get_parent().ensure_control_visible.call_deferred(link))
