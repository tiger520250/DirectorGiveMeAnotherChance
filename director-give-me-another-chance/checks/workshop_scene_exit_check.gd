extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const W=preload("res://workshop/ui/workbench.gd")
const P=preload("res://workshop/core/package.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
var errors:=0
func _initialize(): run.call_deferred()
func wait_frames(n:=4):
	for i in n: await physics_frame
func check(ok:bool,label:String):
	if not ok:
		errors+=1
		push_error(label)
func run():
	var desk=W.new()
	root.add_child(desk)
	var book:=S.blank("进门换景")
	var a:Dictionary=book.acts[0]
	a.opening.areas=[{"id":"exit1","name":"门内","part":"hips","x":752,"y":450,"w":300,"h":450}]
	a.scenes.append({"id":"hall","name":"客厅","flats":["hall"],"fly_seconds":0.1})
	var dest:=S.event("hall","进屋")
	dest.seconds=30
	dest.routes=[S.route({"kind":"timeout"},"@end")]
	a.events.append(dest)
	desk.doc.commit(book)
	await wait_frames()
	desk._switch_view(true)
	desk.layout_key="exit1"
	desk._inspect("layout")
	await wait_frames()
	var button=desk.props.find_child("ConnectSceneExit",true,false)
	if not button: push_error("missing exit button");quit(1);return
	button.pressed.emit()
	await wait_frames()
	check(desk.doc.book.acts[0].events[0].routes.size()==1,"one route")
	var again=desk.props.find_child("ConnectSceneExit",true,false)
	if again: again.pressed.emit()
	check(desk.doc.book.acts[0].events[0].routes.size()==1,"no duplicate")
	desk.doc.undo()
	check(desk.doc.book.acts[0].events[0].routes.is_empty(),"undo exit")
	desk.doc.redo()
	var pkg=P.pack_book(desk.doc.book)
	if pkg.error!="": push_error(pkg.error);quit(1);return
	var house=House.instantiate()
	root.add_child(house)
	var error=house.launch(P.unpack_book(pkg.bytes).book,false)
	if error!="": push_error(error);quit(1);return
	house.play.stage.sound.enabled=false
	await wait_frames(35)
	check(house.play.runner.event_id==dest.id,"actor enters next scene")
	check(house.play.scenery.panels==["hall"],"scene changes on stage")
	house.queue_free()
	desk.queue_free()
	await wait_frames()
	print("Workshop scene exit: ",errors," failures")
	quit(int(errors>0))
