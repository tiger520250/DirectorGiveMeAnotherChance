extends "res://checks/dance_check.gd"

func place(s,x:float):
	s.body.reset_pose(x)
	s.pointer.reset_selection()
	await wait(25)

func walk_to(x:float):
	for n in 13:
		if absf(body.rig.position.x-x)<3: break
		for i in [1,0]:
			var delta:float=x+(2*i-1)*55-body.feet[i].x
			if absf(delta)>2: await pull(Body.FOOT+i,Vector2(clampf(delta,-135,135),0))
	check(absf(body.rig.position.x-x)<6,"stride to "+str(x))

func _run():
	first=Stage.instantiate()
	second=Stage.instantiate()
	stage=first
	for s in [first,second]:
		root.add_child(s)
		s.sound.enabled=false
	body=stage.body
	await wait(60)
	check(first.room.host() and second.room.join("127.0.0.1"),"room")
	await wait(140)
	second.visible=false
	var a=first.room.dance
	var b=second.room.dance
	click(first,"bill")
	await wait(99)
	click(first,"script_2")
	await wait(135)
	click(first,"role_1")
	click(second,"role_0")
	await wait(18)
	await shot("race_bill")
	click(first,"dance_ready")
	click(second,"dance_ready")
	await wait(75)
	var r=a.race
	var other=b.race
	check(r and other and not first.can_pose() and not second.can_pose(),"countdown")
	await wait(200)
	check(first.can_pose() and second.can_pose() and not first.buttons().has("reset"),"go")
	await shot("race_start")
	check(not r.near() and r.view.cue_index<0 and first.room.remote.rig.modulate.a<0.05,"no fake starter")
	check(first.buttons().has("face") and first.buttons().has("talk"),"free expression and speech")
	await speak(first,"追 得 上 我 吗")
	check(other.chatter[1]=="追得上我吗" and r.steps[1]==0,"free speech to opponent")
	first.props.items[0].position=body.controls[1]
	first.props._attach(first.props.items[0],1)
	await wait(13)
	check(other.worlds.differs("Cup") and not second.props.items[0].lifted(),"cup")
	check(other.view.layers.Cup.visible and r.worlds.props.Cup!=other.worlds.props.Cup,"noninteractive shadow")
	first.props.drop_all()
	await pull(Body.KNEE+1,Vector2(185,0))
	await pull(Body.KNEE,Vector2(185,0))
	check(body.rig.position.x>530,"walk")
	for s in [second,first]:
		if s==first: await walk_to(890)
		else: await place(s,890)
		if s==first:
			check(r.worlds.differs("smile") and r.steps==[1,0],"ghost")
			check(r.view.layers.smile[1].visible and not other.view.layers.smile[1].visible,"open side has no closed ghost")
			await shot("race_ghost")
			check(r.view.cue_index==0,"instruction in range")
			await pull(1,Vector2(155,0))
			check(body.wall.touching.has(1) and absf(body.controls[1].x-1020)<1.1,"brace palm")
		click(s,"face")
		s.body.rig.expression.drag(9,Vector2(0,25))
		s.detail.close()
		await wait(85)
	check(not r.worlds.differs("smile") and r.steps==[1,1],"merge")
	check(not r.view.layers.smile[1].visible and not other.view.layers.smile[1].visible,"no residual shadow")
	await walk_to(1510)
	await pose(Session.BOARDS.find(a.rules[&"fan"]),1510,1)
	await wait(40)
	check(r.steps[1]==2,"fan "+r.hint)
	await walk_to(2280)
	await shot("race_call")
	await speak(first,"我 来 报名")
	check(r.steps[1]==2,"wrong password")
	await speak(first,"让路 我 来 了")
	check(r.steps[1]==3,"password")
	await walk_to(3060)
	await pull(1,Vector2(3240,462)-body.controls[1])
	click(first,"enter")
	var v=first.detail.view
	if v:
		v.press(v.glove);v.move(v.handle());v.cancel();v.press(v.glove);v.move(Vector2(130,68));v.move(Vector2(316,68));v.cancel()
	await wait(65)
	check(r.steps[1]==4,"lock")

	await walk_to(3760)
	check(body.controls[body.HEAD].x+52<=body.wall.x,"standing blocked")
	await pull(Body.CHEST,Vector2(99,147))
	# 横梁到冲线全程拖动，不恢复姿势。
	for cycle in 15:
		if r.finished: break
		var x:=body.rig.position.x
		for i in [1,0]:
			if body.pinned[i]: await pull(i,Vector2(0,-62))
			await pull(i, Vector2(x + 106 + i * 76,658)-body.controls[i])
		await pull(Body.CHEST,Vector2(43,16))
		if r.finished: break
		await pull(Body.HIP,Vector2(38,0))
		for i in 2:
			if not r.finished: await pull(Body.FOOT+i,Vector2(56,0))
		if cycle==0: await shot("race_crawl")
	check(r.steps[1]==5,"crawl")
	await wait(20)
	check(r.finished and other.times[1]>=0,"finish")
	click(first,"spectate")
	await wait(45)
	check(r.watching and absf(first.scroll-second.scroll)<5,"spectate")
	await shot("race_watch")
	stage=second
	body=second.body
	await place(second,2500)
	check(body.rig.position.x<=1680.1 and other.steps[0]==1,"no walking through a closed gate")
	await place(second,1510)
	await pose(Session.BOARDS.find(b.rules[&"fan"]),1510,1)
	await wait(40)
	await place(second,2290)
	click(second,"talk")
	await wait(36)
	check(r.view.detail_kind=="voice" and not first.detail.visible,"watch mouth")
	await shot("race_mouth")
	second.detail.close()
	await speak(second,"让路 我 来 了")
	await place(second,3060)
	await pull(1,Vector2(3240,462)-body.controls[1])
	click(second,"enter")
	await wait(22)
	check(r.view.detail_kind=="door" and not first.detail.visible,"watch door")
	click(first,"spectate")
	await wait(15)
	check(not r.watching and not r.view.closeup,"watch off")
	a.remaining=0.12
	await wait(18)
	check(a.phase=="review" and b.phase=="review" and r.winner==1 and other.winner==1,"timeout")
	check(not second.detail.visible and not first.detail.visible,"timeout closes detail")
	await shot("race_review")
	check(r.Course.rank([-1,-1],[3,2],[2450,2480])==0,"gates before distance")
	check(r.Course.rank([-1,-1],[2,2],[2230,2390])==1,"distance tiebreak")
	check(r.Course.rank([-1,-1],[0,0],[500,500])==-1,"tie")
	# 第二场只布置最后一段，测试换本清场、客机先冲线和全员到达的结算路径。
	click(first,"dance_bill")
	await wait(88)
	check(a.phase=="bill" and b.phase=="bill" and not a.race and not b.race,"replay bill")
	click(first,"dance_ready")
	click(second,"dance_ready")
	await wait(275)
	check(a.race.steps==[0,0] and b.race.times==[-1.0,-1.0],"fresh race")
	for s in [first,second]:
		var race=s.room.dance.race
		race.steps.fill(race.Course.CHECKS.size())
	await place(second,4220)
	check(b.race.finished and a.race.times[0]>0 and first.can_pose(),"guest first")
	await place(first,4220)
	check(a.phase=="review" and b.phase=="review" and a.race.winner==0 and b.race.winner==0 and b.remaining>0,"both finished")
	click(first,"dance_home")
	await wait(80)
	check(first.menu and second.menu and not a.race and not first.props.private_stage,"cleanup")
	first.room.leave();second.room.leave()
	print("Race check: ",errors," failures")
	quit(int(errors>0))
