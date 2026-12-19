extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
const Driver = preload("res://workshop/runtime/performance.gd")
const Checks = preload("res://workshop/core/diagnostics.gd")
const Workbench = preload("res://workshop/ui/workbench.gd")
var stage
var detail
var pointer
var errors := 0
var assertions := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, msg: String) -> void:
	assertions+=1
	if not ok:
		errors+=1
		push_error(msg)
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
	check(detail.view.glove.is_equal_approx(target),"glove stays at release point")



func tap(word: String) -> void:
	var index: int = detail.view.bubbles.find(word)
	check(index>=0,"missing bubble "+word)
	if index<0: return
	var at: Vector2 = detail.view.position+detail.view.center(index)
	pointer.press(1,at)
	pointer.release(1,at)
	await wait(2)
func pull(sign_lip: int) -> void:
	await swipe(detail.view.ANCHOR+Vector2(0,30*sign_lip),Vector2(0,79*sign_lip),2)
func verify_speech() -> void:
	var speech := preload("res://actors/speech.gd").new()
	var short_line := {"words":["等","我"]}
	var long_line := {"words":["等","我","回来"]}
	speech.use_script([short_line,long_line],{})
	check(speech.choose("等") and speech.choose("我"),"shared prefix selected")
	check(speech.choices()==["回来"] and speech.terminal,"short sentence can finish or extend")
	check(speech.choose("回来") and speech.choices().is_empty(),"select longer alternative")
	var first := {"words":["车站"],"locks":{"车站":{"letter":"first","clue":"车站"}}}
	var second := {"words":["车票"],"locks":{"车票":{"letter":"second","clue":"车站"}}}
	speech.use_script([first,second],{"first":{"车站":true}})
	check(not speech.choose("车票") and speech.choose("车站"),"two letters with matching contents remain distinct")
	var many := []
	for index in 15: many.append({"words":[str(index)]})
	speech.use_script(many,{})
	check(speech.choices().size()==7 and speech.choose(speech.MORE) and speech.choose(speech.MORE) and speech.choose("14"),"navigate three pages")
	check(speech.words==["14"],"page control is never spoken")

func run() -> void:
	verify_speech()
	var panel := Workbench.new()
	root.add_child(panel)
	panel._load_file("res://checks/support/fixtures/station.json")
	await wait(3)
	panel._inspect("line:warn")
	var book := panel.doc.book.duplicate(true)
	var checks := Checks.new()
	checks.scan(book)
	check(checks.errors==0,"sample references: "+str(checks.rows))
	panel.queue_free()
	stage=Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled=false
	detail=stage.detail
	pointer=stage.pointer
	var driver := Driver.new()
	stage.add_child(driver)
	check(driver.begin(book,true)=="","launch")
	await wait(5)
	var run = driver.runner
	stage.activate("talk")
	await wait(4)
	await tap("别")
	await tap("去")
	check(not detail.view.line.known.has("车站"),"station is redacted")
	await tap("车站")
	check(detail.view.line.words.size()==2,"redacted word blocked")
	detail.close()
	stage.activate("inspect_Letter")
	await wait(5)
	check(run.event_id=="read","opened real letter")
	detail.close()
	await wait(4)
	check(run.event_id=="open","cancel rerouted to start")
	stage.activate("inspect_Letter")
	await wait(6)
	await move_hand(Vector2(-350,-133))
	await move_hand(detail.view.handle())
	await move_hand(Vector2(280,-133))
	await move_hand(detail.view.handle(),3)
	await move_hand(Vector2(0,-196),3)
	await move_hand(detail.view.handle())
	await move_hand(Vector2(224,205))
	await move_hand(detail.view.HAND_DOCK)
	check(detail.view.letter.step()==3,"unfolded by dragging glove")
	for i in detail.view.rows.size():
		var left: Vector2 = detail.view.cell(i,0)
		await swipe(detail.view.gaze,left-detail.view.gaze)
		var right: Vector2 = detail.view.cell(i,detail.view.rows[i].length()-1)
		await swipe(detail.view.gaze,right-detail.view.gaze,5)
		if i==3:
			check(driver.clues.get("note",{}).has("车站"),"read individual clue")
			check(run.event_id=="read","one clue does not finish the full letter")
	await wait(45)
	check(run.event_id=="answer" and not detail.visible,"reading leads to next act")
	check(driver.items.is_empty() and driver.clues.get("note",{}).has("车站"),"memory retained without the letter object")
	if errors>0: quit(1); return
	stage.activate("talk")
	await wait(5)
	await tap("别")
	await tap("去")
	await tap("车站")
	check(run.event_id=="answer","selecting does not advance")
	await pull(1)
	check(detail.view.line.spoken==0,"wrong lip ignored")
	await pull(-1)
	await pull(1)
	check(run.event_id=="answer" and detail.view.line.spoken==2,"no partial speech")
	await pull(-1)
	await wait(26)
	check(run.event_id=="stopped" and not detail.visible,"exact full voice and autoclose")
	driver.retry()
	stage.activate("talk")
	await wait(6)
	await tap("我")
	await tap("等")
	await pull(-1)
	await pull(1)
	await wait(25)
	check(run.event_id=="waited","keywords in reverse order")
	driver.stop_audio()
	stage.queue_free()
	for i in 25:
		OS.delay_msec(10)
		await process_frame
	print("Workshop station: ",assertions," checks, ",errors," failures")
	quit(1 if errors else 0)
