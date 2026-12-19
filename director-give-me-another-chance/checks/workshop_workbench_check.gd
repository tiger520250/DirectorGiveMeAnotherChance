extends SceneTree
const Desk = preload("res://workshop/ui/workbench.gd")
const Schema = preload("res://workshop/core/schema.gd")
var failed := 0
func expect(value: bool, reason: String) -> void:
	if not value:
		failed += 1
		push_error(reason)

func _initialize() -> void:
	_run.call_deferred()

func pick(desk: Desk, caption: String) -> bool:
	for b in desk.props.find_children("*","Button",true,false):
		if b.text==caption and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			await process_frame
			await process_frame
			return true
	expect(false,"missing branch choice: "+caption)
	return false

func immediate_branch(desk: Desk, id: String) -> bool:
	var routes: int = Schema.find(desk.doc.book.acts[0].events,id).routes.size()
	desk.graph.cards[id].get_node("AddBranch").pressed.emit()
	await process_frame
	expect(Schema.find(desk.doc.book.acts[0].events,id).routes.size()==routes,"opened picker wrote an empty route")
	if not await pick(desk,"时间"): return false
	return await pick(desk,"立即")

func _run() -> void:
	var desk := Desk.new()
	root.add_child(desk)
	await process_frame
	var first: String = desk.doc.book.acts[0].entry
	var original := desk.act_id
	desk._switch_view(false)
	desk._locate(first)
	if not await immediate_branch(desk,first):
		quit(1)
		return
	desk.graph.create_at.emit(Vector2(460,96))
	await process_frame
	var second := desk.key
	var canvas := desk.graph
	var src: StringName = canvas.cards[first].name
	var dst: StringName = canvas.cards[second].name
	canvas.connection_request.emit(src,0,dst,0)
	await process_frame
	expect(canvas.get_connection_list().size()==1,"missing visible link")
	expect(desk.doc.book.acts[0].events[0].routes[0].to==second,"missing persisted link")
	canvas.disconnection_request.emit(src,0,dst,0)
	await process_frame
	expect(canvas.get_connection_list().is_empty(),"link not removed")
	desk.doc.undo()
	await process_frame
	expect(canvas.get_connection_list().size()==1,"undo failed to reconnect")
	canvas.cards[second].position_offset = Vector2(544,160)
	canvas.end_node_move.emit()
	await process_frame
	desk._new_act()
	await process_frame
	var next := desk.act_id
	var target: String = desk.doc.book.acts[1].entry
	desk._go(original,desk.doc.book.acts[0].scenes[0].id,"scene")
	await process_frame
	desk._locate(second)
	if not await immediate_branch(desk,second):
		quit(1)
		return
	var found := await pick(desk,"第 2 幕  /  开场")
	expect(found and desk.doc.book.acts[0].events[1].routes[0].to==target,"cross-act target not selected")
	desk._switch_view(true)
	desk._add_item("Cup")
	await process_frame
	var cup := desk.layout_key
	var actor: String = desk.doc.book.roles[0].id
	desk._assign_hand(cup,actor,1)
	await process_frame
	desk.layout_view.moved.emit(cup,Vector2(422,652.5))
	await process_frame
	var item: Dictionary = desk.doc.book.acts[0].opening.props[0]
	expect(item.x==422 and item.owner=="","moving cup to stage did not free hand")
	desk.doc.undo()
	await process_frame
	item = desk.doc.book.acts[0].opening.props[0]
	expect(item.owner==actor and item.hand==1,"undo did not restore hand")
	desk._switch_view(false)
	var file := "user://"+Schema.uid("desk_test")+".json"
	expect(desk.doc.save(file)=="","could not save workbench")
	desk._new()
	desk._load_file(file)
	await process_frame
	expect(desk.doc.book.acts[1].id==next and desk.doc.book.acts[0].events[1].routes[0].to==target,"lost next act")
	expect(canvas.cards[second].position_offset==Vector2(544,160) and canvas.get_connection_list().size()==1,"lost layout or links")
	var original_id: String = desk.doc.book.id
	var sample := {"id":"gesture_a","kind":"action","name":"举手","data":{"builtin":"raise"}}
	desk._new()
	await process_frame
	desk.studio.received.emit(sample,original_id,"")
	expect(desk.doc.book.assets.is_empty() and desk.pending_assets.has(original_id),"wrong document received asset")
	desk._load_file(file)
	await process_frame
	desk._recover_asset()
	await process_frame
	expect(desk.doc.book.assets.size()==1 and desk.doc.book.assets[0].name=="举手","could not recover pending asset")
	desk._make_asset("face")
	await process_frame
	var live = desk.studio._layer.get_child(0)
	live.cancelled.emit()
	await process_frame
	expect(desk.doc.book.assets.size()==1,"cancel wrote unwanted face")
	desk._make_asset("action")
	await process_frame
	live = desk.studio._layer.get_child(0)
	live.title.text = "举起右手"
	live._save()
	await process_frame
	expect(desk.doc.book.assets.size()==2 and desk.doc.book.assets[1].name=="举起右手","studio save did not reach editor")
	desk.doc.undo()
	await process_frame
	expect(desk.doc.book.assets.size()==1,"undo added asset")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	desk.queue_free()
	await process_frame
	print("Workshop workbench: %d failures" % failed)
	quit(failed)
