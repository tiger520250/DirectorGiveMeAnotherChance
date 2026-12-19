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
func lift(body):
	var p:Vector2=body.controls[0]
	body.begin(0,p)
	for i in 24:
		body.aim_drag(p.lerp(Vector2(body.controls[10].x-55,172),(i+1)/24.0))
		await physics_frame
	body.finish()

func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	var restricted:=book.duplicate(true)
	restricted.roles[1].substitute=false
	expect(Casting.solo(restricted).keys()==["right"],"required human only")
	restricted.roles[0].substitute=false
	expect(Casting.solo(restricted).is_empty(),"two required players cannot start solo")
	for key in ["left","right"]:
		var house=House.instantiate()
		root.add_child(house)
		var err:String=house.launch(book,false,"","",{"role":key})
		if err!="": push_error(err);quit(1);return
		var p=house.play
		p.stage.sound.enabled=false
		var other:="right" if key=="left" else "left"
		var body=p.ensemble.actors[other]
		expect(p.role==key and p.understudy.slots==[other],"selected role")
		var wrist:=1 if other=="left" else 0
		var before:Vector2=body.controls[wrist]
		# 两侧都是平地，不再为左侧替演预留走下排练室台阶的时间。
		expect(body.surface_y(280)==688 and body.ground_at(280)==688,"flat stage for substitute: "+other)
		await frames(17)
		var midway:Vector2=body.controls[wrist]
		await frames(110)
		var score:Dictionary=p.Scorer.evaluate(book.assets[0],body)
		expect(before.distance_to(midway)>10 and midway.distance_to(body.controls[wrist])>10,"visible transition: "+other+str([before,midway,body.controls[wrist]]))
		expect(score.matched,"substitute raises a real arm: "+str(score)+" "+str(body.controls))
		expect(p.runner.event_id=="serve" and not p.Scorer.evaluate(book.assets[0],p.stage.body).matched,"NPC cannot pass on behalf of human")
		await lift(p.stage.body)
		await frames(56)
		expect(p.runner.event_id=="thanks","duet passed after human wave: "+str(p.runner.event_id)+str(p.Scorer.evaluate(book.assets[0],body))+str(p.Scorer.evaluate(book.assets[0],p.stage.body)))
		house.queue_free()
		await frames(4)
	print("Workshop understudy: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
