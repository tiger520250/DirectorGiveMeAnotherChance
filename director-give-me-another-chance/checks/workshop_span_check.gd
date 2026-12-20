extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const Desk=preload("res://workshop/ui/workbench.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Package=preload("res://workshop/core/package.gd")
var count:=0
var failed:=0
func expect(ok:bool,label:String):
	count+=1
	if not ok:
		failed+=1
		push_error(label)
func frames(n:int):
	for i in n: await physics_frame
func _initialize(): run.call_deferred()
func tap(view,where:Vector2):
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=1
		e.position=view._map.position+Vector2(view.MAP_LEFT+(view._map.size.x-view.MAP_LEFT-12)*where.x/1504.0,view._map.size.y/2)
		e.pressed=down
		view._gui_input(e)
func picture(label:String):
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var file:=ProjectSettings.globalize_path("user://span_"+label+".png")
	expect(root.get_texture().get_image().save_png(file)==OK,"shot")
	print(file)
func walk(body,goal:float):
	for cycle in 25:
		if absf(body.rig.position.x-goal)<6 or body.fallen: break
		for i in [1,0]:
			var index:int=body.FOOT+i
			var foot:Vector2=body.controls[index]
			var delta:=clampf(goal+(2*i-1)*55-foot.x,-85,85)
			if absf(delta)<2: continue
			body.begin(index,foot)
			for k in 24:
				body.aim_drag(foot+Vector2(delta*(k+1)/24.0,0))
				await physics_frame
			body.finish()
			await frames(12)
	await frames(15)
func run():
	var desk:=Desk.new()
	root.add_child(desk)
	await frames(5)
	var draft:=desk.doc.book.duplicate(true)
	draft.title="跑到第三屏"
	draft.assets=[{"id":"wave","kind":"action","name":"举起一只手","data":{"builtin":"raise"}}]
	var cue:Dictionary=draft.acts[0].events[0]
	cue.prompt="跑到终点"
	cue.seconds=120
	cue.routes=[S.route({"kind":"timeout"},"@fail")]
	desk.doc.commit(draft)
	await frames(3)
	desk._switch_view(true)
	for child in desk.props.get_children():
		if child is OptionButton and child.item_count==8 and child.get_item_text(2)=="3 屏": child.item_selected.emit(2);break
	await frames(5)
	var view=desk.layout_view
	expect(view.span==4512,"length from inspector")
	if failed:quit(1);return
	for btn in desk.props.find_children("*","Button",true,false):
		if btn.text.ends_with("分屏布景"): btn.pressed.emit();break
	await frames(4)
	for idx in 3:
		var choice=desk.props.find_child("Flat%d"%idx,true,false)
		if not choice: push_error("missing scenery selector");quit(1);return
		choice.item_selected.emit(idx+1)
		await frames(4)
	expect(desk.doc.book.acts[0].opening.scenery==["town","hall","pines"],"adjacent scenery choices")
	desk.doc.undo()
	await frames(4)
	expect(desk.doc.book.acts[0].opening.scenery[2]=="stage","undo only last flat")
	desk.doc.redo()
	await frames(4)
	view.pan_to(2256)
	await frames(3)
	await picture("scenery")
	tap(view,Vector2(1430,760))
	expect(view.offset_x==3008,"touch minimap")
	desk._add_challenge()
	await frames(5)
	var gate_id:String=desk.layout_key
	var stage:Dictionary=desk.doc.book.acts[0].opening
	expect(stage.gates[0].x>3008,"gate on current page")
	desk._move_object(gate_id,Vector2(3850,400))
	await frames(5)
	desk._add_area()
	await frames(4)
	var area_id:String=desk.layout_key
	desk._move_object(area_id,Vector2(4180,400))
	await frames(4)
	stage=desk.doc.book.acts[0].opening
	expect(stage.gates[0].x==3850 and stage.areas[0].x==4180,"coordinates past first screen")
	desk._resize_stage("2")
	await frames(4)
	expect(desk.doc.book.acts[0].opening.pages==3,"cannot truncate populated end")
	await picture("edit")
	tap(view,Vector2(42,755))
	expect(view.offset_x==0,"back to start")
	desk._choose_object(gate_id)
	if DisplayServer.get_name()!="headless": expect(view.offset_x>2800,"focus selected gate")
	var file:="user://"+S.uid("span_test")+".json"
	expect(desk.doc.save(file)=="","save")
	desk._new()
	desk._load_file(file)
	await frames(5)
	var source:=desk.doc.book.duplicate(true)
	expect(source.acts[0].opening.pages==3 and source.acts[0].opening.gates[0].x==3850,"reload")
	desk.queue_free()
	await frames(3)
	for invalid in [["town"],["town","hall","unknown"],{},["town",false,"hall"]]:
		var bad:=source.duplicate(true)
		bad.acts[0].opening.scenery=invalid
		expect(Package.pack_book(bad).error!="","reject invalid scenery")
	for invalid in [0,1.5,9,"3",false]:
		var broken:=source.duplicate(true)
		broken.acts[0].opening.pages=invalid
		expect(Package.pack_book(broken).error!="","reject invalid span")
	var act:Dictionary=source.acts[0]
	act.opening.actors[0].x=2890
	act.events[0].routes.push_front(S.route({"kind":"area","role":source.roles[0].id,"ref":area_id},"@end"))
	var packed:=Package.pack_book(source)
	if packed.error!="": push_error(packed.error);quit(1);return
	var unpacked:=Package.unpack_book(packed.bytes)
	if unpacked.error!="": push_error(unpacked.error);quit(1);return
	for preview in [true,false]:
		var house=House.instantiate()
		root.add_child(house)
		var err:String=house.launch(unpacked.book,preview)
		if err!="":push_error(err);quit(1);return
		var play=house.play
		var body=play.stage.body
		play.stage.sound.enabled=false
		await frames(34)
		expect(absf(body.rig.position.x-2890)<30 and play.stage.scroll>2000,"spawn and camera: "+str([body.rig.position.x,play.stage.scroll]))
		expect(play.scenery.panels==["town","hall","pines"] and not play.stage.get_node("Wings").visible,"package and runtime flats")
		var outer:Vector2=play.stage.get_node("House").position
		if not preview: await picture("crossing")
		expect(play.pose_card.id=="","target stays hidden from second screen")
		await walk(body,3520)
		expect(not body.fallen and play.stage.scroll>2600,"walk across page seam: "+str([body.rig.position.x,body.fallen,play.stage.scroll]))
		expect(is_equal_approx(play.scenery.position.x,-play.stage.scroll) and play.stage.get_node("House").position==outer,"move only inner stage")
		expect(body.wall.x==3850 and play.pose_card.id=="wave","third page barrier and target")
		if not preview: await picture("play")
		var start:Vector2=body.controls[0]
		body.begin(0,start)
		for i in 24:
			body.aim_drag(start.lerp(Vector2(body.controls[10].x-55,172),(i+1)/24.0))
			await physics_frame
		body.finish()
		await frames(85)
		expect(is_inf(body.wall.x),"open third-page gate")
		await walk(body,4110)
		expect(play.runner.result=="end" and play.stage.scroll>2900,"reach far area by dragging feet: "+str([body.rig.position.x,play.stage.scroll,play.runner.result]))
		house.queue_free()
		await frames(4)
	print("Workshop span: ",count," checks, ",failed," failures")
	quit(int(failed>0))
