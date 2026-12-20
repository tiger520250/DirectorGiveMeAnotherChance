extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const Shelf=preload("res://checks/support/fixture_library.gd")
const Schema=preload("res://workshop/core/schema.gd")
var checks:=0
var errors:=0
func _initialize(): run.call_deferred()
func expect(value:bool,label:String):
	checks+=1
	if not value:
		errors+=1
		push_error(label)
func settle():
	for i in 8: await process_frame
func tap(v:SubViewport,control:Control,touch:bool):
	var pos:=control.get_global_rect().get_center()
	for down in [true,false]:
		var ev
		if touch:
			ev=InputEventScreenTouch.new()
			ev.index=1
		else:
			ev=InputEventMouseButton.new()
			ev.button_index=MOUSE_BUTTON_LEFT
		ev.pressed=down
		ev.position=pos
		v.push_input(ev,true)
		await process_frame
func finger(v:SubViewport,at:Vector2,down:bool,cancel:=false):
	var event:=InputEventScreenTouch.new()
	event.position=at
	event.pressed=down
	event.canceled=cancel
	v.push_input(event,true)

func slide(v:SubViewport,at:Vector2):
	var event:=InputEventScreenDrag.new()
	event.position=at
	v.push_input(event,true)

func check_phone(v:SubViewport,d:Desk):
	v.size=Vector2i(960,540)
	d.adaptive.show_page(1)
	d.local_library.refresh()
	expect(d.local_library.open("silent_ball",d.doc)=="","open branching script")
	d.act_id=d.doc.book.entry
	d._switch_view(false)
	await settle()
	var graph:=d.graph
	graph.focus_event("beat_4")
	await settle()
	var start:=graph.scroll_offset
	var previous:=graph.selected_ids()
	var at:=graph.global_position+Vector2(35,95)
	var delta:=Vector2(42,21)
	finger(v,at,true)
	slide(v,at+Vector2(3,2))
	expect(graph.scroll_offset.is_equal_approx(start),"finger jitter must not move the view")
	slide(v,at+delta)
	finger(v,at+delta,false)
	await settle()
	expect(graph.scroll_offset.is_equal_approx(start-delta) and graph.selected_ids()==previous,"single finger pan retains selection")
	var saved:=graph.scroll_offset
	await tap(v,graph.overview_button,false)
	await settle()
	expect(graph.overview_button.text=="返回" and d.step_back(),"Back closes overview")
	await settle()
	expect(graph.scroll_offset.is_equal_approx(saved) and is_equal_approx(graph.zoom,1.0),"restore panned view")
	await tap(v,graph.overview_button,false)
	await settle()
	var box:Rect2=graph.cards.beat_4.get_global_rect()
	var edge:=Vector2(box.position.x-2,box.get_center().y)
	finger(v,edge,true)
	slide(v,edge+Vector2(35,0))
	finger(v,edge,false)
	finger(v,edge,true)
	finger(v,edge,false,true)
	expect(graph.overview_button.text=="返回","canceled and out-and-back swipes are not taps")
	finger(v,edge,true)
	finger(v,edge,false)
	await settle()
	expect(graph.overview_button.text=="全览" and d.key=="beat_4" and graph.zoom>=0.85,"touch just beyond the number tile")
	await tap(v,graph.overview_button,false)
	await settle()
	var neighbor:Vector2=graph.cards.beat_5.get_global_rect().get_center()
	finger(v,neighbor,true)
	finger(v,neighbor,false)
	await settle()
	expect(d.key=="beat_5","touch padding must not steal a neighboring number")
	d.adaptive.show_page(2)
	expect(d.step_back() and graph.is_visible_in_tree() and d.key=="beat_5" and not d.doc.dirty,"back from mobile inspector retains selection and clean draft")

func run():
	var v:=SubViewport.new()
	v.size=Vector2i(740,480)
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var d:=Desk.new()
	d.local_library=Shelf.new("user://"+Schema.uid("compact"))
	v.add_child(d)
	await settle()
	for extent in [Vector2i(740,480),Vector2i(480,820),Vector2i(960,540),Vector2i(1366,760)]:
		v.size=extent
		await settle()
		var tabs=d.adaptive
		var small=extent.x<1040
		for tool in [d.save_state,d.save_btn,d.trial_btn]:
			expect(tool.is_visible_in_tree() and tool.get_global_rect().end.x<=extent.x,"save and try without scrolling "+str([extent,tool.text,tool.get_global_rect()]))
		expect(tabs.strip.visible==small,"navigation at "+str(extent))
		for i in 3:
			if small: await tap(v,tabs.buttons[i],true)
			await settle()
			expect(d.size.x<=extent.x+1 and d.size.y<=extent.y+1,"overflow "+str([extent,d.size,d.get_combined_minimum_size(),i]))
			var pane:Control=tabs.panes[i]
			expect(pane.is_visible_in_tree() and pane.size.x>=175 and pane.get_global_rect().end.x<=extent.x+1,"pane unreachable "+str([i,pane.get_global_rect()]))
			if small and i==0 and extent.x>=820:
				expect(d.props.is_visible_in_tree() and not d.graph.is_visible_in_tree() and tabs.panes[2].size.x>=extent.x*0.5,"wide outline leaves inspector blank")
				for choice in d.outline.get_children():
					if choice is Button and choice.text=="剧本变量": await tap(v,choice,true)
				await settle()
				expect(d.outline.is_visible_in_tree() and d.panel=="variables" and d.props.is_visible_in_tree(),"edit variables alongside outline")
			elif small:
				expect(tabs.panes.filter(func(c):return c.is_visible_in_tree()).size()==1 and pane.size.x>=extent.x-16,"single editing pane should use screen width "+str([i,pane.size,extent]))
			if i==1:
				await tap(v,d._view_tabs[3],false)
				await settle()
				var program=d.program_desk
				expect(program.is_visible_in_tree() and program.preview.size.x>100 and d.size.x<=extent.x+1,"opening bill at "+str(extent))
				var prior:=d.doc.book.duplicate(true)
				var words:="抬起左脚，向观众挥手。".repeat(6)
				program.fields[1].text=words
				program.fields[1].text_changed.emit()
				await settle()
				var restored:=""
				for page in program.pages: restored+=page.lines[2]+page.lines[3]
				expect(program.pages.size()>1 and restored==words and d.doc.book.acts[0].events==prior.acts[0].events,"paginated copy is independent of scoring")
				d.doc.undo()
				await settle()
				expect(d.doc.book==prior and program.fields[1].text.is_empty(),"undo opening copy")
				var multi:TextEdit=program.fields[1]
				multi.text="拿起杯子。\n举过头顶。\n放回去。"
				multi.set_caret_line(2)
				multi.set_caret_column(4)
				multi.text_changed.emit()
				await settle()
				expect(program.page==1 and program.preview.proof.lines[2]=="放回去。" and d.doc.book.acts[0].bill_action==multi.text,"multiline typing follows proof page")
				d.doc.undo()
				await settle()
				d._switch_view(true)
				await settle()
				expect(d.size.x<=extent.x+1 and d.size.y<=extent.y+1 and d.tray.get_global_rect().end.y<=extent.y+1,"stage overflow "+str([extent,d.size,d.tray.get_global_rect()]))
				expect(d.tray.get_node("Ring").get_global_rect().end.x<=extent.x+1,"all six props accessible")
				await tap(v,d.tray.get_node("Cup"),true)
				await settle()
				expect(d.layout_key!="" and d.layout_view.visible,"stage tray touch "+str(extent))
			if small and i==1:
				d._switch_view(false)
				await settle()
				var card:GraphNode=d.graph.cards.values()[0]
				var top:float=card.position_offset.y*d.graph.zoom-d.graph.scroll_offset.y
				expect(top>=50 and top<d.graph.size.y-36,"title below graph tools: "+str(top))
			if OS.get_cmdline_user_args().has("--capture") and small and i==1:
				await RenderingServer.frame_post_draw
				expect(v.get_texture().get_image().save_png("user://compact_"+str(extent.x)+".png")==OK,"screen capture")
		if small:
			tabs.show_page(1)
			await settle()
			var before:int=d.doc.book.acts[0].events.size()
			await tap(v,d.event_tools.get_child(0),false)
			await settle()
			expect(d.doc.book.acts[0].events.size()==before+1,"create event")
			d._check_book()
			await settle()
			expect(d.props.is_visible_in_tree(),"diagnostics visible")
			tabs.toolbars[0].ensure_control_visible(d.undo_btn)
			await settle()
			await tap(v,d.undo_btn,false)
			await settle()
			expect(d.doc.book.acts[0].events.size()==before,"history across pages")
	await check_phone(v,d)
	print("Workshop compact: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
