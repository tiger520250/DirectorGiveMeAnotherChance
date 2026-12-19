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

var stage
var detail
var pointer
var words:=[]
func wait(n: int) -> void:
	for i in n: await physics_frame
func swipe(a: Vector2, delta: Vector2, id := -1) -> void:
	var p: Vector2 = detail.view.position + a - stage.body.position
	pointer.press(id,p)
	for j in 12:
		pointer.move(id,p+delta*(j+1)/12)
		await physics_frame
	pointer.release(id,p+delta)
	await wait(3)


func move_hand(target: Vector2, id := -1) -> void:
	var origin: Vector2 = detail.view.glove
	await swipe(origin,target-origin,id)
	expect(detail.view.glove.distance_to(target)<0.001,"glove target "+str(target)+" actual "+str(detail.view.glove)+" offset "+str(detail.view.glove-target))




func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/telegram.json")).book
	var house=House.instantiate()
	root.add_child(house)
	var err:String=house.launch(book,false)
	if err!="":push_error(err);quit(1);return
	var p=house.play
	stage=p.stage
	stage.sound.enabled=false
	detail=stage.detail
	pointer=stage.pointer
	p.word_performed.connect(func(_who,text):words.append(text))
	await wait(12)
	expect(p.role=="keeper" and p.understudy.slots==["lead"],"required actor controls the envelope")
	stage.activate("inspect_Letter")
	await wait(30)
	expect(p.runner.event_id=="read" and detail.visible and detail.view.letter.step()==0 and p.understudy.voice.memories.lead.is_empty(),"no automatic opening or private knowledge")
	await move_hand(Vector2(-350,-133))
	await move_hand(detail.view.handle())
	await move_hand(Vector2(280,-133))
	await move_hand(detail.view.handle(),3)
	await move_hand(Vector2(0,-196),3)
	await move_hand(detail.view.handle())
	await move_hand(Vector2(224,205))
	await wait(12)
	expect(detail.view.partner_tool==detail.view.EYE and detail.view.gaze==detail.view.DOCK,"co-reader uses a separate eye")
	detail.close()
	await wait(130)
	expect(p.runner.event_id=="open" and words.is_empty() and p.understudy.reader.readers.is_empty(),"no reading while closed")
	stage.activate("inspect_Letter")
	await wait(92)
	expect(detail.visible and detail.view.seen[0].has(1) and detail.view.seen[3].has(0),"text revealed gradually")
	for i in 420:
		if p.runner.act_id=="reply":break
		await wait(1)
	expect(p.runner.act_id=="reply" and not detail.visible,"cross act from actual scan")
	expect(p.understudy.voice.memories.lead.get("note",{}).has("车站") and p.clues.is_empty(),"only substitute inherits the clue")
	await wait(105)
	expect(words==["别","别去","别去车站"] and p.runner.event_id=="stopped","real word unlock and response: "+str(words))
	house.queue_free()
	await wait(5)
	print("Workshop understudy reading: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
