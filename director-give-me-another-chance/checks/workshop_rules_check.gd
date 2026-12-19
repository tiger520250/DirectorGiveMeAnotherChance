extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const S=preload("res://workshop/core/schema.gd")
const D=preload("res://workshop/core/diagnostics.gd")
const Pack=preload("res://workshop/core/package.gd")
const Run=preload("res://workshop/runtime/runner.gd")
var desk
var count:=0
var errors:=0
func expect(ok:bool,label:String):
	count+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func frames(n:=4):
	for i in n: await process_frame
func click(container,text:String):
	for child in container.find_children("*","Button",true,false):
		if child.text==text:
			child.pressed.emit()
			await frames()
			return
	expect(false,"missing control: "+text)
func run():
	desk=Desk.new()
	root.add_child(desk)
	await frames()
	var b:Dictionary=desk.doc.book.duplicate(true)
	var first:Dictionary=b.acts[0]
	var second:=S.act("第二幕",b.roles)
	b.acts.append(second)
	var lead:String=b.roles[0].id
	b.assets=[{"id":"wave","kind":"action","name":"举手","data":{"builtin":"raise"}}]
	first.events[0].routes=[S.route({"kind":"timeout","seconds":2},second.entry)]
	second.events[0].routes=[S.route({"kind":"timeout","seconds":4},"@end")]
	var alt:=S.event(second.scenes[0].id,"第二幕反应")
	alt.effects=[{"kind":"applause"}]
	alt.routes=[S.route({"kind":"auto"},"@return")]
	second.events.append(alt)
	desk.doc.commit(b)
	await frames()
	await click(desk.outline,"剧情规则")
	await click(desk.props,"全剧规则")
	await click(desk.props,"＋ 添加反应和掌声事件")
	if errors or desk.doc.book.rules.is_empty(): push_error("rule not created");quit(1);return
	var rule:Dictionary=desk.doc.book.rules[0]
	expect(rule.when.ref=="wave" and rule.by_act[second.id]=="" and rule.mode=="parallel","asset and safe defaults")
	desk.doc.undo()
	await frames()
	expect(desk.doc.book.rules.is_empty() and desk.doc.book.acts[0].events.size()==1,"atomic undo")
	desk.doc.redo()
	await frames()
	var bound:=false
	for choice in desk.props.find_children("*","OptionButton",true,false):
		if choice.item_count<3 or choice.get_item_text(0)!="使用上方去向": continue
		for i in choice.item_count:
			if choice.get_item_text(i)==alt.name:
				choice.item_selected.emit(i)
				bound=true
				break
	await frames()
	expect(bound and desk.doc.book.rules[0].by_act[second.id]==alt.id,"second act binding")
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("user://workshop_rules.png")==OK,"capture")
	var file:="user://"+S.uid("rules")+".json"
	expect(desk.doc.save(file)=="","save")
	desk._new()
	desk._load_file(file)
	await frames()
	b=desk.doc.book.duplicate(true)
	var issues:=D.new().scan(b)
	expect(issues.is_empty(),"reachable side events: "+str(issues))
	var pack:=Pack.pack_book(b)
	if pack.error!="":push_error(pack.error);quit(1);return
	var loaded:=Pack.unpack_book(pack.bytes)
	expect(loaded.error=="" and loaded.book.rules[0].by_act[second.id]==alt.id,"package round trip")
	var runner:=Run.new(true)
	var fx:=[]
	runner.effect_requested.connect(func(e):fx.append(e.kind))
	runner.start(loaded.book)
	var wave:=[{"kind":"action","role":lead,"ref":"wave"}]
	runner.advance(0.3,wave)
	runner.advance(0.3,wave)
	expect(fx==["applause"] and runner.event_id==first.entry and is_equal_approx(runner.elapsed,0.6),"one reaction while main runs: "+str(fx))
	runner.advance(1.5,[])
	runner.advance(0.3,wave)
	expect(runner.event_id==second.entry and alt.id in runner.active_events() and fx.size()==2,"second act uses its own target "+str(runner.active_events()))
	var broken:=b.duplicate(true)
	broken.rules[0].by_act[second.id]=rule.to
	var bad:=D.new().scan(broken)
	if bad.is_empty():push_error("invalid target accepted");quit(1);return
	desk._show_problem(bad[0])
	await frames()
	expect(desk.panel=="rules" and desk.rule_panel.selected==rule.id and desk.act_id==second.id,"diagnostic selects rule")
	expect(Pack.pack_book(broken).error!="","invalid package rejected")
	await click(desk.props,"本幕规则")
	await click(desk.props,"＋ 添加反应和掌声事件")
	expect(desk.doc.book.acts[1].rules.size()==1 and desk.doc.book.rules.size()==1,"local scope")
	await click(desk.props,"删除规则")
	expect(desk.doc.book.acts[1].rules.is_empty() and desk.doc.book.rules.size()==1,"delete only local rule")
	var before_reuse:int=desk.doc.book.acts[1].events.size()
	await click(desk.props,"＋ 连接已有事件")
	expect(desk.doc.book.acts[1].events.size()==before_reuse and desk.doc.book.acts[1].rules[0].to=="","reuse without extra cue")
	expect(S.decode(JSON.stringify(desk.doc.book)).error=="","disconnected draft reopens")
	desk.doc.undo()
	await frames()
	var before_delete:=D.new().scan(desk.doc.book)
	desk._delete_events([alt.id])
	await frames()
	var missing:=D.new().scan(desk.doc.book)
	var found:=false
	for row in missing:
		if row.get("rule")==rule.id and row.act==second.id:
			desk._show_problem(row)
			await frames()
			found=desk.panel=="rules" and desk.rule_panel.selected==rule.id
			break
	expect(found,"deleted override is repairable, not disabled")
	desk.doc.undo()
	await frames()
	expect(not S.find(desk.doc.book.acts[1].events,alt.id).is_empty() and D.new().scan(desk.doc.book)==before_delete,"undo restores target and prior diagnostics")
	desk._new_act()
	await frames()
	expect(desk.doc.book.rules[0].by_act.get(desk.act_id)=="","new acts do not play a different act's side event")
	var draft:=b.duplicate(true)
	draft.rules[0].by_act[second.id]=34
	expect(S.decode(JSON.stringify(draft)).error!="","bad mapping rejected")
	draft.rules=[]
	draft.acts[0].rules=[{"id":"x","mode":"parallel","to":"","when":{"kind":"all","children":[null]}}]
	expect(S.decode(JSON.stringify(draft)).error!="","bad nested condition rejected")
	desk.queue_free()
	await frames()
	await perform(loaded.book.duplicate(true))
	print("Workshop rules: ",count," checks, ",errors," failures")
	quit(int(errors>0))

func perform(book: Dictionary):
	var cue:Dictionary=book.acts[0].events[0]
	cue.routes[0].when.seconds=8
	cue.prompt="等待钟声"
	var house=preload("res://workshop/runtime/playhouse.tscn").instantiate()
	root.add_child(house)
	var issue:String=house.launch(book,false)
	expect(issue=="","launch: "+issue)
	if issue!="": house.queue_free();return
	var p=house.play
	var body=p.stage.body
	p.stage.sound.enabled=false
	var fx:=[]
	p.runner.effect_requested.connect(func(e):fx.append(e.kind))
	await frames(30)
	var before:float=p.runner.elapsed
	expect(fx.is_empty() and p.task_caption()==cue.prompt,"no premature applause or hint")
	var start:Vector2=body.controls[0]
	body.begin(0,start)
	for i in 24:
		body.aim_drag(start.lerp(Vector2(body.controls[10].x-55,172),(i+1)/24.0))
		await physics_frame
	body.finish()
	await frames(85)
	expect(p.scores.get("wave",{}).get("matched",false) and fx==["applause"],"drag hand: "+str([p.scores,fx]))
	expect(p.runner.event_id==cue.id and p.runner.elapsed>before+1 and p.task_caption()==cue.prompt,"main timer and prompt preserved: "+p.task_caption())
	house.queue_free()
	await frames()
