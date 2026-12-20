extends Node
## Shared presentation host for workshop previews and local performances.
const Theatre = preload("res://theatre/theatre.tscn")
const Driver = preload("res://workshop/runtime/performance.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Storage = preload("res://workshop/core/preview_exchange.gd")
const Labels := {"bag":"挎包","door":"入口门","area":"进入区域","each":"分别完成","auto":"立即","timeout":"事件时间到","show_timeout":"整场时间到","hand_prop":"持物手势","close_to":"走近演员","support":"伸手扶肩","hold_prop":"持有","lift_prop":"抬离支撑面","take_prop":"拿起","action":"动作","face":"表情","voice":"说出","aside":"说了别的话","noise":"发出杂声","detail":"特写","read":"阅读","fall":"摔倒","variable":"变量","result":"执行结果","all":"全部满足","any":"任意满足","not":"不满足","sequence":"按顺序"}
signal closed
var stage
var play: Driver
var gui := CanvasLayer.new()
var toolbar := HBoxContainer.new()
var debug_panel := PanelContainer.new()
var info := Label.new()
var headline := Label.new()
var pause_button: Button
var moves:HBoxContainer
var camera:OptionButton
var auto_inspector:=false
var dock_button:Button
var inspector_left:=false
var jump := OptionButton.new()
var state_key := ""
var next_update := 0.0
var standalone := false
var exiting := false
var was_auto_quit: bool
var request := {}
var return_data:={}
var rehearsal_only:=false
var return_file:=""
var write_panel:ConfirmationDialog
var choices:={}
var write_button:Button
const Practice=preload("res://workshop/core/rehearsal.gd")

func _ready() -> void:
	was_auto_quit = get_tree().auto_accept_quit
	if get_tree().current_scene != self: return
	standalone = true
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--show-ticket="): continue
		var token := arg.trim_prefix("--show-ticket=")
		if not token.is_valid_ascii_identifier() or not token.begins_with("preview_") or token.length()>70: break
		var path := "res://workshop/assets/.exchange/"+token+".show.json"
		var data := Storage.read_file(path)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if not data.get("book") is Dictionary: break
		return_file=path+".return"
		var error := launch(data.book,true,data.get("act",""),data.get("cue",""),data.get("options",{}))
		if error != "":
			push_error(error)
			get_tree().quit(1)
		return
	get_tree().quit(2)

func launch(book: Dictionary, preview: bool, act := "", cue := "", options := {}) -> String:
	request = {"book":{} if options.get("replica",false) else book.duplicate(true),"act":act,"cue":cue,"preview":preview}
	stage = Theatre.instantiate()
	add_child(stage)
	if options.has("audio_enabled"): stage.sound.enabled=options.audio_enabled
	play = Driver.new()
	bill_stage = options.get("bill_stage")
	play.formal = not preview and not options.has("network") and is_instance_valid(bill_stage)
	if preview: play.local_exits = options.get("local_exits",{})
	stage.add_child(play)
	play.preferred_skin=clampi(int(options.get("preferred_skin",stage.skin_index)),0,stage.SKINS.size()-1)
	play.remote_role = options.get("network","")
	play.replica = options.get("replica",false)
	var problem := play.begin(book,preview,act,cue,options.get("role",""))
	if problem != "":
		stage.queue_free()
		get_tree().auto_accept_quit = was_auto_quit
		return problem
	rehearsal_only=preview and options.get("free",false)
	if preview and (options.get("role","")!="" or not options.get("props",{}).is_empty() or not options.get("values",{}).is_empty() or not options.get("seen",{}).is_empty()): play.runner.assisted=true
	play.leave_requested.connect(leave)
	if play.formal:
		play.formal_command.connect(change_scene)
		for unused in [gui, toolbar, debug_panel, info, jump, headline]: unused.free()
		set_process(false)
		set_process_unhandled_input(false)
		return ""
	gui.layer = 100
	add_child(gui)
	gui.add_child(toolbar)
	toolbar.theme=preload("res://workshop/ui/workshop_skin.gd").theme_for(true)
	preload("res://workshop/ui/playbill_art.gd").reveal(toolbar)
	toolbar.position = Vector2(25,3)
	toolbar.add_theme_constant_override("separation",8)
	play.controls = toolbar
	_button(toolbar,"‹ 返回工坊" if preview else "‹ 退出演出",leave)
	if preview:
		pause_button = _button(toolbar,"暂停",_pause)
		_button(toolbar,"重试片段" if not options.get("local_ids",[]).is_empty() else "重试本幕",_retry)
		var inspect:=_button(toolbar,"查看判定",func(): debug_panel.visible = not debug_panel.visible; next_update = 0)
		debug_panel.visibility_changed.connect(func(): inspect.text="收起判定" if debug_panel.visible else "查看判定")
		_setup_debug()
		_setup_writeback()
	else:
		var again := _button(toolbar,"重新演出",_restart)
		debug_panel.free()
		info.free()
		jump.free()
		again.hide()
		if options.has("network"): again.queue_free()
		else: play.concluded.connect(func(_result): again.show())
	headline.add_theme_font_size_override("font_size",20)
	headline.add_theme_color_override("font_color",Color("ffe5ae"))
	headline.add_theme_constant_override("outline_size",6)
	headline.add_theme_color_override("font_outline_color",Color("26152b"))
	if options.has("network") and play.book.mode=="race":
		play.race_view.mount(gui)
		play.race_view.button=_button(toolbar,"观战对手",func(): play.race_view.switch(not play.race_view.watching))
		play.race_view.button.hide()
	toolbar.add_child(headline)
	return ""

func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(88,38)
	preload("res://workshop/ui/workshop_skin.gd").button(button,text.begins_with("‹"),6)
	preload("res://workshop/ui/playbill_art.gd").bind_button(button)
	button.pressed.connect(func(): stage.sound.cue("paper" if text.begins_with("重") else "tick",1.0,-5.0))
	button.add_theme_font_size_override("font_size",19)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _place_inspector() -> void:
	if not debug_panel.is_inside_tree(): return
	var bounds:=debug_panel.get_viewport_rect().size
	var extent:=debug_panel.size.max(debug_panel.get_combined_minimum_size())
	var right:=maxf(0.0,bounds.x-extent.x-25.0)
	debug_panel.position=Vector2(minf(25.0,right) if inspector_left else right,clampf(bounds.y-extent.y-16.0,55.0,112.0))

func _swap_inspector() -> void:
	inspector_left=not inspector_left
	dock_button.text="移到右侧" if inspector_left else "移到左侧"
	_place_inspector()

var force_button: Button

func _setup_debug() -> void:
	gui.add_child(debug_panel)
	play.inspector = debug_panel
	debug_panel.resized.connect(_place_inspector)
	debug_panel.visibility_changed.connect(_place_inspector)
	get_viewport().size_changed.connect(_place_inspector)
	debug_panel.theme=toolbar.theme
	var card:=preload("res://workshop/ui/workshop_skin.gd").surface(13)
	debug_panel.add_theme_stylebox_override("panel",card)
	debug_panel.hide()
	var box := VBoxContainer.new()
	debug_panel.add_child(box)
	var dock_row:=HBoxContainer.new()
	box.add_child(dock_row)
	if play.book.roles.size()>1:
		camera=OptionButton.new()
		camera.name="FollowPerformer"
		camera.fit_to_longest_item=false
		camera.custom_minimum_size.y=40
		camera.add_item("镜头 · 跟随自己")
		for person in play.book.roles: camera.add_item("镜头 · "+person.name)
		camera.item_selected.connect(func(i):
			var id:String="" if i==0 else play.book.roles[i-1].id
			play.follow_performer(id))
		camera.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		dock_row.add_child(camera)
	else:
		var caption:=Label.new()
		caption.text="试演判定"
		caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		dock_row.add_child(caption)
	dock_button=_button(dock_row,"移到左侧",_swap_inspector)
	dock_button.name="SwapInspector"
	_button(dock_row,"收起",debug_panel.hide)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(389,235)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	info.add_theme_color_override("font_color",Color("ffebc6"))
	box.add_child(scroll)
	info.custom_minimum_size.x = 362
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size",18)
	info.add_theme_constant_override("line_spacing",6)
	scroll.add_child(info)
	jump.fit_to_longest_item = false
	box.add_child(jump)
	force_button = _button(box,"强制走此分支 · 标为辅助试演",_force)
	jump.hide()
	force_button.hide()
	if play.remote_role=="":
		moves=preload("res://workshop/runtime/preview_moves.gd").new()
		moves.mount(self,box)
	if not play.runner.variables.is_empty():
		var row := HBoxContainer.new()
		box.add_child(row)
		var keys := OptionButton.new()
		keys.fit_to_longest_item = false
		keys.custom_minimum_size.x = 130
		row.add_child(keys)
		var edit := LineEdit.new()
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(edit)
		for key in play.runner.variables:
			keys.add_item(TrialText.variable_label(play.book,key))
			keys.set_item_metadata(keys.item_count-1,key)
		var set_text := func(i):
			var value = play.runner.variables[keys.get_item_metadata(i)]
			edit.text = TrialText.display(value)
			edit.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL if value is float or value is int else LineEdit.KEYBOARD_TYPE_DEFAULT
		keys.item_selected.connect(set_text)
		set_text.call(0)
		_button(row,"试改",func():
			var key:String = keys.get_item_metadata(keys.selected)
			var value = play.runner.variables[key]
			var text := edit.text.strip_edges()
			if value is bool:
				if text not in ["开","关","true","false","0","1"]:
					edit.text=""
					edit.placeholder_text="填开或关"
					return
				value = text in ["开","true","1"]
			elif value is String: value = edit.text
			else:
				if not text.is_valid_float() or not is_finite(text.to_float()):
					edit.text=""
					edit.placeholder_text="请填数字"
					return
				value = text.to_float()
			play.runner.debug_set(key,value)
			next_update = 0)

func _pause() -> void:
	play.runner.paused = not play.runner.paused
	pause_button.text = "继续" if play.runner.paused else "暂停"
	write_button.visible=play.runner.paused
	if moves: moves.refresh()
	if play.runner.paused:
		auto_inspector=moves!=null and play.ensemble.actors.size()>1 and not debug_panel.visible
		if auto_inspector: debug_panel.show()
	elif auto_inspector:
		debug_panel.hide()
		auto_inspector=false
	stage.pointer.cancel(not play.ensemble.performances.has(play.input_role()))
	stage.process_mode = PROCESS_MODE_DISABLED if play.runner.paused else PROCESS_MODE_INHERIT
	next_update = 0

func _retry() -> void:
	if play.runner.paused: _pause()
	play.retry()
	next_update = 0

func _restart() -> void:
	play.act = {}
	play.runner.start(play.book)
	toolbar.get_child(1).hide()
	next_update = 0

# 两座舞台共用 House 的帷幕。直到开幕完毕才让演员、道具和首段计时运行。
var bill_stage
var changing := false

func _curtain(value: float, theatre) -> void:
	theatre.wipe = value
	theatre._refresh_curtain()

func change_scene(command: String) -> void:
	if changing or exiting: return
	changing = true
	var outgoing = bill_stage if command == "open" else stage
	var incoming = bill_stage if command == "menu" else stage
	stage.pointer.cancel()
	stage.process_mode = PROCESS_MODE_DISABLED
	stage.sound.stream_paused = true
	if command == "open":
		stage.hide()
	outgoing.sound.cue("curtain")
	var tween := create_tween()
	tween.tween_method(_curtain.bind(outgoing), 0.0, 0.5, 0.37)
	tween.tween_callback(func():
		outgoing.hide()
		if command == "restart":
			stage._intermit(false)
			play.stop_audio()
			play.act = {}
			play.runner.start(play.book)
			stage.sound.stream_paused = true
		_curtain(0.5, incoming)
		incoming.show())
	tween.tween_method(_curtain.bind(incoming), 0.5, 1.0, 0.37)
	tween.tween_callback(func():
		changing = false
		if command == "menu":
			leave()
			return
		stage.process_mode = PROCESS_MODE_INHERIT
		stage.sound.stream_paused = false)

func _force() -> void:
	if play.runner.finished or jump.selected < 0: return
	play.runner.force_route(jump.get_item_metadata(jump.selected))
	next_update = 0

const TrialText=preload("res://workshop/core/local_trial.gd")

func _describe(test: Dictionary, indent := "", cue:Dictionary={}) -> String:
	var spec: Dictionary = test.condition
	var item: String = spec.get("ref",spec.get("key",""))
	if spec.kind=="variable":
		var op:String={"==":"等于","!=":"不等于",">=":"至少","<=":"至多",">":"大于","<":"小于"}.get(spec.get("op","=="),"等于")
		var line:String=indent+("✓ " if test.matched else "· ")+TrialText.variable_label(play.book,item,cue)+op+TrialText.display(spec.get("value",true))
		if test.get("reason","")=="missing_variable": return line+"（未设置）"
		if not cue.get("locals",{}).has(item) and play.runner.variables.has(item): line+="（当前："+TrialText.display(play.runner.variables[item])+"）"
		return line
	var asset := Schema.find(play.book.assets,item)
	var label: String = asset.get("name",Schema.find(play.opening.stage.props,item).get("name",item))
	if spec.kind=="detail" and play.items.has(item):
		var data = play.items[item].definition
		label+=" · "+str(spec.get("game",data.action_label))
	if spec.kind=="bag": label+=" · "+str({"opened":"打开特写","completed":"取出道具","cancelled":"中途退出"}.get(spec.get("value","completed"),""))
	if spec.kind=="door": label=Schema.find(play.act.opening.get("doors",[]),item).get("name","未绑定")+" · "+str({"opened":"进入特写","completed":"推开门","cancelled":"中途退出"}.get(spec.get("value","completed"),""))
	if spec.kind=="area":
		var zone:=Schema.find(play.act.opening.get("areas",[]),item)
		var part_name:String=preload("res://workshop/core/areas.gd").PARTS.get(zone.get("part",""),"")
		label=zone.get("name","未绑定区域")+" · "+part_name
	var who: String = Schema.find(play.book.roles,spec.get("role","")).get("name","")
	if spec.kind=="result": label=str({"success":"完成","deviated":"录制偏离","interrupted":"被打断","busy":"正忙","unavailable":"目标不可用"}.get(spec.get("value","success"),""))+" "+label
	var prefix:="✓ " if test.matched else ("等待：" if spec.kind=="result" else "· ")
	var row := indent+prefix+who+" "+str(Labels.get(spec.kind,spec.kind))+" "+label
	if spec.kind=="sequence" and test.has("step"):
		if test.matched: return row+"  已完成"
		var step:int=test.step
		if test.get("failure","")!="":
			row+="  第%d步"%(int(test.failed_step)+1)+("超时" if test.failure=="step_timeout" else "失误过多")
			if test.locked: return row+"，本次不能重试"
			row+="，已重新开始"
		row+="  第%d/%d步"%[step+1,test.get("children",[]).size()]
		if step>0 and spec.get("seconds",0)>0: row+="  剩 %.1f 秒"%maxf(0.0,spec.seconds-test.waiting)
		if spec.has("mistakes"): row+="  失误 %d/%d"%[test.misses,spec.mistakes]
		if step<test.get("children",[]).size(): row+="\n"+_describe(test.children[step],indent+"    ",cue)
		return row
	if not test.matched:
		if test.reason=="holding": row += "  保持 %.1f / %.1f 秒" % [test.holds.values().max(),spec.seconds]
		elif play.scores.has(item): row += "  "+str(play.scores[item].reason)
		elif test.reason=="unbound_role": row += "  角色未绑定"
		elif test.reason=="unlimited": row += "  未设置限时"
	for child in test.get("children",[]): row += "\n"+_describe(child,indent+"    ",cue)
	return row

func _process(dt: float) -> void:
	if exiting or not is_instance_valid(play) or not play.runner: return
	next_update -= dt
	if next_update>0: return
	next_update = 0.1
	var run := play.runner
	var name_text: String = play._events.get(run.event_id,{}).get("name","")
	headline.text = "  "+name_text.left(18)+"   %.1f 秒" % run.elapsed if play.preview else ""
	if play.preview and run.show_limit>0: headline.text+=" · 全场剩余 %.1f 秒"%run.seconds_left()
	if run.finished: headline.text = "  "+play.task_caption()
	if run.assisted: headline.text += "  ·  辅助试演"
	if play.ensemble.manual!="": headline.text+="  ·  操控："+Schema.find(play.book.roles,play.ensemble.manual).get("name","")
	if not play.preview or not debug_panel.visible: return
	var report := run.debug_state()
	var visited:Dictionary=run.coverage.duplicate()
	visited.merge(run.assisted_routes)
	var lines := PackedStringArray(["  已走过 %d 条分支" % visited.size()])
	if run.finished and play.local_exits.has(run.terminal_route):
		var destination:Dictionary=play.local_exits[run.terminal_route]
		lines.append("  片段结束：%s\n  原稿接「%s」" % [destination.label,destination.next])
	var routes := {}
	for key in play.ensemble.performances:
		var replay=play.ensemble.performances[key]
		lines.append("  %s · 回放 %.1f / %.1f 秒"%[Schema.find(play.book.roles,key).name,replay.time,replay.clip.duration])
	for key in play.ensemble.deviations:
		var at:Dictionary=play.ensemble.deviations[key]
		var names:=["右手","左手","右脚","左脚","右膝","左膝","右肘","左肘","头","胸","胯"]
		lines.append("  %s · %.2f 秒首次偏离：%s"%[Schema.find(play.book.roles,key).name,at.time,names[at.part]])
	for key in play.understudy.reader.waiting:
		lines.append("  %s · %s"%[Schema.find(play.book.roles,key).name,play.understudy.reader.waiting[key]])
	for key in play.understudy.props.notes:
		lines.append("  %s · %s"%[Schema.find(play.book.roles,key).name,play.understudy.props.notes[key]])
	for key in play.understudy.carry.notes:
		lines.append("  %s · %s"%[Schema.find(play.book.roles,key).name,play.understudy.carry.notes[key]])
	for key in play.understudy.voice.notes:
		lines.append("  %s · %s"%[Schema.find(play.book.roles,key).name,play.understudy.voice.notes[key]])
	for key in play.ensemble.jobs:
		var job: Dictionary=play.ensemble.jobs[key]
		var actor_name: String=Schema.find(play.book.roles,key).get("name",key)
		var target_name: String=Schema.find(play.book.roles,job.target).get("name",job.target)
		var state: String={"walk":"走向","reach":"伸手接取：","offer":"递出道具，等候接取：","waiting":"等待空手或恢复："}.get(job.state,job.state)
		var source:String=play._events.get(job.effect.get("event_id",""),{}).get("name","")
		lines.append("  执行中：%s%s%s  %.1f 秒"%[actor_name,state,target_name,job.age])
		if source!="": lines.append("    来自「"+source+"」")
	for key in play.ensemble.last_status:
		var result: String=play.ensemble.last_status[key]
		var reason: String={"success":"完成","busy":"正忙，未接新任务","unavailable":"目标或道具不可用","interrupted":"被打断"}.get(result,result)
		if result=="busy" and play.ensemble.jobs.has(key):
			lines.append("  "+Schema.find(play.book.roles,key).get("name",key)+"正忙，未接另一条指令")
		else: lines.append("  %s · 上次任务%s"%[Schema.find(play.book.roles,key).get("name",key),reason])
	for frame in report.frames:
		if frame.routes.is_empty(): continue
		var event_label: String = play._events.get(frame.event_id,{}).get("name","全局规则")
		var suffix:=" · 挂起" if frame.suspended else (" · 并行" if frame.lane!=0 else "")
		if frame.priority!=0: suffix+=" · 优先级 "+str(snappedf(frame.priority,0.01)).trim_suffix(".0")
		lines.append("  【"+event_label+"】"+suffix)
		if not frame.last_task.is_empty():
			var status:String=frame.last_task.status if frame.last_task.status is String else ""
			var task_name:String=Schema.find(play.book.roles,frame.last_task.role).get("name","")
			var explain:String={"busy":"正忙，未接这条指令","unavailable":"找不到目标或道具","interrupted":"任务被打断","deviated":"回放偏离","success":"任务已完成"}.get(status,"")
			if explain!="": lines.append("    收到结果："+task_name+" · "+explain)
		for row in frame.routes:
			var cue:Dictionary=play._events.get(frame.event_id,{})
			lines.append(_describe(row.test,"  ",cue))
			if not frame.suspended: routes[row.id] = event_label+" · "+_describe(row.test,"",cue).split("\n")[0].substr(2)
	for field in report.variables: lines.append("  "+TrialText.variable_label(play.book,field)+" = "+TrialText.display(report.variables[field]))
	for warning in play.opening.warnings: lines.append("  "+str(warning).replace(":props",":手持道具").replace("：props","：手持道具").replace("：face","：表情").replace("：action","：动作").replace("：words","：已读词语"))
	info.text = "\n".join(lines)
	jump.visible = not run.finished and not routes.is_empty()
	force_button.visible = jump.visible
	var signature := str(routes.keys())
	if state_key != signature:
		state_key = signature
		jump.clear()
		for id in routes:
			jump.add_item(routes[id])
			jump.set_item_metadata(jump.item_count-1,id)

func _unhandled_input(event: InputEvent) -> void:
	if not exiting and is_instance_valid(stage) and not stage.detail.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		leave()

func leave() -> void:
	if exiting: return
	if play.preview and not rehearsal_only:
		return_data["report"]={"natural":play.runner.coverage.duplicate(),"assisted":play.runner.assisted_routes.duplicate(),"id":play.book.id}
	if standalone and return_file!="" and not return_data.is_empty():
		if Storage.write_file(return_file,return_data)!=OK:
			headline.text="无法写回，请检查目录权限"
			return
	exiting = true
	if is_instance_valid(bill_stage):
		_curtain(1.0, bill_stage)
		bill_stage.sound.enabled = stage.sound.enabled
	play.stop_audio()
	stage.process_mode = PROCESS_MODE_DISABLED
	get_tree().auto_accept_quit = was_auto_quit
	if standalone: get_tree().quit()
	else:
		closed.emit()
		queue_free()

func _setup_writeback() -> void:
	write_panel=ConfirmationDialog.new()
	gui.add_child(write_panel)
	write_panel.theme=toolbar.theme
	write_panel.title="写回所选项目并返回工坊"
	write_panel.ok_button_text="写回并返回"
	write_panel.cancel_button_text="继续试演"
	var list:=VBoxContainer.new()
	write_panel.add_child(list)
	for field in Practice.FIELDS:
		if field=="variables" and play.book.variables.is_empty(): continue
		var box:=CheckBox.new()
		box.text=Practice.FIELDS[field]
		box.custom_minimum_size=Vector2(340,46)
		box.add_theme_font_size_override("font_size",20)
		list.add_child(box)
		choices[field]=box
		box.toggled.connect(func(_on): write_panel.get_ok_button().disabled=not choices.values().any(func(c): return c.button_pressed and not c.disabled))
	write_panel.confirmed.connect(_write_selected)
	write_button=_button(toolbar,"写回开场…",func():
		write_panel.title="写回开场 · "+Schema.find(play.book.roles,play.input_role()).get("name",play.input_role())
		for key in choices:
			choices[key].button_pressed=false
			choices[key].disabled=(key in ["x","action","face"] and not play.stage.pointer.body.visible) or (key=="items" and play.items.is_empty())
		write_panel.get_ok_button().disabled=true
		write_panel.popup_centered_clamped(Vector2i(430,360)))
	write_button.hide()

func _write_selected() -> void:
	if not play.preview or not play.runner.paused: return
	var fields:=choices.keys().filter(func(key): return choices[key].button_pressed and not choices[key].disabled)
	if fields.is_empty(): return
	var data:=Practice.collect(play,fields)
	return_data=data
	leave()
