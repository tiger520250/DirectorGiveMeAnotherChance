extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const S=preload("res://workshop/core/schema.gd")
const Pack=preload("res://workshop/core/package.gd")
const F=preload("res://workshop/core/fragments.gd")
var errors:=0
var checks:=0
func expect(ok:bool,why:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(why)
func _initialize(): run.call_deferred()
func run():
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	var desk:=Desk.new()
	root.add_child(desk)
	await process_frame
	desk.doc._adopt(book,"",false)
	await process_frame
	desk._go("arrival","foyer","scene")
	desk._locate("serve")
	await process_frame
	var fields:=desk.props.find_children("*","LineEdit",true,false)
	var count:=0
	for field in fields:
		if not field.has_meta("recipient"): continue
		count+=1
		if field.get_meta("recipient")=="right":
			field.grab_focus()
			field.text="向左边挥手"
			field.release_focus()
	await process_frame
	expect(count==2 and desk.doc.book.acts[0].events[0].role_prompts.right=="向左边挥手","edit through inspector")
	desk.doc.undo()
	await process_frame
	expect(desk.doc.book==book,"undo")
	desk.doc.redo()
	await process_frame
	var out:=Pack.pack_book(desk.doc.book)
	expect(out.error=="" and Pack.unpack_book(out.bytes).book.acts[0].events[0].role_prompts.right=="向左边挥手","save edit after redo")
	var piece:=F.capture(book,"arrival",["serve","leave","thanks"],"双人")
	var moved:=F.place(book,"arrival","foyer",piece,{"role:left":"right","role:right":"left"})
	expect(moved.error=="" and S.find(moved.book.acts[0].events,moved.entry).role_prompts.left=="跟着领舞举手","swap note holders")
	expect(F.place(book,"arrival","foyer",piece,{"role:left":"right","role:right":"right"}).error!="","catch dropped notes")
	book.acts[0].events[0].role_prompts.other="未知角色"
	expect(Pack.pack_book(book).error!="","dangling role")
	book.acts[0].events[0].role_prompts=[]
	expect(S.structure(book)!="","malformed note")
	var modified:=desk.doc.book.duplicate(true)
	modified.acts[0].events[0].routes[0].when.kind="each"
	var packed:=Pack.pack_book(modified)
	expect(packed.error=="","new group survives packaging: "+packed.error)
	var run_show:=preload("res://workshop/runtime/runner.gd").new(true)
	var first:={"kind":"action","ref":"wave","role":"left"}
	var second:={"kind":"action","ref":"wave","role":"right"}
	run_show.start(modified)
	run_show.advance(0.3,[first])
	run_show.advance(0.2,[])
	run_show.advance(0.25,[first])
	expect(run_show.personal_progress("left")==Vector2i(0,1),"partial hold interrupted")
	run_show.advance(0.25,[first])
	run_show.advance(1,[])
	expect(run_show.personal_progress("left")==Vector2i(1,1) and run_show.personal_progress("right")==Vector2i(0,1),"independent progress after release")
	run_show.advance(0.5,[second])
	expect(run_show.event_id=="thanks" and run_show.personal_progress("left")==Vector2i.ZERO,"finish in different frames")
	run_show.retry_act()
	run_show.advance(0.6,[second])
	expect(run_show.event_id=="serve" and run_show.personal_progress("left")==Vector2i(0,1),"retry clears individual completion")
	var group:=modified.acts[0].events[0].routes[0].when as Dictionary
	var pattern:={"kind":"sequence","seconds":1.0,"children":[group,{"kind":"fall","role":"right"}]}
	var guard:=preload("res://workshop/runtime/conditions.gd").new(pattern,{"left":true,"right":true})
	var ctx:={"facts":{"action":[first,second]},"early":false}
	guard.evaluate(ctx,0.6)
	ctx.facts={}
	guard.evaluate(ctx,1.1)
	ctx.facts={"fall":[{"role":"right"}]}
	expect(not guard.evaluate(ctx,0.1),"sequence timeout resets nested goals")
	desk.queue_free()
	await process_frame
	print("Workshop personal notes: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
