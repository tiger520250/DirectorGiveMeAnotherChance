extends "res://checks/acrobatics_check.gd"
var host
var guest

func pair(owner,helper):
	var crate=owner.props.get_node("Crate")
	var other=helper.props.get_node("Crate")
	for s in [host,guest]:
		s.body.reset_pose(752)
		s.partner.reset(false)
		s.props.get_node("Crate").position=Vector2(752,610)
		s.props.get_node("Crate").resting=true
	await wait(9)
	for s in [owner,helper]:
		stage=s
		body=s.body
		var part:=int(s==helper)
		await pull(part,Vector2(706+92*part,558)-body.controls[part])
		var action:="assist" if part else "take"
		if not s.buttons().has(action):
			check(false,"missing action "+action+str(s.buttons()))
			return
		var pos:Vector2=s.buttons()[action].get_center()-body.position
		s.pointer.press(-1,pos)
		s.pointer.release(-1,pos)
		await wait(12)
	check(owner.room.coop.held==crate and helper.room.coop.held==other,"paired")
	check(crate.lifted() and other.lifted() and owner.body.load_weight==crate.weight/2 and helper.body.load_weight==crate.weight/2,"shared weight")
	await pull(1,Vector2(0,-80))
	await wait(12)
	check(absf(crate.rotation)>0.15 and crate.position.distance_to(other.position)<6,"tilt")
	stage=owner
	body=owner.body
	await pull(0,Vector2(0,-80))
	await wait(14)
	check(crate.position.y<568 and other.position.distance_to(crate.position)<6,"raised")
	check(host.props.done[2] and guest.props.done[2],"credit both actors")
	print("lift: ",crate.position," ",other.position," ",crate.rotation)

func use_hand(v,amount:Vector2):
	v.press(v.glove)
	v.move(v.handle())
	v.cancel()
	v.press(v.glove)
	v.move(v.glove+amount)
	v.cancel()
	await wait(9)

func _run():
	host=Stage.instantiate()
	guest=Stage.instantiate()
	stage=host
	for s in [host,guest]:
		root.add_child(s)
		s.sound.enabled=false
	body=stage.body
	await wait(45)
	check(host.room.host() and guest.room.join("127.0.0.1"),"connect")
	await wait(136)
	host.activate("start")
	await wait(110)
	await pair(host,guest)
	guest.activate("drop_Crate")
	await wait(32)
	check(not host.room.coop.held and not guest.room.coop.held and host.props.bindings.is_empty() and guest.props.bindings.is_empty(),"release")
	for s in [host,guest]:
		s.props.get_node("Crate").reset()
		s.body.reset_pose(752)
	await wait(8)
	var page=host.props.get_node("Letter")
	var copy=guest.props.get_node("Letter")
	page.position=host.body.controls[0]
	host.props._attach(page,0)
	host.activate("inspect_Letter")
	await wait(14)
	check(guest.buttons().has("read_together"),"invitation")
	guest.activate("read_together")
	await wait(18)
	var a=host.detail.view
	var b=guest.detail.view
	if a and b:
		await use_hand(b,Vector2(540,0))
		check(page.step()==1 and copy.step()==1,"tear")
		await use_hand(a,Vector2(0,-124))
		check(page.step()==2 and copy.step()==2,"pull")
		await use_hand(b,Vector2(0,198))
		check(page.step()==3 and copy.step()==3,"open")
		a.move_eye(a.cell(1,0))
		b.move_eye(b.cell(2,0))
		await wait(12)
		check(a.seen[2][0] and b.seen[1][0] and a.seen==b.seen,"read together")
		host.detail.close()
		await wait(10)
		check(guest.detail.visible,"partner continues")
		host.props.drop(page)
		await wait(14)
		check(not guest.detail.visible,"close on drop")
	else: check(false,"two readers")
	await pair(guest,host)
	guest.room.leave()
	await wait(50)
	check(not host.room.admitted and not host.props.get_node("Crate").lifted() and host.props.bindings.is_empty(),"disconnect")
	host.room.leave()
	print("Ensemble check: ",errors," failures")
	quit(int(errors>0))
