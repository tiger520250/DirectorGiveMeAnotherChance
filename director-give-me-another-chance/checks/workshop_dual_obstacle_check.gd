extends SceneTree
const Driver=preload("res://checks/support/course_driver.gd")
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
func run():
	var a=Stage.instantiate()
	var b=Stage.instantiate()
	for s in [a,b]:
		root.add_child(s)
		s.sound.enabled=false
	await wait_frames(55)
	expect(a.room.host(),"host")
	expect(b.room.join("127.0.0.1"),"join")
	await wait_frames(135)
	if not a.room.admitted or not b.room.admitted: push_error("join timeout");quit(1);return
	var host:Exchange=a.room.exchange
	var guest:Exchange=b.room.exchange
	var book:=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/obstacle_race.json")).book as Dictionary
	var act:Dictionary=book.acts[0]
	expect(act.opening.areas[0].count_in==3,"default countdown")
	var issue:String=host.invite(book)
	if issue!="": push_error(issue);quit(1);return
	await wait_frames(12)
	guest.accept({})
	await wait_frames(55)
	host.choose("left")
	guest.choose("right")
	await wait_frames(12)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(14)
	expect(host.can_start(),"ready with transferred gate")
	host.begin()
	await wait_frames(25)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g or not h.play or not g.play: push_error("stage not ready");quit(1);return
	var blue=Driver.new()
	var red=Driver.new()
	root.add_child(blue)
	root.add_child(red)
	await wait_frames(190)
	expect(not h.play.race_start.waiting and not g.play.race_start.waiting,"countdown")
	blue.race(g)
	await wait_frames(1450)
	expect(g.play.entry.challenges.gates.smile_gate.passed.has("right") and not h.play.entry.challenges.gates.smile_gate.passed.has("left"),"independent gates")
	red.race(h)
	var watch=g.play.race_view
	var switched:=false
	var seeing:=false
	for i in 9800:
		if blue.done and not switched and watch.button.visible:
			watch.button.pressed.emit()
			switched=true
		if watch.watching and watch.sequence>0: seeing=true
		if blue.done and red.done: break
		await process_frame
	await wait_frames(55)
	var line=h.play.finish_line
	print("DUAL steps=",line.steps," times=",line.times," winners=",h.run.winners," / ",g.run.winners)
	expect(blue.done and red.done and not blue.fails and not red.fails,"both full gesture runs completed")
	expect(line.steps==[5,5] and line.time_for("right")>0 and line.time_for("left")>line.time_for("right"),"five gates each")
	expect(seeing and not watch.watching,"watch until settlement")
	expect(h.run.finished and g.run.finished and h.run.winners==["right"] and g.run.winners==h.run.winners,"same winner")
	expect(h.play.report_lines==g.play.report_lines and not h.play.report_lines.is_empty(),"same results")
	host.cancel()
	await wait_frames(20)
	a.room.leave()
	b.room.leave()
	print("Workshop dual obstacle: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
