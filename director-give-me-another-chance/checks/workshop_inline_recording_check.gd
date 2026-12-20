extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const S=preload("res://workshop/core/schema.gd")
var errors:=0
var total:=0
var desk=Desk.new()
func check(ok:bool,label:String):
	total+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func settle(n:=6):
	for i in n: await process_frame
func open_take(slot:int):
	var buttons:=[]
	for btn in desk.props.find_children("*","Button",true,false):
		if btn.text=="录制表演": buttons.append(btn)
	if buttons.size()<=slot:
		push_error("missing recording button: "+str(buttons.size()))
		quit(1)
		return null
	buttons[slot].pressed.emit()
	await settle()
	return desk.studio._layer.get_child(0)
func save_take(ui):
	ui.record.pressed.emit()
	await settle()
	var actor=ui.stage.body
	actor.begin(0,actor.controls[0])
	actor.aim_drag(Vector2(630,155))
	await settle(36)
	actor.finish()
	await settle()
	ui.record.pressed.emit()
	check(not ui.save.disabled,"capture valid gesture")
	ui.save.pressed.emit()
	await settle()
func run():
	root.add_child(desk)
	var book:=S.blank("演员问候")
	var event:Dictionary=book.acts[0].events[0]
	var fx:={"kind":"recording","role":book.roles[0].id}
	event.effects=[fx.duplicate(),fx.duplicate()]
	event.timeline=[{"at":9.0,"effect":fx.duplicate()},{"at":5.0,"effect":fx.duplicate()}]
	desk.doc._adopt(book,"",false)
	await settle()
	desk._locate(event.id)
	await settle()
	for btn in desk.props.find_children("*","Button",true,false):
		if btn.text=="灯光与演出效果":
			btn.pressed.emit()
			break
	await settle()
	check(desk.section=="effects","open performance effects from the story inspector")
	var original=desk.doc.book.duplicate(true)
	await save_take(await open_take(1))
	var now=desk.doc.book
	var effects=now.acts[0].events[0].effects
	check(now.assets.size()==1 and effects[1].get("ref")==now.assets[0].id and effects[0]==fx,"second identical instruction only")
	desk.doc.undo()
	await settle()
	check(desk.doc.book==original,"single undo restores book")
	desk.doc.redo()
	await settle()
	check(desk.doc.book==now,"redo restores binding and clip")
	desk._inspect("timeline")
	await settle()
	var ui=await open_take(0)
	ui._cancel()
	await settle()
	check(desk.doc.book==now,"cancel preserves existing arrangement")
	await save_take(await open_take(0))
	now=desk.doc.book
	var rows=now.acts[0].events[0].timeline
	check(now.assets.size()==2 and rows[1].effect.get("ref")==now.assets[1].id and rows[0].effect==fx,"five-second row selected despite storage order")
	var loaded=S.decode(JSON.stringify(now))
	check(loaded.error=="" and loaded.book.acts[0].events[0].timeline[1].effect.ref==now.assets[1].id,"reload preserves cue reference")
	ui=await open_take(0)
	var changed=now.duplicate(true)
	changed.acts[0].events[0].timeline[1].at=6.0
	desk.doc.commit(changed)
	await save_take(ui)
	check(desk.doc.book.assets.size()==3 and desk.doc.book.acts==changed.acts,"late clip saved without changing revised timeline")
	desk.queue_free()
	await settle()
	print("Inline recording: ",total," checks, ",errors," failures")
	quit(int(errors>0))
