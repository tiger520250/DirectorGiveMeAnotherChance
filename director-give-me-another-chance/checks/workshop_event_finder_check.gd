extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
var failed:=0
var checks:=0
func expect(ok:bool,what:String):
	checks+=1
	if not ok:
		failed+=1
		push_error(what)
func settle():
	for i in 10: await process_frame
func _initialize(): go.call_deferred()
func find_event(d,query:String):
	d._inspect("find_event")
	await settle()
	var search:LineEdit=d.props.get_child(0)
	search.text=query
	search.text_changed.emit(query)
	await settle()
	var results:VBoxContainer=d.props.get_child(2)
	expect(results.get_child_count()==1 and results.get_child(0) is Button,"single event: "+query)
	if results.get_child_count()==1 and results.get_child(0) is Button: results.get_child(0).pressed.emit()
	await settle()
func go():
	var d:=Desk.new()
	root.add_child(d)
	d._load_file("res://checks/support/fixtures/station.json")
	await settle()
	await find_event(d,"别去车站")
	expect(d.act_id=="reply" and d.key=="answer" and d.graph.selected_ids()==["answer"],"cross-act prompt search")
	d._load_file("res://checks/support/fixtures/midnight_ball.json")
	await settle()
	d._inspect("find_event")
	await settle()
	var row=d.props.get_child(1)
	expect(row.get_child(2).visible,"long show missing page navigation")
	row.get_child(2).pressed.emit()
	await settle()
	expect(d.props.get_child(2).get_child_count()==d.doc.book.acts[0].events.size()-24,"page two dropped events")
	d._load_file("res://checks/support/fixtures/silent_ball.json")
	await settle()
	var original:Dictionary=d.doc.book.duplicate(true)
	await find_event(d,"舞曲落幕")
	expect(d.graph.selected_ids()==["review"] and not d.try_event.disabled,"wrong graph selection")
	var card:GraphNode=d.graph.cards.review
	var local=preload("res://workshop/core/local_trial.gd")
	var cond={"kind":"variable","ref":"hits","op":">=","value":6.0}
	expect(d.graph._caption(cond,original.acts[0])=="合拍数 ≥ 6","global score description")
	expect(d.graph._caption(cond,original.acts[0],{"locals":{"hits":3}})=="hits ≥ 6","local variable incorrectly renamed")
	expect(local.display(2.75)=="2.75" and local.display("0.0")=="0.0","decimal or text corrupted")
	var at:Vector2=card.position_offset*d.graph.zoom-d.graph.scroll_offset
	expect(at.y>=40 and at.y<d.graph.size.y-32,"offscreen final event: "+str(at))
	for score in [0,6,0]:
		d.try_event.pressed.emit()
		await settle()
		if d.panel!="local_trial": push_error("no trial settings");quit(1);return
		var field:LineEdit=d.props.find_children("*","LineEdit",false,false).front()
		expect(field.text=="0" and field.virtual_keyboard_type==LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL,"temporary score or keyboard changed")
		if score!=0:
			field.text=str(score)
			field.text_changed.emit(field.text)
		for button in d.props.get_children():
			if button is Button and button.text=="开始局部试演": button.pressed.emit();break
		await settle()
		if not is_instance_valid(d.show_host): push_error(d.status.text);quit(1);return
		var play=d.show_host.play
		var hint=d.show_host._describe({"condition":cond,"matched":score>=6})
		expect(hint.contains("合拍数至少6（当前：%d）"%score),"trial condition lacks score: "+hint)
		expect(play.runner.finished and play.task_caption().contains("月下华尔兹" if score==6 else "掌灯谢幕"),"wrong ending at score "+str(score)+": "+play.task_caption())
		expect(play.runner.assisted==(score==6),"wrong assistance flag")
		d.show_host.leave()
		await settle()
		expect(original==d.doc.book,"score changed the original")
	d.queue_free()
	await settle()
	print("Event finder: ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)
