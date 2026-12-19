extends SceneTree
const Sharing=preload("res://workshop/ui/sharing.gd")
const Library=preload("res://checks/support/fixture_library.gd")
const Doc=preload("res://workshop/core/document.gd")
const S=preload("res://workshop/core/schema.gd")
var failures:=0
var reason:=""
var added:=""
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	if ok: return
	print("FAIL ",label," ",reason)
	failures+=1
func run() -> void:
	var folder:=ProjectSettings.globalize_path("user://"+S.uid("test_share"))
	var shelf:=Library.new(folder)
	shelf.refresh()
	var share:=Sharing.new()
	share.shelf=shelf
	root.add_child(share)
	share.message.connect(func(text,err): reason=text if err else "")
	share.imported.connect(func(id): added=id)
	var file:=folder.path_join("show.playbook")
	var doc:=Doc.new()
	check(shelf.open("last_cup",doc)=="","open sample")
	var source:=Library.adapt(doc.book)
	source.revision=7
	var trials=preload("res://workshop/core/trial_history.gd")
	var report:={"natural":{},"assisted":{}}
	report.natural[source.acts[0].events[0].routes[0].id]=1
	check(trials.accumulate(source,report,{})==OK,"save local rehearsal")
	share.export_book(source)
	await process_frame
	share.picker.hide()
	share._selected(file)
	check(FileAccess.file_exists(file) and reason=="","export")
	var original:=FileAccess.get_sha256(file)
	check(trials.clear(source)==OK,"simulate recipient without prior trials")
	check(Sharing.write_new(file,PackedByteArray([2]))!="" and FileAccess.get_sha256(file)==original,"export collision")
	share.choose()
	share.picker.hide()
	share._selected(file)
	check(share.review.visible and share.incoming==source.id,"review")
	check(share.review.dialog_text.contains("分享方试演") and share.review.dialog_text.contains("自然触发 1 /"),"missing export summary")
	share.review.canceled.emit()
	share.review.hide()
	check(share.pending.is_empty() and not shelf.entries.has(source.id),"cancel no change")
	share._selected(file)
	share.review.hide()
	share.review.confirmed.emit()
	check(added==source.id and shelf.open(added,doc)=="" and doc.book.revision==7,"preserve id and revision")
	check(trials.read(doc.book).is_empty(),"imported summary counted as local trial")
	var digest:=FileAccess.get_sha256(shelf.filename(source.id))
	share._selected(file)
	check(share.review.ok_button_text=="保存副本","conflict announced")
	if OS.get_cmdline_user_args().has("--capture"):
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		var target:String=OS.get_cmdline_user_args()[1]
		check(root.get_texture().get_image().save_png(target)==OK,"review screenshot")
	share.review.hide()
	share.review.confirmed.emit()
	check(added!="" and added!=source.id and FileAccess.get_sha256(shelf.filename(source.id))==digest,"duplicate retains original")
	var bad:=folder.path_join("broken.playbook")
	Sharing.write_new(bad,"{}".to_utf8_buffer())
	share._selected(bad)
	check(reason!="" and not share.review.visible and share.pending.is_empty(),"reject invalid file")
	share.queue_free()
	await process_frame
	for path in [file,bad,shelf.filename(source.id),shelf.filename(added)]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	print("Workshop sharing: ",failures," failures")
	quit(1 if failures else 0)
