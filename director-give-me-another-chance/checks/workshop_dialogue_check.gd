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

const Diagnostics=preload("res://workshop/core/diagnostics.gd")
var heard:=[]
func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/encore.json")).book
	var issues=Diagnostics.new()
	issues.scan(book)
	expect(issues.errors==0,"sample references: "+str(issues.rows))
	var house=House.instantiate()
	root.add_child(house)
	var err:String=house.launch(book,false,"","",{"role":"left"})
	if err!="": push_error(err);quit(1);return
	var p=house.play
	p.stage.sound.enabled=false
	var partner=p.ensemble.actors.right
	p.word_performed.connect(func(who,text):heard.append([who,text]))
	await frames(10)
	expect(heard.is_empty(),"no line before smile")
	await frames(25)
	expect(p.Scorer.evaluate(book.assets[1],partner).matched,"real smile reached "+str(p.Scorer.evaluate(book.assets[1],partner)))
	var base:float=partner.rig.expression.jaw
	for i in 70:
		if not heard.is_empty():break
		await frames(1)
	expect(heard==[["right","再"]],"first token after face "+str(heard))
	await frames(9)
	expect(partner.rig.expression.jaw>base+0.18,"jaw opens on syllable")
	expect(p.stage.subtitle.contains("报幕员") and p.stage.subtitle.contains("再"),"actor caption")
	expect(p.runner.directions("right").has("voice"),"partial line not credited")
	await frames(150)
	expect(heard==[["right","再"],["right","再来"],["right","再来一次"],["right","再"],["right","再来"],["right","再来一次"]],"repeated line must use distinct step instances: "+str(heard))
	expect(absf(partner.rig.expression.jaw-base)<0.01,"jaw restored")
	expect(p.runner.event_id=="serve" and p.runner.directions("left").has("action"),"await real actor after both lines")
	await lift(p.stage.body)
	await frames(60)
	expect(p.runner.event_id=="thanks","human wave completes sequence")
	house.queue_free()
	await frames(5)
	heard.clear()
	var locked:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/telegram.json")).book
	locked.roles[0].substitute=true
	house=House.instantiate()
	root.add_child(house)
	err=house.launch(locked,true,"reply","answer",{"role":"keeper"})
	if err!="":push_error(err);quit(1);return
	p=house.play
	p.stage.sound.enabled=false
	p.word_performed.connect(func(who,text):heard.append([who,text]))
	p.clues={"note":{"车站":true}}
	await frames(96)
	expect(heard.is_empty() and p.runner.event_id=="answer","human reading memory cannot unlock substitute")
	expect(p.understudy.voice.notes.get("lead","").contains("车站"),"explain missing clue")
	p.understudy.voice.memories.lead={"note":{"车站":true}}
	await frames(90)
	expect(p.runner.event_id=="stopped" and heard.size()==3,"actor memory unlocks own line")
	house.queue_free()
	await frames(6)
	print("Workshop dialogue: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
