extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const Shelf=preload("res://workshop/core/library.gd")
const Document=preload("res://workshop/core/document.gd")
const S=preload("res://workshop/core/schema.gd")
var checks:=0
var errors:=0
func _initialize(): run.call_deferred()
func expect(ok:bool,msg:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(msg)
func settle():
	for i in 8: await process_frame
func run():
	var view:=SubViewport.new()
	root.add_child(view)
	view.size=Vector2i(740,480)
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var desk=Desk.new()
	var shelf:=Shelf.new("user://"+S.uid("keyboard"))
	desk.local_library=shelf
	view.add_child(desk)
	await settle()
	var book:=S.blank()
	var part:Dictionary=book.acts[0]
	var event:Dictionary=part.events[0]
	var lead:String=book.roles[0].id
	var pair:={"kind":"sequence","children":[{"kind":"noise","role":lead},{"kind":"fall","role":lead}],"seconds":1.5,"mistakes":1,"retry":false}
	event.routes=[S.route(pair,"@end")]
	desk.doc.commit(book)
	await settle()
	for key in ["seconds","mistakes"]:
		desk.adaptive.show_page(2)
		desk._clear(desk.props)
		var draft:Dictionary=desk.doc.book.duplicate(true)
		var cond:Dictionary=draft.acts[0].events[0].routes[0].when
		for i in 25: desk._label(desk.props,"第 %d 项"%i)
		if key=="seconds": desk._number("步骤间隔上限（秒）",draft,cond,key,0,3600,0.1)
		else: desk._number("允许失误次数",draft,cond,key,0,999)
		await settle()
		var field:LineEdit=desk.props.get_child(-1).get_child(-1).get_line_edit()
		expect(field.virtual_keyboard_type==(LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL if key=="seconds" else LineEdit.KEYBOARD_TYPE_NUMBER),"wrong keyboard "+key)
		var scroll:ScrollContainer=desk.props.get_parent()
		scroll.ensure_control_visible(field)
		field.grab_focus()
		await settle()
		for extent in [Vector2i(740,480),Vector2i(390,810),Vector2i(960,540)]:
			view.size=extent
			await settle()
			var xf:=scroll.get_global_transform_with_canvas()
			var edge:float=xf.origin.y+scroll.size.y*xf.y.length()*0.54
			desk._keep_input_visible(edge)
			await settle()
			var box:Rect2=field.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,field.size)
			expect(field.has_focus() and box.end.y<=edge+1 and box.position.y>=xf.origin.y-1,"covered %s %s: %s vs %s, scroll %s"%[key,extent,box,edge,scroll.scroll_vertical])
			var y:=scroll.scroll_vertical
			desk._keep_input_visible(edge)
			await settle()
			expect(scroll.scroll_vertical==y,"keyboard nudged the scroll twice")
		expect(is_equal_approx(desk._keyboard_edge(405,900),view.size.y*0.55),"physical pixels did not scale")
		field.edit()
		var fallback:float=desk._keyboard_edge(0,900)
		desk._keep_input_visible(fallback)
		await settle()
		expect(fallback>0 and field.get_global_rect().end.y<=fallback+1,"missing IME height hides last row")
		field.select_all()
		var desired:="2.7" if key=="seconds" else "3"
		for character in desired:
			for down in [true,false]:
				var ev:=InputEventKey.new()
				ev.pressed=down
				ev.keycode=character.unicode_at(0)
				ev.unicode=character.unicode_at(0)
				view.push_input(ev,true)
			await process_frame
		expect(field.text==desired,"keystrokes not received: "+field.text)

		field.release_focus()
		desk._keep_input_visible(0)
		await settle()
		expect(desk.props.custom_minimum_size.y==0,"keyboard left a blank strip")
		var stored=desk.doc.book.acts[0].events[0].routes[0].when[key]
		expect(is_equal_approx(stored,2.7 if key=="seconds" else 3.0),"lost edit: "+str(stored))
	var problem:=shelf.save(desk.doc)
	expect(problem=="","save: "+problem)
	var reopened=Document.new()
	shelf.refresh()
	problem=shelf.open(desk.doc.book.id,reopened)
	expect(problem=="","reopen: "+problem)
	if problem=="":
		var saved:Dictionary=reopened.book.acts[0].events[0].routes[0].when
		expect(is_equal_approx(saved.seconds,2.7) and saved.mistakes==3 and saved.retry==false,"wrong settings on disk: "+str(saved))
	print("Workshop keyboard: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
