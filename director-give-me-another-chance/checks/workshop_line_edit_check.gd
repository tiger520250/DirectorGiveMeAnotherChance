extends SceneTree
const Workbench = preload("res://workshop/ui/workbench.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Diagnostics = preload("res://workshop/core/diagnostics.gd")
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if ok: return
	failures+=1
	push_error(message)
func run() -> void:
	var panel := Workbench.new()
	root.add_child(panel)
	await process_frame
	panel._new_line()
	await process_frame
	var id: String = panel.doc.book.assets[0].id
	var found := false
	for child in panel.props.get_children():
		if child is LineEdit and child.placeholder_text.begins_with("例："):
			found = true
			child.grab_focus()
			child.text = "请　别 去  车站"
			child.text_submitted.emit(child.text)
			break
	await process_frame
	check(found,"word input present")
	check(panel.doc.book.assets[0].data.words==["请","别","去","车站"],"full-width separator")
	panel.doc.undo()
	await process_frame
	check(panel.doc.book.assets[0].data.words.is_empty(),"undo phrase")
	panel.doc.redo()
	await process_frame
	var draft := panel.doc.book.duplicate(true)
	draft.acts[0].events[0].routes.append(Schema.route({"kind":"voice","role":draft.roles[0].id,"ref":id},"@end"))
	panel.doc.commit(draft)
	var file := ProjectSettings.globalize_path("user://"+Schema.uid("phrase_test")+".json")
	check(panel.doc.save(file)=="","save from blank")
	panel._new()
	panel._load_file(file)
	await process_frame
	check(panel.doc.book.assets[0].id==id and panel.doc.book.assets[0].data.words==["请","别","去","车站"],"reload from disk")
	var scan := Diagnostics.new()
	scan.scan(panel.doc.book)
	check(scan.errors==0,"voice target reconnected")
	DirAccess.remove_absolute(file)
	panel.queue_free()
	await process_frame
	print("Workshop line editor: ",failures," failures")
	quit(1 if failures else 0)
