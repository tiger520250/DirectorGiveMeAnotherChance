extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const Plan=preload("res://workshop/ui/floorplan.gd")
const S=preload("res://workshop/core/schema.gd")
var errors:=0
var total:=0
var moves:=[]
var creates:=[]
func expect(ok:bool,text:String):
	total+=1
	if not ok:
		errors+=1
		push_error(text)
func _initialize(): run.call_deferred()
func touch(plan,point:Vector2,down:bool,cancel:=false):
	var ev:=InputEventScreenTouch.new()
	ev.index=2
	ev.position=point
	ev.pressed=down
	ev.canceled=cancel
	plan._gui_input(ev)
func drag(plan,point:Vector2,index:=2):
	var ev:=InputEventScreenDrag.new()
	ev.index=index
	ev.position=point
	plan._gui_input(ev)
func run():
	var desk=Desk.new()
	root.add_child(desk)
	var b:=S.blank("小剧场")
	desk.doc._adopt(b,"",false)
	for i in 6: await process_frame
	var graph=desk.graph
	var node=graph.cards.values().front()
	graph.create_at.connect(func(at): creates.append(at))
	var dbl:=InputEventMouseButton.new()
	dbl.button_index=MOUSE_BUTTON_LEFT
	dbl.double_click=true
	dbl.pressed=true
	dbl.position=(node.position_offset+node.size*0.5)*graph.zoom-graph.scroll_offset
	graph.gui_input.emit(dbl)
	expect(creates.is_empty(),"double click card should not create an event")
	dbl.position+=Vector2(node.size.x+80,0)*graph.zoom
	graph.gui_input.emit(dbl)
	expect(creates.size()==1,"double click on canvas creates one event")
	desk.queue_free()
	await process_frame
	var plan=Plan.new()
	root.add_child(plan)
	plan.size=Vector2(752,423)
	plan.show_plan(b.acts[0],b.roles,"")
	plan.moved.connect(func(id,pt):moves.append([id,pt]))
	var actor=b.acts[0].opening.actors[0].role
	plan._boxes[actor]=Rect2(460,350,80,140)
	var at:Vector2=plan.origin()+Vector2(500,420)*plan.fit()
	touch(plan,at,true)
	drag(plan,at+Vector2(6,0))
	touch(plan,at,false)
	expect(moves.is_empty(),"tap must not move the actor")
	touch(plan,at,true)
	drag(plan,at+Vector2(45,0),3)
	touch(plan,at,false)
	expect(moves.is_empty(),"second finger must not steal drag")
	touch(plan,at,true)
	drag(plan,at+Vector2(45,0))
	touch(plan,at,false,true)
	expect(moves.is_empty(),"cancel rolls back")
	touch(plan,at,true)
	drag(plan,at+Vector2(45,0))
	touch(plan,at+Vector2(45,0),false)
	expect(moves.size()==1 and moves[0][0]==actor and absf(moves[0][1].x-(500.0+45.0/plan.fit()))<0.1,"one move with correct scale and preserved offset")
	var blank:=Vector2(115,120)
	var origin:Vector2=plan.origin()
	touch(plan,blank,true)
	drag(plan,blank+Vector2(-37,51))
	touch(plan,blank+Vector2(-37,51),false)
	expect((plan.origin()-origin).distance_to(Vector2(-37,0))<0.01 and moves.size()==1,"touch pan locks the floor at 100% and leaves actor intact")
	plan.zoom_at(9.0)
	expect(plan.zoom_factor==plan.MAX_ZOOM,"zoom ceiling")
	plan.reset_view()
	var middle:=InputEventMouseButton.new()
	middle.button_index=MOUSE_BUTTON_MIDDLE
	middle.position=at
	middle.pressed=true
	plan._gui_input(middle)
	var motion:=InputEventMouseMotion.new()
	motion.position=at+Vector2(24,-16)
	plan._gui_input(motion)
	middle.pressed=false
	middle.position=motion.position
	plan._gui_input(middle)
	expect((plan.origin()-origin).distance_to(Vector2(24,0))<0.01 and moves.size()==1,"middle over actor pans with the same floor lock")
	plan.zoom_at(2.0)
	var zoomed:Vector2=plan.origin()
	touch(plan,blank,true)
	drag(plan,blank+Vector2(-37,51))
	touch(plan,blank+Vector2(-37,51),false)
	expect((plan.origin()-zoomed).distance_to(Vector2(-37,51))<0.01 and moves.size()==1,"zoomed camera can move vertically without moving the actor")
	plan.queue_free()
	await process_frame
	print("Workshop input: ",total," checks, ",errors," failures")
	quit(int(errors>0))
