extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const S=preload("res://workshop/core/schema.gd")
var errors:=0
var total:=0
func check(ok:bool,label:String):
	total+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func run():
	var desk=Desk.new()
	root.add_child(desk)
	var book:=S.blank("同时举手微笑")
	var part:Dictionary=book.acts[0]
	var event:Dictionary=part.events[0]
	var role:String=book.roles[0].id
	var branch:=S.route({"kind":"all","children":[{"kind":"action","role":role},{"kind":"sequence","children":[{"kind":"face","role":role},{"kind":"action","role":role,"seconds":0.4}]}]},"@end")
	event.routes.append(branch)
	desk.doc._adopt(book,"",false)
	for i in 5: await process_frame
	desk._locate(event.id)
	for i in 4: await process_frame
	var buttons:=[]
	for btn in desk.props.find_children("*","Button",true,false):
		if btn.text=="＋ 就地制作素材": buttons.append(btn)
	check(buttons.size()==3,"three inline editors on nested conditions: "+str(buttons.size()))
	if buttons.size()!=3: quit(1);return
	buttons[2].pressed.emit()
	await settle()
	var studio=desk.studio._layer.get_child(0)
	studio.title.text="第二步举手"
	studio._capture()
	studio._save()
	await settle()
	if desk.doc.book.assets.is_empty(): push_error("missing action");quit(1);return
	var pose=desk.doc.book.assets.back()
	var tree=desk.doc.book.acts[0].events[0].routes[0].when
	check(pose.kind=="action" and tree.children[1].children[1].get("ref")==pose.id and not tree.children[0].has("ref"),"bind second action only")
	check(desk.key==event.id and tree.children[1].children[1].seconds==0.4,"keep selected event and hold duration")
	desk.doc.undo()
	await settle()
	check(desk.doc.book.assets.is_empty() and desk.doc.book.acts[0].events[0].routes[0].when==branch.when,"single undo restores both")
	desk.doc.redo()
	await settle()
	check(desk.doc.book.assets.size()==1 and desk.doc.book.acts[0].events[0].routes[0].when.children[1].children[1].get("ref")==pose.id,"redo rebinds")
	var before=desk.doc.book.duplicate(true)
	await open_inline(desk,1)
	studio=desk.studio._layer.get_child(0)
	studio.cancelled.emit()
	await settle()
	check(desk.doc.book==before,"cancel kept book untouched")
	await open_inline(desk,1)
	studio=desk.studio._layer.get_child(0)
	studio.title.text="第一步微笑"
	studio._capture()
	studio._save()
	await settle()
	var face=desk.doc.book.assets.back()
	tree=desk.doc.book.acts[0].events[0].routes[0].when
	check(face.kind=="face" and tree.children[1].children[0].get("ref")==face.id and tree.children[1].children[1].get("ref")==pose.id,"bind face without losing action")
	await open_inline(desk,2)
	studio=desk.studio._layer.get_child(0)
	var reordered=desk.doc.book.duplicate(true)
	var root_test=reordered.acts[0].events[0].routes[0].when
	root_test.children[1].children.reverse()
	desk.doc.commit(reordered)
	await settle()
	studio.title.text="重新制作"
	studio._capture()
	studio._save()
	await settle()
	check(desk.doc.book.assets.size()==3 and desk.doc.book.acts[0].events[0].routes[0].when==root_test,"stale studio result kept without overwriting reordered steps")
	var loaded=S.decode(JSON.stringify(desk.doc.book))
	check(loaded.error=="" and loaded.book.acts[0].events[0].routes[0].when.children[1].children[0].ref==pose.id,"saved binding survives reload")
	desk.queue_free()
	for i in 4: await process_frame
	print("Inline conditions: ",total," checks, ",errors," failures")
	quit(int(errors>0))

func settle():
	for i in 6: await process_frame
func open_inline(desk,slot:int):
	var index:=0
	for btn in desk.props.find_children("*","Button",true,false):
		if btn.text!="＋ 就地制作素材": continue
		if slot==index:
			btn.pressed.emit()
			await settle()
			return
		index+=1
	push_error("studio shortcut missing")
	quit(1)
