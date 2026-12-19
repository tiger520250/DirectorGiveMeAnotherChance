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
		e.position=view.origin()+Vector2(view.offset_x+where.x,where.y)*view.fit()
		e.pressed=down
		view._gui_input(e)
func picture(label:String):
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var file:=ProjectSettings.globalize_path("user://finish_"+label+".png")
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
	await frames(6)
	var draft:=desk.doc.book.duplicate(true)
	draft.title="开场冲刺"
	draft.mode="race"
	draft.acts[0].opening.actors[0].x=710
	var cue:Dictionary=draft.acts[0].events[0]
	cue.prompt="跑到终点"
	cue.seconds=180
	cue.routes=[S.route({"kind":"timeout"},"@fail")]
	desk.doc.commit(draft)
	await frames(3)
	desk._switch_view(true)
	desk._add_area()
	await frames(5)
	for child in desk.props.get_children():
		if child is OptionButton and child.item_count==2 and child.get_item_text(1)=="竞速终点": child.item_selected.emit(1);break
	await frames(4)
	expect(desk.doc.book.acts[0].opening.areas[0].get("finish",false),"editor selects a finish area")
	if failed: quit(1);return
	desk._move_object(desk.layout_key,Vector2(1000,400))
	await frames(3)
	await picture("edit")
	var file:="user://"+S.uid("finish_test")+".json"
	expect(desk.doc.save(file)=="","save")
	desk._new()
	desk._load_file(file)
	await frames(5)
	var source:=desk.doc.book.duplicate(true)
	expect(source.acts[0].opening.areas[0].finish and source.show_seconds==180,"reload")
	desk.queue_free()
	await frames(4)
	for bad in ["duplicate","time","start","mode","wrong_type","negative","too_long","fractional"]:
		var broken:=source.duplicate(true)
		var stage:Dictionary=broken.acts[0].opening
		match bad:
			"duplicate":
				var other:Dictionary=stage.areas[0].duplicate(true)
				other.id="goal_two"
				stage.areas.append(other)
			"time": broken.show_seconds=0
			"start": stage.actors[0].x=900
			"mode": broken.mode="story"
			"wrong_type": stage.areas[0].finish="no"
			"negative": stage.areas[0].count_in=-1
			"too_long": stage.areas[0].count_in=11
			"fractional": stage.areas[0].count_in=1.25
		expect(Package.pack_book(broken).error!="","invalid "+bad)
	var packed:=Package.pack_book(source)
	if packed.error!="":push_error(packed.error);quit(1);return
	var unpacked:=Package.unpack_book(packed.bytes)
	if unpacked.error!="":push_error(unpacked.error);quit(1);return
	for preview in [true,false]:
		var house=House.instantiate()
		root.add_child(house)
		var err:String=house.launch(unpacked.book,preview)
		if err!="":push_error(err);quit(1);return
		var p=house.play
		p.stage.sound.enabled=false
		await frames(32)
		expect(p.finish_line.finish_x==880 and p.finish_line.racers.size()==1 and not p.runner.finished,"line follows left edge")
		expect(p.race_start.waiting and not p.stage.can_pose() and p.runner.total_elapsed==0 and p.runner.elapsed==0,"no clock or movement before whistle")
		if preview: await picture("start")
		var foot:Vector2=p.stage.body.controls[2]
		p.stage.pointer.press(5,foot)
		p.stage.pointer.move(5,foot+Vector2(100,-50))
		await frames(7)
		p.stage.pointer.release(5,foot+Vector2(100,-50),false)
		expect(p.stage.body.controls[2].distance_to(foot)<1 and p.stage.body.held==-1,"blocked touch drag")
		for key in ["face","talk"]:
			var point:Vector2=p.stage.buttons()[key].get_center()-p.stage.body.position
			p.stage.pointer.press(4,point)
			p.stage.pointer.release(4,point,false)
			await frames(10)
			expect(p.stage.detail.visible,"can open "+key+" during count-in")
			p.stage.detail.close()
			await frames(7)
		expect(p.runner.total_elapsed==0,"opening closeups does not spend race time")
		await frames(150)
		expect(not p.race_start.waiting and p.stage.can_pose() and p.runner.total_elapsed>0 and p.runner.total_elapsed<1.4,"running after three seconds")
		if preview: await picture("stage")
		await walk(p.stage.body,920)
		expect(p.runner.result=="end" and p.finish_line.times[0]>0 and p.report_lines.size()==2,"solo result "+str([p.runner.result,p.finish_line.times,p.report_lines]))
		if preview:
			p.retry()
			await frames(10)
			expect(not p.runner.finished and p.finish_line.times==[-1.0],"retry clears time")
			expect(p.race_start.waiting and p.runner.total_elapsed==0,"restart countdown")
			await frames(182)
			p.runner.total_elapsed=179.95
			await frames(9)
			expect(p.runner.result=="fail" and p.runner.time_up and p.report_lines[1].contains("未完赛"),"solo timeout")
		house.queue_free()
		await frames(6)
	print("Workshop finish: ",count," checks, ",failed," failures")
	quit(int(failed>0))
