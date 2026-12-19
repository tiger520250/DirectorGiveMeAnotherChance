extends SceneTree
const House=preload("res://workshop/runtime/playhouse.tscn")
const Schema=preload("res://workshop/core/schema.gd")
const Casting=preload("res://workshop/core/casting.gd")
var checks:=0
var errors:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
func take_as_guest(p,hand:int,target:Vector2):
	var actor=p.stage.pointer.body
	actor.begin(hand,actor.controls[hand])
	actor.aim_drag(target)
	await frames(36)
	actor.finish()
	await frames(3)
	p.stage.pointer.focused=hand
	p.stage.pointer.context_open=true
	p.directed_props.command("take")
	await frames(10)
func try_private(book:Dictionary):
	var house=House.instantiate()
	root.add_child(house)
	var err:String=house.launch(book,true,"","",{"role":"left"})
	if err!="": push_error(err);quit(1);return
	var p=house.play
	p.stage.sound.enabled=false
	await frames(2)
	house._pause()
	var cup=p.items.water
	var twin=p.understudy.props.copies.right.water
	expect(p.direct_actor("right") and twin.visible and twin.modulate.a==1.0 and cup.modulate.a==0.0,"paused overlap: only the controlled cup should be solid")
	expect(p.directed_props.items().water==twin and twin!=cup,"wrong personal inventory")
	house._pause()
	await take_as_guest(p,0,twin.position)
	expect(p.ensemble.owner(twin)=="right" and not cup.lifted() and p.runner.personal_progress("right")==Vector2i(1,1),"wrong performer credited: "+str([p.ensemble.owner(twin),p.runner.personal_progress("right")]))
	var actor=p.stage.pointer.body
	actor.begin(0,actor.controls[0])
	actor.aim_drag(actor.controls[0]+Vector2(60,-95))
	await frames(35)
	actor.finish()
	expect(cup.modulate.a>0 and cup.modulate.a<0.5 and twin.modulate.a==1,"separated cups should differ")
	house._pause()
	expect(p.direct_actor("left") and cup.modulate.a==1 and twin.modulate.a<0.5 and p.directed_props.item_id(twin)=="water","return control and restore visible cup")
	house._pause()
	var body=p.stage.body
	body.begin(1,body.controls[1])
	body.aim_drag(cup.position)
	await frames(36)
	body.finish()
	p.stage.props.offer(1)
	await frames(3)
	p.stage.props.take()
	await frames(32)
	expect(cup.lifted() and p.ensemble.owner(twin)=="right" and p.runner.event_id=="thanks","independent pickup after handoff")
	house.queue_free()
	await frames(4)
func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/toast.json")).book
	expect(Casting.solo(book).size()==2,"either part playable")
	await try_private(book)
	for key in ["left","right"]:
		var house=House.instantiate()
		root.add_child(house)
		var err:String=house.launch(book,false,"","",{"role":key})
		if err!="": push_error(err);quit(1);return
		var p=house.play
		p.stage.sound.enabled=false
		var other:="right" if key=="left" else "left"
		var body=p.stage.body
		var hand:=1 if key=="left" else 0
		var cup=p.items.water
		var ghost=p.understudy.props.copies[other].water
		var start:Vector2=cup.position
		await frames(110)
		expect(ghost!=cup and ghost not in p.stage.props.items,"private ghost cannot be grabbed")
		expect(cup.position.distance_to(start)<1 and not cup.lifted() and p.ensemble.owner(ghost)==other,"only substitute holds cup: "+str([p.ensemble.owner(ghost),p.understudy.props.notes,ghost.position]))
		expect(p.runner.event_id=="serve" and p.runner.personal_progress(other)==Vector2i(1,1),"only substitute credited "+str(p.runner.event_id))
		body.begin(hand,body.controls[hand])
		body.aim_drag(cup.position)
		await frames(36)
		body.finish()
		p.stage.props.offer(hand)
		await frames(3)
		p.stage.props.take()
		await frames(32)
		expect(cup.lifted() and p.runner.event_id=="thanks","separate pickup")
		await frames(160)
		expect(p.runner.act_id=="farewell" and not is_instance_valid(ghost),"change act without stale copy")
		cup=p.items.water
		ghost=p.understudy.props.copies[other].water
		expect(cup.grips==[hand] and p.ensemble.owner(ghost)==other,"individual grip inheritance "+str([cup.grips,p.ensemble.owner(ghost),p.opening.warnings]))
		body.begin(hand,body.controls[hand])
		body.aim_drag(body.controls[hand]+Vector2(0,-132))
		await frames(34)
		body.finish()
		expect(p.runner.event_id!="safe_trip" and ghost.visible,"hold timer and independent ghost")
		await frames(72)
		expect(p.runner.event_id=="safe_trip","both clear table: "+str([p.runner.event_id,cup.position,ghost.position,p.understudy.props.notes]))
		p.stage.props.drop(cup)
		await frames(16)
		expect(not cup.lifted() and p.ensemble.owner(ghost)==other,"independent release")
		p.retry()
		await frames(6)
		var reset_copy=p.understudy.props.copies[other].water
		expect(not is_instance_valid(ghost) and p.ensemble.owner(reset_copy)==other and p.items.water.grips==[hand],"retry restores independent grips")
		house.queue_free()
		await frames(4)
	var first:Dictionary=book.acts[0].opening.props[0]
	first.erase("personal")
	first.owner="left"
	first.hand=1
	var shared=House.instantiate()
	root.add_child(shared)
	var problem:String=shared.launch(book,false,"","",{"role":"left"})
	if problem!="": push_error(problem);quit(1);return
	var perf=shared.play
	perf.stage.sound.enabled=false
	await frames(60)
	expect(perf.items.water.grips==[1] and perf.ensemble.owner(perf.items.water)=="left" and perf.runner.event_id=="serve","substitute cannot steal shared item")
	shared.queue_free()
	await frames(4)
	print("Workshop understudy items: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
