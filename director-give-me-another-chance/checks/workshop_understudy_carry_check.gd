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
func grab(play,hand:int,box):
	var body=play.stage.body
	body.begin(hand,body.controls[hand])
	body.aim_drag(box.position+Vector2(-68 if hand==1 else 68,-64))
	await frames(28)
	body.finish()
	play.stage.props.offer(hand)
	await frames(2)
	play.stage.props.take()
	await frames(12)

func take_as_guest(p,hand:int,target:Vector2):
	var actor=p.stage.pointer.body
	actor.begin(hand,actor.controls[hand])
	actor.aim_drag(target)
	var box=p.items.luggage
	for i in 45:
		await physics_frame
		if p.directed_props.nearby(hand)==box: break
	actor.finish()
	p.stage.pointer.focused=hand
	p.stage.pointer.context_open=true
	p.directed_props.command("take")
	expect(p.lift.groups[box].size()==1,"first palm did not attach on contact")
	await frames(10)
func try_lift(book:Dictionary):
	var house=House.instantiate()
	root.add_child(house)
	var err:String=house.launch(book,true,"","",{"role":"left"})
	if err!="": push_error(err);quit(1);return
	var p=house.play
	p.stage.sound.enabled=false
	house._pause()
	var box=p.items.luggage
	expect(p.direct_actor("right") and p.lift.groups[box].is_empty(),"take over before first grip")
	house._pause()
	await frames(4)
	await take_as_guest(p,0,box.position+Vector2(78,-64))
	expect(p.lift.groups[box].size()==1 and p.lift.groups[box][0].role=="right" and not box.shared,"guest first grip: "+str(p.lift.groups[box]))
	house._pause()
	expect(p.direct_actor("left"),"return to second carrier")
	house._pause()
	await grab(p,1,box)
	expect(box.shared and p.lift.groups[box].size()==2,"completed manual lift: "+str(p.lift.groups[box]))
	house.queue_free()
	await frames(4)
func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/porters.json")).book
	expect(Casting.solo(book).size()==2,"either side selectable")
	await try_lift(book)
	var after:Dictionary=book.acts[0].duplicate(true)
	after.id="depart"
	after.entry="journey"
	after.inherit=[{"role":"left","field":"props"},{"role":"right","field":"props"}]
	after.events=[after.events[1].duplicate(true)]
	after.events[0].id="journey"
	after.events[0].seconds=10.0
	after.events[0].routes[0].id="done"
	book.acts[0].events[1].routes[0].to="journey"
	book.acts.append(after)
	for key in ["left","right","debug"]:
		var testing:bool=key=="debug"
		if testing: key="left"
		var house=House.instantiate()
		root.add_child(house)
		var err:String=house.launch(book,testing,"","",{"role":key})
		if err!="": push_error(err);quit(1);return
		var p=house.play
		p.stage.sound.enabled=false
		var other:="right" if key=="left" else "left"
		var body=p.stage.body
		var mate=p.ensemble.actors[other]
		var hand:=1 if key=="left" else 0
		var box=p.items.luggage
		await frames(64)
		expect(p.lift.groups[box].size()==1 and mate.carrying[1-hand] and not box.shared,"reserved "+other+str([mate.controls,box.position,box.extent(),p.understudy.carry.notes,p.lift.groups[box]]))
		expect(not body.carrying[hand] and p.runner.event_id=="serve","no automatic human grip")
		await grab(p,hand,box)
		expect(box.shared,"both hands attached "+str([p.lift.groups[box],body.controls[hand],mate.controls[1-hand]]))
		if testing:
			house._pause()
			var slots:Array=p.lift.groups[box].duplicate(true)
			expect(p.direct_actor(other) and box.shared and p.lift.groups[box]==slots,"taking control dropped the shared box")
			expect(p.direct_actor(key) and p.lift.groups[box]==slots and body.carrying[hand] and mate.carrying[1-hand],"returning control changed hands")
			house._pause()
		await frames(135)
		expect(p.runner.event_id=="serve" and box.position.y>580,"gripping does not win")
		p.stage.props.drop(box)
		await frames(12)
		expect(not body.carrying[hand] and not mate.carrying[1-hand] and not box.shared,"release both")
		await frames(90)
		await grab(p,hand,box)
		expect(box.shared,"regrip "+str([p.lift.groups[box],box.position,p.understudy.carry.notes]))
		var y:float=mate.controls[1-hand].y
		body.begin(hand,body.controls[hand])
		body.aim_drag(body.controls[hand]+Vector2(0,-75))
		await frames(38)
		body.finish()
		expect(mate.controls[1-hand].y<y-30 and box.position.y<570 and p.runner.event_id=="serve","lift follows "+str([box.position,y,mate.controls[1-hand],p.understudy.carry.notes]))
		await frames(115)
		expect(p.runner.event_id=="thanks","held clear of floor "+str([p.runner.event_id,box.position,p.understudy.carry.notes]))
		expect(box.shared,"finishing lift cue preserves both grips")
		await frames(160)
		expect(p.runner.act_id=="depart" and p.runner.event_id=="journey","changed act")
		var next=p.items.luggage
		expect(next.shared and p.lift.owners(next).size()==2 and p.ensemble.actors[other].carrying[1-hand] and body.carrying[hand],"two live grips after act change: "+str([p.lift.groups[next],p.opening.warnings]))
		p.stage.props.drop(next)
		await frames(50)
		expect(not next.shared and next.resting and not body.carrying[hand] and not p.ensemble.actors[other].carrying[1-hand],"released inherited item lands once")
		house.queue_free()
		await frames(4)
	var solo=House.instantiate()
	root.add_child(solo)
	book.acts[0].opening.actors[1].x=1200
	var problem:String=solo.launch(book,false,"","",{"role":"left"})
	if problem!="": push_error(problem);quit(1);return
	var scene=solo.play
	scene.stage.sound.enabled=false
	var luggage=scene.items.luggage
	var helper=scene.ensemble.actors.right
	await frames(8)
	await grab(scene,1,luggage)
	expect(scene.stage.body.carrying[1] and not luggage.shared,"player can reserve first")
	await frames(185)
	expect(helper.rig.position.x<1100 and luggage.shared,"NPC reaches existing grip from afar: "+str([helper.rig.position,scene.understudy.carry.notes,scene.lift.groups[luggage],helper.controls[0],helper.feet]))
	expect(scene.runner.event_id=="serve","approach cannot pass without lift")
	solo.queue_free()
	await frames(4)
	print("Workshop understudy carry: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
