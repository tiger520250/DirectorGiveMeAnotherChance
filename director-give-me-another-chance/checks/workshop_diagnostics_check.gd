extends SceneTree
const Diagnostics = preload("res://workshop/core/diagnostics.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Workbench = preload("res://workshop/ui/workbench.gd")
var failures := 0
func _initialize() -> void: call_deferred("run")
func expect(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures+=1
func run() -> void:
	var book: Dictionary = Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/last_cup.json")).book
	var checks := Diagnostics.new()
	expect(checks.scan(book).is_empty(),"valid cup story")
	var hard:=book.duplicate(true)
	var pose:Dictionary=hard.acts[1].events[0].routes[0].when.children[1]
	pose.seconds=14
	var warnings:=checks.scan(hard)
	expect(checks.errors==0 and warnings.any(func(r):return r.warning and r.event=="toast" and r.text.contains("14")),"holding longer than timeout should warn at the event without blocking")
	var panel := Workbench.new()
	root.add_child(panel)
	book.acts[1].events[0].routes[0].when.children[1].ref="deleted_asset"
	book.acts[1].events[2].routes[0].to="missing_event"
	panel.doc._adopt(book,"",false)
	await process_frame
	var rows := checks.scan(book)
	expect(checks.errors==2 and rows[0].event=="toast" and rows[1].event=="sad","missing references in nested conditions and exits")
	panel._check_book()
	panel._show_problem(rows[0])
	await process_frame
	expect(panel.act_id=="cheers" and panel.key=="toast" and panel.panel=="event","jump to a different act and card")
	expect(panel.section==book.acts[1].events[0].routes[0].id,"focus the broken nested branch")
	var script:=Schema.blank()
	var cue:Dictionary=script.acts[0].events[0]
	cue.effects=[{"kind":"recording","role":script.roles[0].id,"ref":"missing"}]
	cue.timeline=[{"at":1.0,"effect":{"kind":"light","value":"invalid"}}]
	panel.doc._adopt(script,"",false)
	await process_frame
	var issues:=checks.scan(script).filter(func(row): return not row.warning)
	expect(issues.size()==2,"an issue for effects and timeline each")
	if issues.size()==2:
		panel._show_problem(issues[0])
		expect(panel.section=="effects" and panel.panel=="event","focus broken performance instruction")
		panel._show_problem(issues[1])
		expect(panel.panel=="timeline","focus broken timeline")
	var broken:=Schema.blank()
	var actor_id:String=broken.roles[0].id
	var later:=Schema.act("交接",broken.roles)
	broken.acts.append(later)
	later.inherit=[{"field":"props","role":actor_id,"key":"missing_cup"}]
	var found:=checks.scan(broken).filter(func(r):return not r.warning)
	expect(found.size()==1 and found[0].get("opening_actor")==actor_id and found[0].act==later.id,"missing inherited item did not identify the receiver")
	if found.size()==1:
		panel.doc._adopt(broken,"",false)
		await process_frame
		panel._show_problem(found[0])
		for i in 4: await process_frame
		expect(panel.act_id==later.id and panel.layout_key==actor_id and panel.layout_view.visible and panel.props.find_children("*","CheckBox",true,false).any(func(control):return control.text=="保留手持道具"),"missing prop should focus actor in opening layout")
	var server:=Schema.role("侍者","npc")
	broken.roles.append(server)
	later.opening.actors.append(Schema.actor(server.id,1100))
	later.inherit=[{"field":"props","role":actor_id},{"field":"props","role":server.id,"from":actor_id}]
	checks.scan(broken)
	expect(checks.errors==1 and checks.rows.any(func(r):return r.get("opening_actor")==server.id),"duplicate claim did not point to second receiver")
	var blank := Schema.blank()
	checks.scan(blank)
	expect(checks.errors==0 and checks.rows.size()>=2,"no conventional ending is warning only")
	blank.acts[0].events[0].routes.append(Schema.route({"kind":"all","children":[]},"@end"))
	checks.scan(blank)
	expect(checks.errors==1,"empty combination")
	panel.queue_free()
	await process_frame
	print("Workshop diagnostics: ",failures," failures")
	quit(1 if failures else 0)
