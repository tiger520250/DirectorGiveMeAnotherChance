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
const Practice=preload("res://workshop/core/rehearsal.gd")
const Schema=preload("res://workshop/core/schema.gd")
const Package=preload("res://workshop/core/package.gd")
func run() -> void:
	var panel:=Workbench.new()
	root.add_child(panel)
	panel._load_file("res://checks/support/fixtures/welcome.json")
	await settle()
	var original:=panel.doc.book.duplicate(true)
	original.variables["来客"]=0
	original.rules.append(Schema.route({"kind":"auto"},"@fail"))
	panel.doc.commit(original)
	await settle()
	panel._inspect("practice")
	var fold:Button=panel.props.get_node("PropSettings")
	fold.pressed.emit()
	var menus:=panel.props.find_children("*","OptionButton",true,false)
	expect(menus.back().is_visible_in_tree(),"expand prop settings")
	expect(menus.size()>=2,"actor and prop choices")
	if menus.size()<2: quit(1);return
	menus[0].item_selected.emit(2)
	menus[1].item_selected.emit(2)
	var options:Dictionary=panel.rehearsal.options.duplicate(true)
	expect(options.role=="host" and options.props.glass.owner=="visitor","UI sets role and alternate owner")
	options.free=true
	panel._preview("free",options)
	await settle()
	var host=panel.show_host
	if not is_instance_valid(host): push_error(panel.status.text);quit(1);return
	expect(host.play.role=="host" and host.play.ensemble.owner(host.play.items.glass)=="visitor","real alternate actor and real holder")
	var old_x:float=host.play.ensemble.actors.visitor.rig.position.x
	var cup_x:float=host.play.items.glass.position.x
	host._pause()
	host.moves.picker.select(0)
	host.moves.shift(60.0)
	expect(is_equal_approx(host.play.ensemble.actors.visitor.rig.position.x,old_x+60.0) and is_equal_approx(host.play.items.glass.position.x,cup_x+60.0),"guest moves with held cup")
	host.moves.picker.select(host.moves.picker.item_count-1)
	host.moves.shift(-60.0)
	expect(is_equal_approx(host.play.items.glass.position.x,cup_x+60.0),"held cup cannot be separated")
	host._pause()
	expect(not host.moves.visible,"moving controls hidden on resume")
	expect(not host.play.runner.finished and host.play.ensemble.jobs.is_empty() and host.play.runner.coverage.is_empty(),"free mode disables local and global routes")
	host.leave()
	await settle()
	expect(panel.doc.book==original,"leaving discards rehearsal inputs")
	var conflict:=original.duplicate(true)
	var second:Dictionary=conflict.acts[0].opening.props[0].duplicate(true)
	second.id="second"
	second.owner="visitor"
	conflict.acts[0].opening.props.append(second)
	expect(Practice.prepare(conflict,"arrival",options).error!="","reject incompatible hand assignment")
	options.role="visitor"
	panel._preview("free",options)
	await settle()
	host=panel.show_host
	expect(host.play.stage.body.carrying[0],"player holds actual prop")
	var body=host.stage.body
	body.translate_pose(100)
	body.begin(1,body.controls[1])
	body.aim_drag(Vector2(810,165))
	for tick in 40: await physics_frame
	body.finish()
	host.play.runner.debug_set("来客",42)
	host._pause()
	host.write_button.pressed.emit()
	await settle()
	expect(host.write_panel.visible and host.write_panel.get_ok_button().disabled,"nothing checked initially")
	host.choices.x.button_pressed=true
	host.choices.action.button_pressed=true
	var expected_x:float=body.rig.position.x
	var result:=Practice.collect(host.play,["items","variables","face"])
	var by_file:=Practice.merge_into(original,JSON.parse_string(JSON.stringify(result)))
	expect(by_file.error=="" and by_file.book.variables["来客"]==42 and by_file.book.acts[0].opening.props[0].owner=="visitor" and by_file.book.assets.size()==1,"file roundtrip with alternate fields")
	host.write_panel.hide()
	host.write_panel.confirmed.emit()
	await settle()
	var book:=panel.doc.book
	var actor:Dictionary=book.acts[0].opening.actors[0]
	expect(book.assets.size()==1 and actor.action!="" and absf(actor.x-expected_x)<1,"selected pose and position saved")
	expect(book.variables==original.variables and book.acts[0].opening.props==original.acts[0].opening.props and book.rules==original.rules and book.acts[0].events==original.acts[0].events,"all other fields intact")
	var packed:=Package.pack_book(book)
	expect(packed.error=="",packed.error)
	panel.doc.undo()
	expect(panel.doc.book==original,"undo writeback once")
	panel.doc.redo()
	expect(panel.doc.book==book,"redo writeback")
	panel._receive_rehearsal(result)
	expect(panel.doc.book==book,"stale result cannot replace changed source")
	panel.queue_free()
	await settle()
	for i in 25:
		OS.delay_msec(10)
		await process_frame
	print("Workshop rehearsal: ",failed," failures")
	quit(1 if failed else 0)
