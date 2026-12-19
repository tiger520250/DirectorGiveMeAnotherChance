extends SceneTree
const Theatre = preload("res://theatre/theatre.tscn")
const Library = preload("res://checks/support/fixture_library.gd")
const Schema = preload("res://workshop/core/schema.gd")
var failures := 0
var test_dir := "user://"+Schema.uid("workshop_foyer_test")
func _initialize() -> void: call_deferred("run")
func settle(n:=5) -> void:
	for i in n: await physics_frame
func expect(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)
func capture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://workshop_"+label+".png")
	expect(image.save_png(path)==OK,"save image")
	print("CAP ",path)
func click(stage, command: String) -> void:
	var center: Vector2 = stage.buttons()[command].get_center()
	stage.pointer.press(2,center)
	stage.pointer.release(2,center)
func cover(foyer,touch:=false) -> void:
	var point:Vector2=foyer.cards.get_child(0).get_global_rect().get_center()
	for down in [true,false]:
		var event
		if touch:
			event=InputEventScreenTouch.new()
		else:
			event=InputEventMouseButton.new()
			event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		event.position=point
		root.push_input(event,true)
		await process_frame

func run() -> void:
	var initial_back:=quit_on_go_back
	var stage = Theatre.instantiate()
	root.add_child(stage)
	stage.workshop_shelf = Library.new(test_dir)
	await settle(84)
	await capture("menu")
	click(stage,"workshop")
	await settle(10)
	expect(stage.visible and stage.get_node("House").cover>0,"original curtain closes before changing scene")
	for frame in 360:
		if stage.workshop_foyer and not stage.workshop_foyer.opening: break
		await process_frame
	var foyer = stage.workshop_foyer
	expect(foyer!=null and not stage.visible and foyer.cards.get_child_count()==Library.BUILTINS.size(),"main menu library")
	expect(not quit_on_go_back,"Android Back belongs to the workshop")
	foyer._toggle_search()
	stage.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	expect(not foyer.filter.visible and stage.workshop_foyer==foyer,"first Back closes search")
	await capture("shelf")
	foyer.read_program("duet")
	await settle(3)
	expect(stage.buttons().has("workshop_cast") and stage.buttons().has("perform"),"duet solo cast choices")
	click(stage,"workshop_cast")
	click(stage,"perform")
	await settle(4)
	expect(foyer.program.public_show.play.role=="right" and foyer.program.public_show.play.understudy.slots==["left"],"solo picker changes stage controller")
	foyer.program.public_show.leave()
	await settle(6)
	expect(foyer.shell.visible and not stage.visible,"return from performance to shelf")
	await cover(foyer)
	expect(foyer.program.id=="last_cup" and stage.buttons().has_all(["shelf_edit","shelf_export","perform"]) and not stage.buttons().has("shelf_delete"),"open example from cover")
	click(stage,"shelf_edit")
	await settle()
	var panel = foyer.editor
	expect(panel.save_state.text=="示范本" and panel.doc.book.id=="last_cup" and not panel.doc.dirty and not panel.save_btn.visible and panel.copy_btn.is_visible_in_tree(),"open protected original without creating a copy")
	panel.copy_btn.pressed.emit()
	await settle()
	var id: String = panel.doc.book.id
	expect(panel.save_state.text=="已保存" and id!="last_cup" and panel.doc.book.title.ends_with("（副本）") and panel.save_btn.visible,"explicit independent copy")
	panel._check_book()
	expect(panel.panel=="diagnostics","open diagnostics")
	expect(not panel.doc.dirty and panel.doc.path.begins_with(test_dir),"local save")
	panel._locate("toast")
	await settle()
	await capture("editing")
	panel._preview("cue")
	await settle()
	expect(foyer.shell.visible and panel.panel=="local_trial" and not is_instance_valid(panel.show_host),"prop setup must precede the performance")
	for button in panel.props.find_children("*","Button",false,false):
		if button.text=="开始局部试演":
			button.pressed.emit()
			break
	await settle()
	if not is_instance_valid(panel.show_host): push_error("local preview failed: "+panel.status.text);quit(1);return
	expect(not foyer.shell.visible and panel.show_host.play.runner.event_id=="toast","no workbench behind preview")
	panel.show_host.debug_panel.show()
	await settle(10)
	await capture("preview")
	panel.show_host.leave()
	await settle()
	expect(foyer.shell.visible and panel.visible and panel.doc.book.id==id,"returned to same draft")
	panel.back_requested.emit()
	await settle()
	expect(foyer.cards.get_child_count()==Library.BUILTINS.size()+1,"list refresh after save")
	foyer.filter.text = "（副本）"
	foyer._populate()
	expect(foyer.cards.get_child_count()==1 and foyer.cards.get_child(0) is PanelContainer,"find adapted book")
	foyer.filter.clear()
	foyer._populate()
	await settle()
	await cover(foyer,true)
	expect(foyer.program.id==id and stage.buttons().has_all(["shelf_edit","shelf_export","shelf_delete","perform"]),"touch opens local actions")
	click(stage,"shelf_edit")
	await settle()
	panel = foyer.editor
	expect(panel.doc.book.id==id and not panel.doc.dirty and panel.save_btn.visible,"reopened stored copy")
	var original_title: String = panel.doc.book.title
	var edited:Dictionary=panel.doc.book.duplicate(true)
	edited.title+="测试"
	panel.doc.commit(edited)
	stage.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	expect(panel.confirm.visible and panel.doc.dirty,"ask before leaving unsaved work")
	stage.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	expect(not panel.confirm.visible and panel.doc.book.title==edited.title and panel.doc.dirty,"Back cancels discard")
	panel.doc.undo()
	await settle()
	panel.save_btn.pressed.emit()
	await settle()
	expect(panel.doc.book.id==id and panel.doc.book.revision==2,"save in place")
	panel.copy_btn.pressed.emit()
	await settle()
	var second: String = panel.doc.book.id
	expect(second!=id and panel.doc.book.title==original_title.trim_suffix("（副本）")+"（副本 2）","copy without repeated suffixes")
	var original := Library.Document.new()
	expect(foyer.library.open(id,original)=="" and original.book.title==original_title and original.book.revision==2,"original unchanged")
	if second!=id: expect(foyer.library.delete_local(second,foyer.library.entries[second].digest)=="","remove extra test copy")
	foyer.back()
	await settle()
	foyer.read_program(id)
	click(stage,"perform")
	await settle()
	expect(foyer.program.public_show.play.role=="lead" and not foyer.program.public_show.play.preview,"local formal show")
	foyer.program.public_show.leave()
	await settle()
	foyer.close()
	await settle()
	expect(stage.visible and stage.can_process() and quit_on_go_back==initial_back,"menu and system back policy restored")
	click(stage,"bill")
	await settle(140)
	var catalog = stage.show_run.catalog
	# Traverse the strip in display order. More built-ins must not hide local productions.
	var seen_lesson:=false
	for i in range(stage.workshop_shelf.entries.size()+12):
		var cards:Dictionary=stage.buttons()
		if cards.has("workshop:applause"): seen_lesson=true
		if cards.has("workshop:"+id) and seen_lesson: break
		catalog.shift(1)
		await settle(12)
	await settle(18)
	expect(seen_lesson,"new lesson on playbill")
	expect(stage.buttons().has("workshop:"+id),"listed on playbill")
	await capture("bill")
	if stage.buttons().has("workshop:"+id):
		click(stage,"workshop:"+id)
		await settle()
		var shown = stage.workshop_bill
		expect(stage.visible and shown.active() and shown.public_show==null and stage.buttons().has("perform"),"confirm on original playbill")
		await capture("confirmation")
		click(stage,"perform")
		await settle()
		expect(shown.public_show.play.book.id==id,"playbill ID")
		shown.public_show.leave()
		await settle()
		expect(stage.visible and stage.show_run.state=="bill","return to playbill")
	stage.activate("workshop:silent_ball")
	await settle(14)
	expect(stage.visible and stage.buttons().has("workshop_cast") and stage.workshop_bill.role()=="left","solo cast on original paper")
	click(stage,"workshop_cast")
	expect(stage.workshop_bill.role()=="right","change lead on original paper")
	stage.activate("workshop:last_cup")
	await settle(14)
	click(stage,"turn_page")
	expect(stage.workshop_bill.page==1,"next workshop act")
	stage.activate("story_1")
	expect(not stage.workshop_bill.active() and stage.show_run.proposal(),"switch back to original without leaving the bill")
	var saved: String = stage.workshop_shelf.filename(id)
	stage.open_workshop()
	for frame in 360:
		if stage.workshop_foyer and not stage.workshop_foyer.opening: break
		await process_frame
	foyer = stage.workshop_foyer
	var shelf: Library = stage.workshop_shelf
	await cover(foyer)
	expect(stage.buttons().has("shelf_delete"),"local copy offers deletion")
	expect(shelf.delete_local("last_cup",shelf.entries.last_cup.digest)!="","protected example")
	if stage.buttons().has("shelf_delete"):
		click(stage,"shelf_delete")
		await settle()
		expect(foyer.delete_dialog.visible and foyer.delete_dialog.dialog_text.contains(shelf.entries[id].title),"confirm exact title")
		foyer.delete_dialog.get_cancel_button().pressed.emit()
		await settle()
		expect(not foyer.delete_dialog.visible and FileAccess.file_exists(saved),"cancel preserves draft")
		click(stage,"shelf_delete")
		var other := Library.Document.new()
		expect(shelf.open(id,other)=="" and other.save()=="","parallel save")
		foyer.delete_dialog.get_ok_button().pressed.emit()
		await settle()
		expect(FileAccess.file_exists(saved) and foyer.notice.text.contains("刷新"),"protect newer revision")
		foyer.refresh()
		foyer.filter.text=shelf.entries[id].title
		foyer._populate()
		await settle()
		await cover(foyer)
		click(stage,"shelf_delete")
		await settle()
		foyer.delete_dialog.get_ok_button().pressed.emit()
		await settle()
		expect(not FileAccess.file_exists(saved) and not shelf.entries.has(id) and foyer.cards.get_child(0) is Label,"remove copy and refresh filtered shelf")
		shelf.refresh()
		expect(not shelf.entries.has(id) and shelf.entries.has("last_cup"),"deletion persists without changing original")
	foyer.close()
	await settle()
	expect(stage.show_run.state=="bill" and stage.show_run.proposal() and not stage.get_node("Title").visible,"return to original program")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_dir))
	stage.queue_free()
	for i in 30:
		OS.delay_msec(10)
		await process_frame
	print("Workshop foyer: ",failures," failures")
	quit(1 if failures else 0)
