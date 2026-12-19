extends SceneTree
const House=preload("res://workshop/runtime/playhouse.tscn")
const Schema=preload("res://workshop/core/schema.gd")
const Package=preload("res://workshop/core/package.gd")
const Report=preload("res://workshop/core/curtain_report.gd")
const Runner=preload("res://workshop/runtime/runner.gd")
var tests:=0
var errors:=0
func expect(ok:bool,note:String):
	tests+=1
	if not ok:
		errors+=1
		push_error(note)
func _initialize(): run.call_deferred()
func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/midnight_ball.json")).book
	var packed=Package.pack_book(book)
	if packed.error!="": push_error(packed.error);quit(1);return
	var copy=Package.unpack_book(packed.bytes).book
	var normalized:Dictionary=book.report.duplicate(true)
	normalized.total=int(normalized.total)
	expect(copy.report==normalized,"report survives sharing: "+str([copy.report,book.report]))
	for bad in [{"score":"missing"},{"marks":["hits"]},{"marks":["missed_1","missed_1"]},{"total":-1},{"label":"标题绝对不能太长"},{"marks":[1]}]:
		copy.report=bad
		expect(Package.pack_book(copy).error!="","invalid public report "+str(bad))
	var show=Runner.new(false)
	show.start(book)
	for i in 12:
		var cue=Schema.find(book.acts[0].events,show.event_id)
		expect(cue.id=="beat_"+str(i+1),"next cue")
		var cond=cue.routes[0].when
		var dt=cue.seconds
		var facts:=[]
		if cond.kind=="sequence":
			var voice=cond.children[0].children
			for line in voice:
				show.advance(0.1,[{"kind":"voice","ref":line.ref,"role":line.role,"spoken":true}])
				dt-=0.1
			cond=cond.children[1]
		for test in cond.children: facts.append({"kind":test.kind,"role":test.role,"ref":test.ref})
		show.advance(dt-0.9,[])
		show.advance(0.9,[] if i in [1,5,10] else facts)
		show.advance(0.02,[])
	show.advance(0.02,[])
	expect(show.event_id=="curtain" and show.variables.hits==9,"last-frame pass beats timeout: "+str(show.variables))
	var rows=Report.format_lines(book.report,show.variables)
	expect(rows==["合拍数 9 / 12","漏拍 2、6、11"],"order: "+str(rows))
	var house=House.instantiate()
	root.add_child(house)
	var problem=house.launch(book,true,"arrival","curtain",{"role":"left"})
	if problem!="": push_error(problem);quit(1);return
	var p=house.play
	p.stage.sound.enabled=false
	p.runner.variables=show.variables.duplicate()
	for f in 215: await physics_frame
	expect(p.runner.finished and p.report_lines==rows,"visible report: "+str(p.report_lines))
	if OS.get_cmdline_user_args().has("--capture"):
		await RenderingServer.frame_post_draw
		var path=ProjectSettings.globalize_path("user://workshop_report.png")
		expect(root.get_texture().get_image().save_png(path)==OK,"save picture")
		print("CAP ",path)
	p.retry()
	expect(p.report_lines.is_empty() and p.runner.variables.hits==0,"no previous score on retry")
	house.queue_free()
	await process_frame
	print("Workshop report: ",tests," checks, ",errors," failures")
	quit(1 if errors else 0)
