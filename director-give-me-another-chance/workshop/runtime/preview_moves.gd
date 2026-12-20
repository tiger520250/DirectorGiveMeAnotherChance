extends HBoxContainer
## 只安装在本地试演。改变运行中实例，不写入开场草稿。
const Gestures=preload("res://workshop/core/gestures.gd")
const Span=preload("res://workshop/core/stage_span.gd")
const Schema=preload("res://workshop/core/schema.gd")
var host:Node
var picker:=OptionButton.new()
var note:=Label.new()
var direct:Button

func mount(view:Node,box:Control) -> void:
	host=view
	box.add_child(self)
	picker.custom_minimum_size=Vector2(176,40)
	picker.fit_to_longest_item=false
	picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	add_child(picker)
	host._button(self,"← 左移",shift.bind(-60.0))
	host._button(self,"右移 →",shift.bind(60.0))
	direct=host._button(self,"接管",take_over)
	direct.name="DirectPerformer"
	picker.item_selected.connect(update_control)
	box.add_child(note)
	note.add_theme_color_override("font_color",Color("f4cc91"))
	note.add_theme_font_size_override("font_size",15)
	refresh()

func refresh() -> void:
	var play=host.play
	visible=play.runner.paused and not play.runner.finished
	note.visible=visible
	picker.clear()
	if not visible: return
	note.text="临时移动，记为辅助试演。"
	for entry in play.opening.stage.actors:
		if not play.ensemble.actors.has(entry.role): continue
		picker.add_item("演员 · "+Schema.find(play.book.roles,entry.role).get("name",entry.role))
		picker.set_item_metadata(picker.item_count-1,[true,entry.role])
	for item in play.opening.stage.props:
		if not play.items.has(item.id) or not play.items[item.id].visible: continue
		picker.add_item("道具 · "+item.name)
		picker.set_item_metadata(picker.item_count-1,[false,item.id])
	var focus:String=play.ensemble.manual if play.ensemble.manual!="" else play.role
	for i in picker.item_count:
		if picker.get_item_metadata(i)==[true,focus]: picker.select(i)
	update_control(picker.selected)

func update_control(index:int) -> void:
	var play=host.play
	direct.visible=play.ensemble.actors.size()>1 or play.ensemble.performances.has(play.role)
	var data:Array=picker.get_item_metadata(index) if index>=0 else [false,""]
	var current:String=play.ensemble.manual if play.ensemble.manual!="" else play.role
	var recorded:bool=data[0] and play.ensemble.performances.has(data[1])
	var controlled:bool=data[0] and current==data[1] and not recorded
	direct.disabled=not data[0] or controlled or host.stage.detail.visible
	direct.text="操控中" if controlled else "接管"
	if host.stage.detail.visible: note.text="关闭特写后可切换操控。"
	elif recorded: note.text="接管会打断这段录制，继续后按任务结果判定。"
	elif data[0] and play.ensemble.jobs.has(data[1]):
		var verb:String=play.ensemble.jobs[data[1]].effect.value
		var label:String=Gestures.TASKS.get(verb,Gestures.LABELS.get(verb,"当前任务"))
		note.text="接管会打断「%s」，可能触发剧情分支。"%label
	elif controlled: note.text="点继续后可直接操控。"
	elif data[0] and direct.visible: note.text="接管后点继续，可拖动演员、调整表情或说话。"
	else: note.text="临时移动，记为辅助试演。"

func take_over() -> void:
	if picker.selected<0: return
	var data:Array=picker.get_item_metadata(picker.selected)
	if not data[0] or not host.play.direct_actor(data[1]): return
	if host.camera:
		host.camera.select(0 if host.play.ensemble.manual=="" else host.play.book.roles.find(Schema.find(host.play.book.roles,data[1]))+1)
	update_control(picker.selected)
	note.text="已接管 · 点继续开始操控。"
	host.next_update=0

func shift(dx:float) -> void:
	if picker.selected<0 or not is_finite(dx): return
	var play=host.play
	if not play.preview or not play.runner.paused or play.runner.finished or play.replica or play.remote_role!="": return
	var selected:Array=picker.get_item_metadata(picker.selected)
	var key:String=selected[1]
	var width:=Span.width(play.opening.stage)
	var moving:=[]
	var actor=play.ensemble.actors.get(key) if selected[0] else null
	var center:float
	if selected[0]:
		if not actor or not actor.visible: return
		center=actor.rig.position.x
		for item in play.items.values():
			var points:Array=play.lift.groups.get(item,[])
			if points.any(func(g):return g.role==key):
				if points.any(func(g):return g.role!=key):
					note.text="合抬时请先放下道具。"
					return
				moving.append(item)
			elif (key==play.role and not item.grips.is_empty()) or play.ensemble.owner(item)==key: moving.append(item)
		dx=clampf(center+dx,190.0,width-190.0)-center
	else:
		var prop=play.items.get(key)
		if not prop or not prop.visible: return
		if not prop.grips.is_empty() or play.ensemble.holders.has(prop) or not play.lift.groups.get(prop,[]).is_empty():
			note.text="手中道具请随演员移动。"
			return
		moving.append(prop)
		center=prop.position.x
	for item in moving:
		var margin:float=item.size.x*0.5
		dx=clampf(item.position.x+dx,margin,width-margin)-item.position.x
	if is_zero_approx(dx):
		note.text="已到舞台边缘。"
		return
	if actor: actor.translate_pose(dx)
	for item in moving: item.position.x+=dx
	play.runner.assisted=true
	host.stage._scroll_to(host.stage._camera_goal(center+dx))
	host.next_update=0
	note.text="辅助试演 · 已移至舞台 %.0f%%"%((center+dx)/width*100)
