extends "res://checks/acrobatics_check.gd"
const Session = preload("res://actions/session.gd")
var events := []

func pose(i: int,x: float,d: int) -> void:
	var a := 0 if d==1 else 1
	var b := 1-a
	var reverse := i==5 and d<0
	if i>=6:
		var pts=Session.BOARDS[i].points
		if d<0: pts=Session.Eval.mirror(pts)
		for j in 2: await pull(j,Vector2(x,0)+pts[j]-body.controls[j])
		return
	match i:
		0:
			for j in 2: await pull(j,Vector2(x+(2*j-1)*270,315)-body.controls[j])
			await pull(2+b,Vector2(-28*d,-124))
			await pull(10,Vector2(-20*d,0))
		1: await pull(4+a,Vector2(0,76))
		2:
			await pull(9,Vector2(92*d,68))
			await pull(b,Vector2(x+248*d,664)-body.controls[b])
			await pull(a,Vector2(x+23*d,236)-body.controls[a])
		_:
			await pull(10,Vector2(0,158))
			await pull(a,Vector2(x if i==5 else x-96*d,661)-body.controls[a])
			await pull(b,Vector2(x+(44 if reverse else 96)*d,661)-body.controls[b])
			await pull(9,Vector2(0,-240))
			for j in [a,b]: await pull(2+j,Vector2((2*j-1)*32,-90))
			await pull(10,Vector2(-9 if reverse else 0,-275))
			for j in [a,b]: await pull(2+j,Vector2(x+(2*j-1)*46,175)-body.controls[2+j])
			if i==4:
				for j in [a,b]: await pull(2+j,Vector2(x+(2*j-1)*218,282)-body.controls[2+j])
			if i==5:
				await wait(50)
				await pull(b,Vector2(55*d,-115))
				await pull(b,Vector2(x+218*d,462)-body.controls[b])

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage.sound.enabled = false
	stage._rehearse()
	body = stage.body
	var session: Session = stage.tasks.actions
	session.completed.connect(func(e): events.append(e))
	await wait(5)
	check(stage.buttons().has("training"),"missing entry")
	stage.activate("training")
	await wait(55)
	await shot("entry")
	for i in Session.BOARDS.size():
		if i>0:
			preload("res://checks/rehearsal_fixture.gd").restore(stage)
			await wait(4)
			stage.activate("harder")
			await wait(55)
		check(stage.training and session.station==i,"station %d" % i)
		var x := Session.center(i)
		for d in [1,-1]:
			if d<0 and DisplayServer.get_name()!="headless": continue
			preload("res://checks/rehearsal_fixture.gd").restore(stage)
			await wait(5)
			var button: Rect2 = stage.buttons()["mirror_board"]
			var point := button.get_center()-body.position
			stage.pointer.press(-1,point)
			stage.pointer.release(-1,point)
			var mirrored: bool = d==1
			check(session.mirrored(i)==mirrored,"mirror button or per-board memory")
			var n := events.size()
			await pose(i,x,d)
			await wait(64)
			print(i," ",d," score=",session.score," reason=",session.reason," danger=",body.danger," events=",events.size()-n," x=",body.rig.position.x)
			check(events.size()==n+1 and events.back().station==i,"completion %d" % i)
			check(session.mirrored(i)==mirrored,"automatic mirror during pose")
			if d==1: await shot("board%d"%i)
			var s := Session.Sample.new(body,session.actor)
			s.contacts[6]=Vector2(x,688)
			check(not Session.Eval.evaluate(s,Session.BOARDS[i]).reason.is_empty(),"extra support accepted")
			var guest := Session.new(&"guest")
			guest.observe(s,1.0,true)
			check(guest.station==-1 and guest.records.is_empty(),"actor leak")
	check(not stage.tasks.done.has(true),"training leaked into rehearsal")
	preload("res://checks/rehearsal_fixture.gd").restore(stage)
	await wait(4)
	stage.activate("room")
	await wait(55)
	check(not stage.training and stage.tasks.enabled and absf(stage.scroll)<1,"return to rehearsal")
	stage._show_menu()
	check(not stage.get_node("Training").visible and body.extension_left==0,"menu leak")
	stage.queue_free()
	await physics_frame
	print("Training check: %d failures"%errors)
	quit(errors)
