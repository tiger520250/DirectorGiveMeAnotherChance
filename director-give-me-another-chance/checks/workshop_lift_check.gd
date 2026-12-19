extends SceneTree
const Stage=preload("res://theatre/theatre.tscn")
const S=preload("res://workshop/core/schema.gd")
var errors:=0
var checks:=0
func _initialize(): run.call_deferred()
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func frames(n:int):
	for i in n: await physics_frame
func run():
	var a=Stage.instantiate()
	var b=Stage.instantiate()
	for s in [a,b]:
		root.add_child(s)
		s.sound.enabled=false
	await frames(55)
	if not a.room.host() or not b.room.join("127.0.0.1"): push_error("join failed");quit(1);return
	await frames(145)
	var host=a.room.exchange
	var guest=b.room.exchange
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	var opening:Dictionary=book.acts[0].opening
	opening.actors[0].x=686
	opening.actors[1].x=1030
	var op=preload("res://workshop/core/opening.gd")
	var crate:Dictionary=op.default_item("Crate","pair",858)
	op._set_grips(crate,[{"role":"left","hand":1},{"role":"right","hand":0}])
	opening.props=[crate]
	var cue:Dictionary=book.acts[0].events[0]
	for c in cue.routes[0].when.children:
		c.kind="hold_prop"
		c.ref="pair"
		c.seconds=0.8
	var err:String=host.invite(book)
	if err!="": push_error(err);quit(1);return
	await frames(12)
	guest.accept(book)
	await frames(15)
	host.choose("left")
	guest.choose("right")
	await frames(12)
	host.confirm(true)
	guest.confirm(true)
	await frames(12)
	host.begin()
	await frames(20)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g: push_error("no live show");quit(1);return
	var player=h.play.stage.body
	var friend=g.play.stage.body
	var box=h.play.items.pair
	var duplicate=g.play.items.pair
	print("positions ",box.position," / ",duplicate.position," hands ",player.controls[1]," / ",friend.controls[0]," dimensions ",box.size)
	expect(box.shared and duplicate.shared and box.grips==[1] and duplicate.grips==[0],"each actor has only its own grip")
	expect(not player.shared_grip and not friend.shared_grip and not player.carrying[0] and not friend.carrying[1],"unused hand stays independent")
	expect(is_equal_approx(player.load_weight,box.weight/2) and is_equal_approx(friend.load_weight,box.weight/2),"half load on both")
	expect(h.run.event_id=="serve" and g.run.event_id=="serve","no premature completion")
	var captured:Dictionary=h.play._capture()
	expect(captured.props.size()==1 and captured.props[0].grips==crate.grips,"both grips survive capture")
	var next:Dictionary=book.acts[0].duplicate(true)
	next.opening.props=[]
	next.inherit=[{"field":"props","role":"left"},{"field":"props","role":"right"}]
	var inherited:Dictionary=op.resolve(next,captured)
	expect(inherited.stage.props.size()==1 and inherited.stage.props[0].grips==crate.grips,"both grips inherit together")
	var start_y:float=box.position.y
	friend.begin(0,friend.controls[0])
	friend.aim_drag(friend.controls[0]+Vector2(5,-100))
	await frames(40)
	friend.finish()
	await frames(16)
	print("after lift ",box.position," / ",duplicate.position," rot ",box.rotation," / ",duplicate.rotation)
	expect(box.position.y<start_y-15 and absf(box.rotation)>0.1,"raising one hand tilts the crate")
	expect(box.position.distance_to(duplicate.position)<3 and absf(box.rotation-duplicate.rotation)<0.05,"matching transform")
	expect(h.run.event_id=="thanks" and g.run.event_id=="thanks","both roles credited with holding crate")
	g.play.stage.props.drop(duplicate)
	await frames(60)
	expect(not box.shared and not duplicate.shared and not player.carrying[1] and not friend.carrying[0],"guest release frees both hands")
	expect(box.resting and duplicate.resting and box.position.distance_to(duplicate.position)<3,"box landed on both stages")
	print("landed ",box.position," / ",duplicate.position)
	var pos:Vector2=box.position
	expect(not h.play.stage.props.palm_on_top(box,player,0),"outside the box remains ungrabbable")
	player.begin(1,player.controls[1])
	player.aim_drag(pos+Vector2(-68,-64))
	friend.begin(0,friend.controls[0])
	friend.aim_drag(pos+Vector2(68,-64))
	await frames(36)
	friend.finish()
	await frames(10)
	print("regrip hands ",player.controls[1]," / ",friend.controls[0]," box ",box.position)
	g.play.stage.props.offer(0)
	await frames(4)
	g.play.stage.props.take()
	await frames(12)
	expect(not box.lifted() and friend.carrying[0] and not player.carrying[1],"one guest grip reserves the box but cannot lift")
	player.finish()
	h.play.stage.props.offer(1)
	await frames(2)
	print("local candidate ",h.play.stage.props.candidate," touching ",h.play.stage.props._on_top(box,1)," top ",box.top()," hand ",player.controls[1]," contact ",player.contacts," groups ",h.play.lift.groups[box])
	h.play.stage.props.take()
	await frames(16)
	print("final groups ",h.play.lift.groups[box]," guest ",g.play.lift.groups[duplicate])
	expect(box.shared and duplicate.shared and h.play.lift.owners(box).size()==2,"second hand picks up grounded box")
	h.play.stage.props.drop(box)
	await frames(20)
	expect(not player.carrying[1] and not friend.carrying[0] and not duplicate.shared,"host release also clears both hands")
	h.house.leave()
	await frames(16)
	var porters:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/porters.json")).book
	err=host.invite(porters)
	if err!="": push_error(err);quit(1);return
	await frames(12)
	guest.accept(porters)
	await frames(16)
	host.choose("left")
	guest.choose("right")
	await frames(12)
	host.confirm(true)
	guest.confirm(true)
	await frames(12)
	host.begin()
	await frames(36)
	h=a.room.workshop.live
	g=b.room.workshop.live
	if not h or not g: push_error("porters did not launch");quit(1);return
	box=h.play.items.luggage
	duplicate=g.play.items.luggage
	expect(not box.shared and not duplicate.shared and box.resting,"new show starts on ground")
	for side in [h,g]:
		var slot:=1 if side==h else 0
		var local=side.play.stage.body
		local.begin(slot,local.controls[slot])
		local.aim_drag(box.position+Vector2(-68 if slot==1 else 68,-64))
		await frames(28)
		local.finish()
		side.play.stage.props.offer(slot)
		await frames(2)
		side.play.stage.props.take()
		await frames(12)
	expect(box.shared and duplicate.shared,"host then guest lift in playable sample")
	await frames(135)
	expect(h.run.event_id=="serve" and g.run.event_id=="serve","holding on floor does not complete the lift")
	for side in [h,g]:
		var slot:=1 if side==h else 0
		var local=side.play.stage.body
		local.begin(slot,local.controls[slot])
		local.aim_drag(local.controls[slot]+Vector2(0,-75))
	await frames(38)
	h.play.stage.body.finish()
	g.play.stage.body.finish()
	expect(box.position.y<570 and h.run.event_id=="serve","both move the box before timer completes")
	await frames(115)
	expect(h.run.event_id=="thanks" and g.run.event_id=="thanks","both complete the porter scene")
	g.house.leave()
	await frames(18)
	b.room.leave(false)
	a.room.leave(false)
	b.queue_free()
	a.queue_free()
	for i in 24:
		OS.delay_msec(12)
		await process_frame
	print("Workshop joint lift: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
