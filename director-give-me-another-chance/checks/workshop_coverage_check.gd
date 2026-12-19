extends SceneTree
const Workbench = preload("res://workshop/ui/workbench.gd")
const Host = preload("res://workshop/runtime/playhouse.gd")
var failed := 0
func _initialize() -> void: call_deferred("run")
func expect(ok: bool, message: String) -> void:
	if ok: return
	failed += 1
	push_error(message)
func settle() -> void:
	for i in 6: await physics_frame
const Schema=preload("res://workshop/core/schema.gd")
func run() -> void:
	var panel:=Workbench.new()
	root.add_child(panel)
	var draft:=panel.doc.book.duplicate(true)
	var cue:Dictionary=draft.acts[0].events[0]
	cue.routes=[Schema.route({"kind":"auto"},"@end"),Schema.route({"kind":"timeout","seconds":60},"@fail")]
	panel.doc.commit(draft)
	await settle()
	panel._preview("act")
	await settle()
	panel.show_host.leave()
	await settle()
	expect(panel.doc.book==draft and not panel.review_button.disabled,"return without dirtying draft")
	expect(panel.graph.cards[cue.id].get_child(1).text.begins_with("✓") and panel.graph.cards[cue.id].get_child(2).text.begins_with("未试"),"natural and unseen")
	panel._preview("act")
	panel.show_host.play.runner.force_route(cue.routes[1].id)
	panel.show_host.leave()
	await settle()
	expect(panel.graph.cards[cue.id].get_child(2).text.begins_with("辅助") and panel.graph.checks.natural.size()==1,"forced branch not natural")
	panel._inspect("report")
	expect(panel.props.get_child(1).text.contains("1 / 2"),"summary counts")
	var edit:=draft.duplicate(true)
	edit.acts[0].events[0].routes[0].when={"kind":"fall"}
	panel.doc.commit(edit)
	await settle()
	expect(panel.review_button.disabled,"changed condition invalidates report")
	panel.doc.undo()
	await settle()
	expect(not panel.review_button.disabled,"undo returns matching report")
	var history=preload("res://workshop/core/trial_history.gd")
	var package=preload("res://workshop/core/package.gd")
	var library=preload("res://workshop/core/library.gd")
	var file:="user://"+Schema.uid("trials")+".json"
	expect(panel.doc.save(file)=="","save after trial")
	var other:=Workbench.new()
	root.add_child(other)
	other._load_file(file)
	await settle()
	expect(not other.review_button.disabled and other.graph.checks==panel.graph.checks,"restored after disk roundtrip")
	expect(history.read(library.adapt(draft)).is_empty(),"adaptation inherits play history")
	var counts:=history.tally(draft,other.graph.checks)
	expect(counts=={"natural":1,"assisted":1,"total":2},"incorrect distinct counts")
	var packed:Dictionary=package.pack_book(other.doc.book,other.graph.checks)
	var incoming:Dictionary=package.unpack_book(packed.bytes)
	expect(incoming.error=="" and incoming.manifest.get("trials")==counts and not incoming.book.has("trials"),"package trial summary: "+incoming.error)
	var old:Dictionary=package.pack_book(other.doc.book)
	expect(old.error=="" and not package.unpack_book(old.bytes).manifest.has("trials") and old.manifest.sha256==packed.manifest.get("sha256"),"old package changed")
	if incoming.error=="":
		var envelope:Dictionary=JSON.parse_string(packed.bytes.get_string_from_utf8())
		envelope.manifest.trials={"natural":2,"assisted":0,"total":2}
		expect(package.unpack_book(JSON.stringify(envelope,"",true,true).to_utf8_buffer()).error!="","undetected change in reported counts")
		expect(not history.valid_summary(draft,{"total":2,"assisted":2,"natural":1}),"overlap accepted")
	var disabled:=draft.duplicate(true)
	var hidden:=Schema.route({"kind":"fall","role":draft.roles[0].id},"@fail")
	hidden.by_act={}
	hidden.by_act[disabled.acts[0].id]=""
	disabled.rules.append(hidden)
	var visible_rule:=Schema.route({"kind":"fall","role":draft.roles[0].id},"@fail")
	disabled.rules.append(visible_rule)
	var enabled_rows:=history.rows(disabled)
	expect(enabled_rows.size()==3 and enabled_rows[0].id==visible_rule.id and enabled_rows[0].label=="全剧规则 2","disabled rules or numbering counted incorrectly")
	var legacy:={"total":4,"natural":1,"assisted":1}
	expect(not history.valid_summary(disabled,legacy) and history.valid_summary(disabled,legacy,true),"legacy disabled-rule summary")
	expect(not history.valid_summary(disabled,{"total":4,"natural":4,"assisted":0},true),"impossible legacy coverage")
	hidden.by_act.clear()
	expect(history.rows(disabled).size()==4,"re-enabled rule still hidden")
	var with_rules:=draft.duplicate(true)
	with_rules.rules.append(Schema.route({"kind":"fall","role":draft.roles[0].id},"@fail"))
	with_rules.acts[0].rules.append(Schema.route({"kind":"noise","role":draft.roles[0].id},"@end"))
	var report:=other.graph.checks.duplicate(true)
	report.natural[cue.routes[1].id]=1
	report.assisted[with_rules.rules[0].id]=1
	expect(history.tally(with_rules,report)=={"natural":2,"assisted":1,"total":4},"rules or overlap counted incorrectly")
	# Both windows have already loaded the same original trial report.
	panel._preview("act")
	await settle()
	panel.show_host.leave()
	await settle()
	var first_window:=history.read(draft)
	other._preview("act")
	other.show_host.play.runner.force_route(cue.routes[1].id)
	other.show_host.leave()
	await settle()
	var combined:=history.read(draft)
	expect(first_window.natural[cue.routes[0].id]==2 and combined.natural==first_window.natural and combined.assisted[cue.routes[1].id]==2,"second window overwrote prior run or duplicated history")
	other._inspect("report")
	for b in other.props.get_children():
		if b is Button and b.text=="清除本稿记录": b.pressed.emit()
	await settle()
	expect(other.review_button.disabled and history.read(draft).is_empty(),"cleared history came back")
	panel._preview("act")
	await settle()
	panel.show_host.leave()
	await settle()
	var fresh:=history.read(draft)
	expect(fresh.natural[cue.routes[0].id]==1 and fresh.assisted.is_empty(),"stale window revived cleared coverage")
	history.clear(draft)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	other.queue_free()
	panel.queue_free()
	await settle()
	for i in 25:
		OS.delay_msec(10)
		await process_frame
	print("Workshop coverage: ",failed," failures")
	quit(1 if failed else 0)
