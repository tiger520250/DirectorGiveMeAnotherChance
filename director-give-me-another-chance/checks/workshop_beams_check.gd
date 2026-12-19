extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Package=preload("res://workshop/core/package.gd")
const S=preload("res://workshop/core/schema.gd")
var count:=0
var errors:=0
func expect(ok:bool,label:String):
	count+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
func drag(view,point:Vector2,press:bool):
	var ev:=InputEventScreenTouch.new()
	ev.index=2
	ev.position=view.origin()+point*view.fit()
	ev.pressed=press
	view._gui_input(ev)
func capture(file:String):
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var path:="user://"+file+".png"
	expect(root.get_texture().get_image().save_png(path)==OK,"capture")
	print(ProjectSettings.globalize_path(path))
func pull(body,i:int,delta:Vector2):
	var start:Vector2=body.controls[i]
	body.begin(i,start)
	for j in 24:
		body.aim_drag(start+delta*(j+1)/24.0)
		await physics_frame
	body.finish()
	await frames(5)
func run():
	var desk:=Desk.new()
	root.add_child(desk)
	await frames(4)
	desk._switch_view(true)
	var draft:=desk.doc.book.duplicate(true)
	draft.title="穿过吊梁"
	var act:Dictionary=draft.acts[0]
	act.opening.actors[0].x=530
	act.events[0].prompt="贴地爬过低梁"
	act.events[0].seconds=150
	act.events[0].routes=[S.route({"kind":"timeout"},"@fail")]
	desk.doc.commit(draft)
	await frames(4)
	for button in desk.props.find_children("*","Button",true,false):
		if button is Button and button.text.contains("＋ 低梁"): button.pressed.emit();break
	await frames(6)
	var view=desk.layout_view
	var key:String=desk.layout_key
	expect(key!="" and view.opening.get("beams",[]).size()==1,"add through stage inspector")
	if errors: quit(1);return
	var drag_to:=Vector2(850,341)
	if DisplayServer.get_name()=="headless": view._boxes[key]=desk.Beams.bounds(view.opening.beams[0])
	drag(view,Vector2(1090,343),true)
	var move:=InputEventScreenDrag.new()
	move.index=2
	move.position=view.origin()+drag_to*view.fit()
	view._gui_input(move)
	drag(view,drag_to,false)
	await frames(4)
	var beam:Dictionary=desk.doc.book.acts[0].opening.beams[0]
	expect(beam.x==850 and beam.bottom==430,"touch drag updates center and underside "+str(beam))
	desk.doc.undo()
	expect(desk.doc.book.acts[0].opening.beams[0].x==1090,"one undo for full drag")
	desk.doc.redo()
	await frames(4)
	await capture("workshop_beam_edit")
	var file:="user://"+S.uid("beam_check")+".json"
	expect(desk.doc.save(file)=="","save")
	desk._new()
	desk._load_file(file)
	await frames(3)
	var source:Dictionary=desk.doc.book
	expect(source.acts[0].opening.beams[0].id==key,"reload id")
	var packed:=Package.pack_book(source)
	expect(packed.error=="","pack: "+packed.error)
	if packed.error!="": quit(1);return
	var unpacked:=Package.unpack_book(packed.bytes)
	if unpacked.error!="": push_error(unpacked.error);quit(1);return
	var actual:Dictionary=unpacked.book.acts[0].opening.beams[0]
	expect(actual.size()==beam.size() and actual.id==beam.id and actual.name==beam.name and actual.x==beam.x and actual.bottom==beam.bottom and actual.width==beam.width,"round trip: "+str([beam,actual]))
	for patch in [{"width":-1},{"bottom":800},{"x":5},{"junk":true}]:
		var bad:=source.duplicate(true)
		bad.acts[0].opening.beams[0].merge(patch,true)
		expect(Package.pack_book(bad).error!="","reject invalid layout "+str(patch))
	var conflict:=source.duplicate(true)
	conflict.acts[0].opening.actors[0].x=850
	expect(Package.pack_book(conflict).error!="","blocked spawn")
	desk.queue_free()
	await frames(3)
	for preview in [true,false]:
		var house=House.instantiate()
		root.add_child(house)
		var source_book:Dictionary=unpacked.book
		if not preview:
			var sample:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/under_the_beam.json")).book
			var ticket:=Package.pack_book(sample)
			if ticket.error!="": push_error(ticket.error);quit(1);return
			source_book=Package.unpack_book(ticket.bytes).book
		var err:String=house.launch(source_book,preview)
		if err!="": push_error(err);quit(1);return
		var p=house.play
		p.stage.sound.enabled=false
		var body=p.stage.body
		await frames(18)
		expect(body.wall.x==728 and body.wall.right==972 and body.wall.bottom==430,"exact boundaries")
		await pull(body,1,Vector2(665,350)-body.controls[1])
		await pull(body,1,Vector2(840,350)-body.controls[1])
		var stopped:Vector2=body.controls[1]
		expect(stopped.x<=705 and stopped.x>680 and stopped.y<430,"hand stops at beam edge "+str(stopped))
		await pull(body,1,Vector2(670,550)-body.controls[1])
		await pull(body,1,Vector2(800,555)-body.controls[1])
		var under:Vector2=body.controls[1]
		expect(under.x>705 and under.y>=454,"hand goes under beam "+str(under))
		p.retry()
		await frames(10)
		expect(p.entry.beams.boxes.size()==1 and body.wall.x==728,"reset obstacle on retry")
		if not preview:
			await capture("workshop_beam_play")
			await pull(body,body.CHEST,Vector2(99,147))
			for cycle in 14:
				var x:float=body.rig.position.x
				if x>1130: break
				for i in [1,0]:
					if body.pinned[i]: await pull(body,i,Vector2(0,-62))
					await pull(body,i,Vector2(x+106+i*76,658)-body.controls[i])
				await pull(body,body.CHEST,Vector2(43,16))
				await pull(body,body.HIP,Vector2(38,0))
				for i in 2: await pull(body,body.FOOT+i,Vector2(56,0))
				if cycle==1: await capture("workshop_beam_crawl")
			expect(body.controls[body.HIP].x>972,"crawl through by dragging joints "+str(body.controls))
			expect(p.runner.event_id=="wave","area leads to gesture: "+p.runner.event_id)
			var y:float=body.controls[body.HEAD].y
			await pull(body,body.CHEST,Vector2(0,-260))
			expect(body.controls[body.HEAD].x>1024 and body.controls[body.HEAD].y<430,"raise head at exit "+str([y,body.controls]))
			await pull(body,1,Vector2(body.controls[body.HEAD].x+60,body.controls[body.HEAD].y-150)-body.controls[1])
			await frames(150)
			expect(p.runner.finished and p.runner.result=="end","gesture triggers ending: "+str([p.runner.event_id,p.scores,body.controls]))
		house.queue_free()
		await frames(4)
	print("Workshop beams: ",count," checks, ",errors," failures")
	quit(int(errors>0))
