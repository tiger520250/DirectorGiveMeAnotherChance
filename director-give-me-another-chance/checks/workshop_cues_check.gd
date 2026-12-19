extends SceneTree
const Host = preload("res://workshop/runtime/playhouse.gd")
const CueWorkbench = preload("res://workshop/ui/workbench.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Checks = preload("res://workshop/core/diagnostics.gd")
var failed := 0
func _initialize() -> void: call_deferred("run")
func check(valid: bool, title: String) -> void:
	if valid: return
	failed+=1
	push_error(title)
func advance(n: int) -> void:
	for i in n: await physics_frame
func run() -> void:
	var book := Schema.blank("两声钟")
	book.variables = {"钟声":0,"灯亮":false,"幕名":"试演"}
	var second := Schema.act("终幕",book.roles)
	second.inherit.append({"field":"variable","key":"钟声"})
	book.acts.append(second)
	var first: Dictionary = book.acts[0].events[0]
	first.timeline=[{"at":0.8,"effect":{"kind":"add","ref":"钟声","value":99}},{"at":0.2,"effect":{"kind":"add","ref":"钟声","value":1}},{"at":0.2,"effect":{"kind":"light","value":"blue"}},{"at":0.1,"effect":{"kind":"music","value":"score"}},{"at":0.4,"effect":{"kind":"add","ref":"钟声","value":1}}]
	first.routes.append(Schema.route({"kind":"variable","ref":"钟声","op":">=","value":2},second.entry))
	second.events[0].routes.append(Schema.route({"kind":"variable","ref":"灯亮","value":true},"@end"))
	var panel := CueWorkbench.new()
	root.add_child(panel)
	panel.doc._adopt(book,"",false)
	await advance(4)
	panel._inspect("variables")
	panel._locate(first.id)
	panel._inspect("timeline")
	await advance(2)
	var count := 0
	for row in panel.props.get_children():
		if row is Label and row.text.begins_with("第 "): count+=1
	check(count==5,"timeline shows every cue")
	var checks := Checks.new()
	checks.scan(book)
	check(checks.errors==0,"valid controls")
	panel.queue_free()
	var host := Host.new()
	root.add_child(host)
	check(host.launch(book,true)=="","start")
	var driver := host.play
	await advance(18)
	check(driver.runner.variables["钟声"]==1 and host.stage.sound.track=="score","first beat and music")
	check(host.stage.get_node("Pool").modulate==Color("89c4fe"),"moonlight")
	await advance(60)
	check(driver.runner.act_id==second.id and driver.runner.variables["钟声"]==2,"carry across acts; discarded timeline cannot add 99")
	check(host.stage.sound.track=="practice" and host.stage.get_node("Pool").modulate==Color.WHITE,"new act resets stage")
	driver.runner.debug_set("钟声",13)
	driver.retry()
	check(driver.runner.variables["钟声"]==2,"retry uses incoming count")
	driver.runner.debug_set("灯亮",true)
	await advance(3)
	check(driver.runner.finished and driver.runner.assisted and not book.variables["灯亮"],"assisted result without source mutation")
	host.leave()
	for i in 26:
		OS.delay_msec(10)
		await process_frame
	print("Workshop cues: ",failed," failures")
	quit(1 if failed else 0)
