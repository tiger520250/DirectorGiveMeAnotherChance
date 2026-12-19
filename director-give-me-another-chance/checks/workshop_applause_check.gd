extends SceneTree
const Stage=preload("res://theatre/theatre.tscn")
const S=preload("res://workshop/core/schema.gd")
const Exchange=preload("res://workshop/runtime/book_exchange.gd")
var errors:=0
var checks:=0
func _initialize(): run.call_deferred()
func expect(value:bool, what:String):
	checks+=1
	if not value:
		errors+=1
		push_error(what)
func wait_frames(n:int):
	for i in n: await process_frame
func lift(body):
	var p:Vector2=body.controls[0]
	body.begin(0,p)
	for i in 24:
		body.aim_drag(p.lerp(Vector2(body.controls[10].x-55,172),(i+1)/24.0))
		await physics_frame
	body.finish()
const Shelf=preload("res://checks/support/fixture_library.gd")
const Doc=preload("res://workshop/core/document.gd")
var stage
var detail
var pointer
func swipe(a: Vector2, delta: Vector2, id := -1) -> void:
	var p: Vector2 = detail.view.position + a - stage.body.position
	pointer.press(id,p)
	for j in 12:
		pointer.move(id,p+delta*(j+1)/12)
		await physics_frame
	pointer.release(id,p+delta)
	await wait_frames(3)


func tap(word: String) -> void:
	if not detail.visible: expect(false,"speech closed before "+word);return
	var index: int = detail.view.bubbles.find(word)
	expect(index>=0,"missing bubble "+word)
	if index<0: return
	var at: Vector2 = detail.view.position+detail.view.center(index)-stage.body.position
	pointer.press(1,at)
	pointer.release(1,at)
	await wait_frames(2)
func pull(sign_lip: int) -> void:
	if not detail.visible:expect(false,"closed before lip drag");return
	await swipe(detail.view.ANCHOR+Vector2(0,30*sign_lip),Vector2(0,79*sign_lip),2)
func face_and_voice(play,source:String):
	stage=play.stage
	detail=stage.detail
	pointer=stage.pointer
	var cues:Array=play.book.acts[0].events
	var face_id:String=cues[1].id
	var voice_id:String=cues[2].id
	expect(play.runner.event_id==face_id and not play.runner.finished,source+" neutral brow must wait: "+str([play.runner.event_id,play.scores]))
	if play.runner.event_id!=face_id: return
	stage.activate("face")
	await wait_frames(22)
	if not detail.visible: expect(false,source+" open face");return
	var view=detail.view
	var point:Vector2=view.ORIGIN+view.paint.anchor(view.pose,0)*view.ZOOM
	await swipe(point,Vector2(0,-34),3)
	if detail.visible: detail.close()
	await wait_frames(55)
	expect(play.runner.event_id==voice_id and not play.runner.finished,source+" brow advances: "+str(play.scores))
	if play.runner.event_id!=voice_id: return
	stage.activate("talk")
	await wait_frames(22)
	if not detail.visible: expect(false,source+" open mouth");return
	for word in ["让","我","来"]: await tap(word)
	expect(play.runner.event_id==voice_id and not play.runner.finished,source+" selection alone must wait")
	await pull(-1)
	await pull(1)
	expect(not play.runner.finished and detail.visible,source+" last word missing")
	await pull(-1)
	await wait_frames(48)
	expect(not detail.visible and play.runner.event_id in ["reply","clap"],source+" completed spoken phrase")


func run():
	var shelf:=Shelf.new("user://"+S.uid("applause_test"))
	shelf.refresh()
	var doc:=Doc.new()
	if shelf.open("applause",doc)!="": push_error("missing lesson");quit(1);return
	var packed:=preload("res://workshop/core/package.gd").pack_book(doc.book)
	if packed.error!="": push_error(packed.error);quit(1);return
	for index in 2:
		var house=preload("res://workshop/runtime/playhouse.tscn").instantiate()
		root.add_child(house)
		var role:String=doc.book.roles[index].id
		var error:String=house.launch(doc.book,false,"","",{"role":role})
		if error!="": push_error(error);quit(1);return
		var play=house.play
		play.stage.sound.enabled=false
		var fx:=[]
		play.runner.effect_requested.connect(func(e):fx.append(e.kind))
		await wait_frames(25)
		if index==0:
			await lift(play.stage.body)
			await wait_frames(74)
			await face_and_voice(play,"newcomer")
		else:
			for i in 540:
				if play.runner.event_id=="reply": break
				await process_frame
			expect(play.runner.event_id=="reply" and fx.is_empty(),"waiting for partner: "+play.runner.event_id)
			await wait_frames(60)
			expect(play.runner.event_id=="reply" and fx.is_empty(),"must wait for actual partner input")
			var body=play.stage.body
			var origin:Vector2=body.controls[1]
			body.begin(1,origin)
			for frame in 24:
				body.aim_drag(origin.lerp(Vector2(body.controls[10].x+55,172),(frame+1)/24.0))
				await physics_frame
			body.finish()
		for i in 330:
			if play.runner.finished: break
			await process_frame
		expect(play.runner.result=="end" and fx.count("applause")==1,"one applause for "+role+" at "+play.runner.event_id+str(fx))
		house.leave()
		await wait_frames(5)
	print("Workshop applause: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
