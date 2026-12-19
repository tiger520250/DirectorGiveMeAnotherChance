extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
const ShowDriver = preload("res://workshop/runtime/performance.gd")
const Schema = preload("res://workshop/core/schema.gd")
var failed := false
var count := 0
func _initialize() -> void: call_deferred("run")
func expect(test: bool, message: String) -> void:
	count += 1
	if not test:
		failed = true
		push_error(message)
func frames(n: int) -> void:
	for i in n: await physics_frame
const Catalog=preload("res://workshop/assets/catalog.gd")
const PoseBridge=preload("res://workshop/runtime/pose_bridge.gd")
const Package=preload("res://workshop/core/package.gd")
func run() -> void:
	var stage = Stage.instantiate()
	root.add_child(stage)
	var play := ShowDriver.new()
	stage.add_child(play)
	var book:=Schema.blank()
	var person:String=book.roles[0].id
	book.roles.append(Schema.role("搭档","npc"))
	var other:String=book.roles[1].id
	var first:Dictionary=book.acts[0]
	first.opening.actors.append(Schema.actor(other,1050))
	var body=stage.body
	body.reset_pose(752)
	body.begin(0,body.controls[0])
	body.drag(Vector2(620,195))
	body.finish()
	body.arms[0].set_end_angle(0.42)
	body._shoe_roll[1]=0.12
	body._limbs(1.0)
	var asset:={"id":"arm","name":"招手","kind":"action","data":Catalog.capture("action",body)}
	var initial:Vector2=body.controls[0]
	print("initial hand ",initial)
	book.assets.append(asset)
	for entry in first.opening.actors: entry.action="arm"
	var next:=Schema.act("下一幕",book.roles)
	book.acts.append(next)
	next.opening.actors[0].x=620
	next.inherit=[{"role":person,"field":"action"}]
	first.events[0].routes.append(Schema.route({"kind":"timeout","seconds":20},next.entry))
	next.events[0].routes.append(Schema.route({"kind":"timeout","seconds":10},"@end"))
	var pack:=Package.pack_book(book)
	expect(pack.error=="",pack.error)
	if pack.error!="": quit(1); return
	var decoded:=Package.unpack_book(pack.bytes)
	expect(decoded.error=="",decoded.error)
	if decoded.error!="": quit(1); return
	var issue:=play.begin(decoded.book,true)
	expect(issue=="",issue)
	var npc=play.ensemble.actors[other]
	print("opening ",body.controls[0]," NPC ",npc.controls[0]," warnings ",play.opening.warnings)
	expect(initial.y<310 and body.controls[0].distance_to(initial)<5,"captured hand restored")
	expect(is_equal_approx(body.arms[0].end_angle,0.42) and is_equal_approx(body._shoe_roll[1],0.12),"wrist & shoe angle")
	await frames(35)
	expect(npc.controls[0].y<310 and body.controls[0].y<310,"both actors keep opening pose")
	body.begin(1,body.controls[1])
	body.aim_drag(Vector2(887,190))
	await frames(45)
	body.finish()
	await frames(24)
	var relative:Vector2=body.controls[1]-body.rig.position
	expect(body.controls[1].y<315,"take control")
	play.runner.force_route(first.events[0].routes[0].id)
	await frames(8)
	print("inherited ",body.controls[1]," hip ",body.rig.position," delta ",relative," warnings ",play.opening.warnings)
	expect(play.runner.act_id==next.id and play.opening.sources.has(person+":action"),"inherit")
	expect(absf(body.rig.position.x-620)<8 and (body.controls[1]-body.rig.position).distance_to(relative)<12,"relative pose, new stage mark")
	expect(play.ensemble.actors[other].controls[0].y>350,"unselected role resets")
	play.runner.start(play.book,next.id)
	await frames(6)
	expect(body.controls[1].y>350 and not play.opening.sources.has(person+":action"),"direct rehearsal defaults")
	play.stop_audio()
	stage.queue_free()
	# The dummy audio driver runs in real time even at fixed FPS.
	var deadline := Time.get_ticks_msec()+250
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	print("Workshop pose ",count," checks: ","FAILED" if failed else "passed")
	quit(1 if failed else 0)
