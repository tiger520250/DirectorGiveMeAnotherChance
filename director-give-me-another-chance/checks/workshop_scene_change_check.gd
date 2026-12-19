extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const S=preload("res://workshop/core/schema.gd")
const Pack=preload("res://workshop/core/package.gd")
const Opening=preload("res://workshop/core/opening.gd")
var errors:=0
var count:=0
func _initialize(): run.call_deferred()
func check(ok:bool,info:String):
	count+=1
	if not ok:
		errors+=1
		push_error(info)
func frames(n:int=5):
	for i in n: await physics_frame
func run():
	var desk:=Desk.new()
	root.add_child(desk)
	await frames()
	var book:=desk.doc.book.duplicate(true)
	var act:Dictionary=book.acts[0]
	var cup:=Opening.default_item("Cup","tea",720)
	cup.owner=book.roles[0].id
	act.opening.props=[cup]
	act.opening.scenery=["town"]
	act.scenes.append({"id":"inside","name":"回到舞厅"})
	var event:=S.event("inside","舞会开始")
	event.routes=[S.route({"kind":"timeout","seconds":10},"@end")]
	act.events[0].routes=[S.route({"kind":"timeout","seconds":1},event.id)]
	act.events.append(event)
	desk.doc.commit(book)
	await frames()
	desk._go(act.id,"inside","scene")
	await frames()
	desk._switch_view(true)
	for button in desk.stage_strip.find_children("*","Button",true,false):
		if button.text=="本场换景" and button.is_visible_in_tree(): button.pressed.emit();break
	await frames()
	var choice=desk.props.find_child("Flat0",true,false)
	if not choice: push_error("missing scene layout");quit(1);return
	for i in choice.item_count:
		if choice.get_item_text(i)=="拱窗厅": choice.item_selected.emit(i);break
	await frames()
	check(desk.doc.book.acts[0].scenes[1].get("flats")==["hall"] and desk.doc.book.acts[0].opening.scenery==["town"],"scene-specific flat independent from act")
	var level=desk.props.find_child("SceneLevel",true,false)
	if not level: push_error("missing level control");quit(1);return
	for i in level.item_count:
		if level.get_item_text(i)=="楼上 · 一层": level.item_selected.emit(i);break
	await frames()
	check(desk.doc.book.acts[0].scenes[1].get("level")==1,"level selected")
	var file:="user://"+S.uid("change")+".json"
	check(desk.doc.save(file)=="","saved")
	desk._new()
	desk._load_file(file)
	await frames()
	var package:=Pack.pack_book(desk.doc.book)
	if package.error!="": push_error(package.error);quit(1);return
	check(package.manifest.dependencies.any(func(d):return d.kind=="scenery" and d.id=="hall"),"scene-only dependency")
	var bad:=desk.doc.book.duplicate(true)
	bad.acts[0].scenes[1].level=1.5
	check(Pack.pack_book(bad).error!="","reject fractional level")
	bad.acts[0].scenes[1].level=1
	bad.acts[0].scenes[1].flats=["missing"]
	check(Pack.pack_book(bad).error!="","unknown scenery")
	desk._preview("full")
	await frames(15)
	var host=desk.show_host
	if not host: push_error("preview launch");quit(1);return
	var play=host.play
	play.stage.sound.enabled=false
	var held=play.items.tea
	check(held.lifted() and play.scenery.panels==["town"],"opening grip")
	await frames(65)
	host._pause()
	var at:float=play.scenery.progress
	check(play.scenery.level==1 and play.scenery.offsets.size()==1 and play.scenery.offsets[0]>0,"town flies down while going upstairs")
	await frames(20)
	check(at>0 and at<1 and play.scenery.progress==at,"pause during fly: "+str(at))
	host._pause()
	await frames(80)
	check(play.scenery.panels==["hall"] and play.items.tea==held and held.lifted(),"cup stays held after fly")
	play.scenery.select_scene(act.opening,{"id":"cellar","level":-1,"flats":["pines"]})
	play.scenery.advance_fly(0.25)
	check(play.scenery.offsets[0]<0,"descending lifts the previous flat")
	play.scenery.advance_fly(0.6)
	check(play.scenery.offsets[0]>0 and play.scenery.panels==["pines"],"lower flat enters from below")
	host._retry()
	await frames()
	check(play.scenery.panels==["town"] and play.scenery.progress==1,"restart opening restored")
	host.leave()
	await frames()
	desk.queue_free()
	await frames()
	print("Workshop scene change: ",count," checks, ",errors," failures")
	quit(int(errors>0))
