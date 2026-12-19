extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const Practice=preload("res://workshop/core/rehearsal.gd")
const Local=preload("res://workshop/core/local_trial.gd")
const Desk=preload("res://workshop/ui/workbench.gd")
var checks:=0
var failures:=0
func check(ok:bool,reason:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(reason)
func _initialize(): run.call_deferred()
func settle():
	for i in 6: await physics_frame
func run():
	var b:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json")).book
	var act:Dictionary=b.acts[0]
	var cue:Dictionary=act.events[0]
	act.opening.props[0].owner=""
	b.variables["到场人数"]=0
	b.rules.append(S.route({"kind":"auto"},"@fail"))
	act.rules.append(S.route({"kind":"auto"},"@fail"))
	cue.routes.append(S.route({"kind":"variable","ref":"到场人数","op":">=","value":2},"thanks"))
	var w=Desk.new()
	root.add_child(w)
	w.doc._adopt(b,"",false)
	w._go(act.id,cue.scene,"scene")
	w._locate(cue.id)
	await settle()
	check(w.graph.cards[cue.id].get_child(cue.routes.size()).text.contains("到场人数"),"variable mistaken for missing asset")
	w._preview("cue")
	await settle()
	check(not is_instance_valid(w.show_host) and w.panel=="local_trial","did not surface missing backstory")
	if w.panel!="local_trial": quit(1);return
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[1])==OK,"capture")
	var menu=w.props.find_children("*","OptionButton",true,false).back()
	var edit=w.props.find_children("*","LineEdit",false,false).back()
	var holder:int=-1
	for index in menu.item_count:
		if menu.get_item_text(index)==S.find(b.roles,"host").name+" · 右手": holder=index
	if holder<0: push_error("missing host hand option");quit(1);return
	menu.select(holder)
	menu.item_selected.emit(holder)
	edit.text_changed.emit("abc")
	w._preview("cue",w.rehearsal.local_draft)
	check(not is_instance_valid(w.show_host) and w.status.text.contains("数字"),"invalid number started a performance")
	edit.text_changed.emit("1")
	for btn in w.props.find_children("*","Button",true,false):
		if btn.text=="开始局部试演": btn.pressed.emit();break
	await settle()
	if not is_instance_valid(w.show_host): push_error(w.status.text);quit(1);return
	var p=w.show_host.play
	check(p.runner.assisted and p.runner.variables["到场人数"]==1,"temporary variable or assisted state missing")
	check(p.ensemble.owner(p.items.glass)=="host" and p.ensemble.jobs.has("host"),"NPC cannot hand over real cup")
	check(not p.runner.finished and p.book.acts[0].events.size()==1,"rules or other events ran")
	p.runner.force_route(cue.routes[0].id)
	check(p.runner.finished and p.runner.result=="end","exited local scope into unselected card")
	w.show_host.leave()
	await settle()
	check(w.doc.book==b and not w.doc.dirty,"premise edited the original")
	var two:=Practice.prepare(b,act.id,{"local_ids":[cue.id,"thanks"]})
	check(two.book.acts[0].events.size()==2 and two.book.acts[0].events[0].routes[0].to=="thanks","selection lost internal edge")
	w._locate(cue.id)
	w.rehearsal.stage_local(w,[cue.id,"thanks"],{})
	await settle()
	var start_menu=w.props.find_children("*","OptionButton",false,false).front()
	start_menu.select(1)
	start_menu.item_selected.emit(1)
	w._preview("cue",w.rehearsal.local_draft)
	await settle()
	if not is_instance_valid(w.show_host): push_error(w.status.text);quit(1);return
	check(w.show_host.play.runner.event_id=="thanks" and not w.show_host.play.runner.finished,"alternate selection entry")
	w.show_host._retry()
	await settle()
	check(w.show_host.play.runner.event_id=="thanks" and w.show_host.play.book.acts[0].events.size()==2,"retry lost custom start")
	w.show_host.leave()
	await settle()
	w._locate(cue.id)
	w.rehearsal.stage_local(w,[cue.id],{})
	for btn in w.props.find_children("*","Button",false,false):
		if btn.text=="按原稿从幕首演起": btn.pressed.emit();break
	await settle()
	if not is_instance_valid(w.show_host): push_error(w.status.text);quit(1);return
	check(w.show_host.play.runner.result=="fail" and w.show_host.play.book.acts[0].events.size()==3 and w.show_host.play.runner.variables["到场人数"]==0,"act start did not restore rules or variables")
	w.show_host.leave()
	await settle()
	var letter:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/telegram.json")).book
	var part:Dictionary=letter.acts[0]
	part.events[0].routes=[S.route({"kind":"voice","ref":"warn","role":"lead"},"@end")]
	var ids:=[part.events[0].id]
	var req:=Local.requirements(letter,part,ids)
	check(req.clues.size()==1,"missing reading prompt")
	if not req.clues.is_empty():
		var temp:=Practice.prepare(letter,part.id,{"local_ids":ids,"seen":{req.clues.keys()[0]:true}})
		var cast:=Local.Opening._actors(temp.book.acts[0].opening)
		check(cast.lead.words.note["车站"] and not Local.Opening._actors(part.opening).lead.has("words"),"temporary memory isolation")
	# A temporary clue changes the speaking options of exactly one actor. It must
	# not manufacture a read event or unlock the same line for another actor.
	var partner:=S.role("旁听者","npc")
	letter.roles.append(partner)
	part.opening.actors.append(S.actor(partner.id,1220))
	var dialogue:=S.find(letter.assets,"warn")
	dialogue.data.erase("role")
	part.events[0].routes.append(S.route({"kind":"voice","ref":"warn","role":partner.id},"@fail"))
	w.doc._adopt(letter,"",false)
	w._go(part.id,part.events[0].scene,"scene")
	w._locate(part.events[0].id)
	await settle()
	w._preview("cue")
	await settle()
	var clues:Array=w.props.find_children("*","CheckBox",false,false)
	check(clues.size()==2,"separate switches for the two actors")
	for toggle in clues:
		if toggle.text.begins_with(S.find(letter.roles,"lead").name+"读过"): toggle.button_pressed=true
	w._preview("cue",w.rehearsal.local_draft)
	await settle()
	if not is_instance_valid(w.show_host): push_error(w.status.text);quit(1);return
	var scene=w.show_host.play
	var lines=preload("res://workshop/core/lines.gd")
	check(lines.unlocked(dialogue.data,"车站",scene.clues) and not lines.unlocked(dialogue.data,"车站",scene.understudy.voice.memories.get(partner.id,{})),"actor clue isolation")
	check(scene.runner.assisted and not scene.runner.finished and scene.moments.is_empty(),"clue generated a fake event")
	scene.accept_utterance("lead",dialogue.data.words,scene.clues)
	await settle()
	check(scene.runner.result=="end" and scene.runner.coverage.is_empty() and not scene.runner.assisted_routes.is_empty(),"temporary clue was credited as a natural pass")
	w.show_host.leave()
	await settle()
	check(w.doc.book==letter and not w.doc.dirty,"clue leaked back to document")
	var original:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json")).book
	var arrival:Dictionary=original.acts[0]
	w.doc._adopt(original.duplicate(true),"",false)
	w._go(arrival.id,arrival.events[0].scene,"scene")
	w._locate(arrival.entry)
	await settle()
	w._preview("cue")
	await settle()
	check(not is_instance_valid(w.show_host) and w.panel=="local_trial","already held cup skipped prop setup")
	if is_instance_valid(w.show_host):
		w.show_host.leave()
		await settle()
	else:
		var picker=w.props.find_children("*","OptionButton",false,false).back()
		check(picker.get_item_text(0).contains("侍者"),"default owner not visible")
		picker.select(1)
		picker.item_selected.emit(1)
		w._preview("cue",w.rehearsal.local_draft)
		await settle()
		if not is_instance_valid(w.show_host): push_error(w.status.text);quit(1);return
		var current=w.show_host.play
		check(current.runner.assisted and current.ensemble.owner(current.items.glass)=="","temporary dropped cup still held")
		check(current.task_caption().contains("目标不可用") and current.task_caption().contains("错过了"),"lost original destination on isolated exit")
		current.runner.retry_act()
		check(current.runner.terminal_route=="" and not current.task_caption().contains("错过了"),"retry carried old destination")
		await settle()
		check(current.runner.assisted_routes.has("empty") and current.runner.coverage.is_empty(),"missing cup should trigger unavailable branch")
		w.show_host.leave()
		await settle()
		check(w.doc.book==original and not w.doc.dirty,"dropping the cup changed the saved opening")
	w.queue_free()
	for i in 20:
		OS.delay_msec(12)
		await process_frame
	print("Workshop local trial: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
