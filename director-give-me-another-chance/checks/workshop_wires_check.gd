extends SceneTree
const Desk = preload("res://workshop/ui/workbench.gd")
const Library = preload("res://checks/support/fixture_library.gd")
var desk: Desk
var failures:=0
var checks:=0
func _initialize(): run.call_deferred()
func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func settle(frames:=9):
	for i in frames: await process_frame
func capture(label:String):
	if not OS.get_cmdline_user_args().has("--capture"): return
	await settle(28)
	await RenderingServer.frame_post_draw
	var file:=OS.get_environment("TEMP").path_join("director-graph-"+label+".png")
	root.get_texture().get_image().save_png(file)
	print(file)
func mouse(pos:Vector2, down:bool):
	var ev:=InputEventMouseButton.new()
	ev.position=pos
	ev.button_index=MOUSE_BUTTON_LEFT
	ev.pressed=down
	ev.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(ev,true)
func move(pos:Vector2,held:=false):
	var ev:=InputEventMouseMotion.new()
	ev.position=pos
	ev.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(ev,true)
func click(pos:Vector2):
	move(pos)
	mouse(pos,true)
	await settle(2)
	mouse(pos,false)
	await settle()
func drag(a:Vector2,b:Vector2):
	move(a)
	mouse(a,true)
	for i in range(1,13):
		move(a.lerp(b,i/12.0),true)
		await process_frame
	mouse(b,false)
	await settle()
func tap_option(text:String):
	for btn in desk.props.find_children("*","Button",true,false):
		if btn.text==text and btn.is_visible_in_tree():
			await click(btn.get_global_rect().get_center())
			return true
	return false
func run():
	desk=Desk.new()
	desk.local_library=Library.new("user://ticket_preview")
	root.add_child(desk)
	desk.local_library.refresh()
	check(desk.local_library.open("last_cup",desk.doc)=="" and not desk.doc.dirty,"open a clean builtin from library")
	desk.act_id=desk.doc.book.entry
	await settle()
	check(not desk.graph.scenery.is_processing(),"hidden theatre sleeps")
	desk._switch_view(false)
	await settle(26)
	check(desk.graph.scenery.clock>0 and desk.graph.scenery.is_processing(),"opening the graph wakes the theatre")
	var graph:=desk.graph
	var card:GraphNode=graph.cards.pick
	check(card.get_child(1).get_child(0).text.contains("第二幕 · 敬观众 · 举杯致意"),"cross-act destination")
	await capture("entry")
	await click(card.get_node("AddBranch").get_global_rect().get_center())
	check(desk.section=="new_route" and desk.route_words.field=="verb","add branch from card")
	await capture("choice")
	await click(card.global_position+Vector2(60,16))
	check(desk.section=="" and desk.panel=="event","tap selected title to get back to event")
	await click(card.get_child(1).global_position+Vector2(75,14))
	check(desk.section=="grab" and desk.route_words.field=="target","tap condition text")
	await click(card.get_child(1).get_child(0).get_global_rect().get_center())
	check(desk.section=="grab" and desk.route_words.field=="next","tap cross-act destination")
	await click(card.get_node("AddBranch").get_global_rect().get_center())
	check(await tap_option("摔倒"),"pick fall")
	await settle(20)
	check(desk.doc.book.acts[0].events[0].routes.size()==2 and desk.route_words.field=="next","add picked condition only")
	card=graph.cards.pick
	if card.get_output_port_count()>1:
		graph.scroll_offset=card.position_offset*graph.zoom-Vector2(60,105)
		await settle()
		var a:=card.global_position+card.get_output_port_position(1)*graph.zoom
		var b:=a+Vector2(133,13)
		await drag(a,b)
		var cues:Array=desk.doc.book.acts[0].events
		check(cues.size()==2 and cues[0].routes[1].to==cues[1].id,"drag from branch to empty space")
		check(graph.scenery.applause>=0.0 and not graph.scenery.look_up,"director reacts after drop")
		await capture("extended")
		if cues.size()==2:
			var dest:GraphNode=graph.cards[cues[1].id]
			card=graph.cards.pick
			a=card.global_position+card.get_output_port_position(1)*graph.zoom
			b=dest.global_position+dest.get_input_port_position(0)*graph.zoom
			await click((a+b)/2)
			check(desk.section==cues[0].routes[1].id and desk.route_words.field=="next","click actual wire")
			await capture("edit")
			check(await tap_option("断开连线"),"disconnect wire action")
			check(desk.doc.book.acts[0].events[0].routes[1].to=="","disconnected")
			await settle(14)
			card=graph.cards.pick
			dest=graph.cards[cues[1].id]
			a=card.global_position+card.get_output_port_position(1)*graph.zoom
			b=dest.global_position+dest.get_input_port_position(0)*graph.zoom
			await drag(a,dest.get_global_rect().get_center())
			check(desk.doc.book.acts[0].events[0].routes[1].to==cues[1].id,"reconnect by dropping on whole card")
			desk.doc.undo()
			desk.doc.undo()
			desk.doc.undo()
			await settle()
			check(desk.doc.book.acts[0].events.size()==1 and desk.doc.book.acts[0].events[0].routes[1].to=="","undo autolink and create in one operation")
	desk._locate("toast")
	await settle(20)
	await capture("branches")
	for node in graph.cards.values():
		check(graph.get_global_rect().encloses(node.get_global_rect()),"all cards in view after inspector resize: "+node.title)
	var strip:=graph.get_menu_hbox()
	for hint in ["缩小","还原大小"]:
		for b in strip.get_children():
			if b is Button and b.tooltip_text==hint and b.is_visible_in_tree():
				await click(b.get_global_rect().get_center())
				break
		check(graph.zoom<1 if hint=="缩小" else is_equal_approx(graph.zoom,1.0),"zoom: "+hint)
	var first:GraphNode=graph.cards.toast
	await click(first.get_child(1).global_position+Vector2(60,14))
	check(desk.section=="salute" and desk.route_words.field=="details","open grouped conditions")
	desk.show_story()
	await settle()
	check(not graph.scenery.is_processing(),"leaving the graph stops scenery updates")
	desk.queue_free()
	await settle()
	print("Workshop graph interaction: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
