extends "res://checks/workshop_journey_check.gd"
func run():
	var folder:="user://"+S.uid("short_play")
	var shelf:=Shelf.new(folder)
	var theatre=Stage.instantiate()
	var foyer=await workshop(theatre,shelf)
	expect(shelf.entries.is_empty(),"fresh library starts empty")
	await click(foyer.cards,"＋ 新建剧本")
	desk=foyer.editor
	await click(desk.outline,"剧本与角色")
	await write_field(desk.props.find_children("*","LineEdit",true,false)[0],"让我来")
	await click(desk.outline,"素材")
	await click(desk.outline,"＋ 台词")
	for field in desk.props.get_children():
		if field is LineEdit and field.placeholder_text.begins_with("例："):
			await write_field(field,"让 我 来")
			break
	var id:String=desk.doc.book.id
	var first:String=desk.doc.book.acts[0].entry
	await click(desk,"剧情连线")
	desk._locate(first)
	await wait_frames(5)
	await add_branch(["说台词","新台词   让我来","谢幕"])
	await click(desk,"保存")
	expect(not desk.doc.dirty and desk.doc.path.begins_with(folder),"save")
	desk.back_requested.emit()
	await wait_frames(6)
	expect(shelf.entries.keys()==[id],"only the saved play is listed")
	foyer.edit(id)
	await wait_frames(5)
	desk=foyer.editor
	var data:Dictionary=desk.doc.book
	expect(data.title=="让我来" and data.acts[0].events.size()==1 and data.assets[0].data.words==["让","我","来"],"reopen from library")
	if errors: quit(1);return
	await click(desk,"试演")
	var preview=desk.show_host
	if not preview: push_error("preview not launched");quit(1);return
	await wait_frames(85)
	await speak_line(preview.play,"preview")
	preview.leave()
	await wait_frames(8)
	desk.back_requested.emit()
	await wait_frames(6)
	foyer.read_program(id)
	await wait_frames(2)
	if not foyer.program.active() or not theatre.buttons().has("perform"):
		push_error("formal confirmation unavailable: "+foyer.notice.text)
		quit(1)
		return
	theatre.activate("perform")
	await wait_frames(120)
	var formal=foyer.program.public_show
	if not is_instance_valid(formal):
		push_error("formal stage not found: "+foyer.notice.text)
		quit(1)
		return
	expect(not formal.play.preview and formal.play.book.id==id,"formal show uses saved work")
	await speak_line(formal.play,"formal")
	expect(formal.play.runner.result=="end","natural ending on formal stage")
	formal.leave()
	await wait_frames(10)
	print("First play: ",checks," checks, ",errors," failures")
	quit(int(errors!=0))
func speak_line(play,source:String):
	stage=play.stage
	detail=stage.detail
	pointer=stage.pointer
	var voice_id:String=play.book.acts[0].entry
	stage.activate("talk")
	await wait_frames(22)
	if not detail.visible: expect(false,source+" open mouth");return
	for word in ["让","我","来"]: await tap(word)
	if source=="formal": await capture("speech")
	expect(play.runner.event_id==voice_id and not play.runner.finished,source+" selection alone must wait")
	await pull(-1)
	await pull(1)
	expect(not play.runner.finished and detail.visible,source+" last word missing")
	await pull(-1)
	await wait_frames(48)
	expect(not detail.visible and play.runner.result=="end",source+" completed spoken phrase")
