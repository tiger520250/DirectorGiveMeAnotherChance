extends "res://checks/training_check.gd"
var first
var second
func click(s,k:String):
	if not s.buttons().has(k):
		check(false,"missing "+k+str(s.buttons()))
		return
	var p:Vector2=s.buttons()[k].get_center()-s.body.position
	s.pointer.press(-1,p)
	s.pointer.release(-1,p)

func speak(s,words:String):
	click(s,"talk")
	var view=s.detail.view
	if not view:
		check(false,"no mouth")
		return
	for w in words.split(" "):
		var idx:int=view.bubbles.find(w)
		if idx<0:
			check(false,"missing bubble "+w)
			return
		var pos:Vector2=view.center(idx)
		view.press(pos)
		view.finish(pos)
		view.cancel()
		var lip:Vector2=Vector2(0,view.required_lip())
		view.press(view.ANCHOR+lip*36)
		view.move(view.ANCHOR+lip*111)
		view.cancel()
		await wait(10)
	await wait(20)

func _run():
	first=Stage.instantiate()
	second=Stage.instantiate()
	stage=first
	for s in [first,second]:
		root.add_child(s)
		s.sound.enabled=false
	body=stage.body
	first.room.nick="阿明"
	second.room.nick="小满"
	await wait(60)
	check(first.room.host() and second.room.join("127.0.0.1"),"room")
	await wait(140)
	second.visible=false
	var a=first.room.dance
	var b=second.room.dance
	click(first,"bill")
	await wait(99)
	check(a.phase=="bill" and b.phase=="bill","open bill")
	await wait(135)
	check(a.me==-1 and b.me==-1 and not first.buttons().has("dance_ready") and not second.buttons().has("script_1"),"empty cast")
	for s in [first,second]:
		check(s.can_pose() and s.room.remote.rig.visible and s.get_node("StagePaper").notes.size()==6,"live preview")
	var front=first.get_node("House").motion.response
	var other_front=second.get_node("House").motion.response
	check(front.key!="" and front.key==other_front.key and front.text==other_front.text and is_equal_approx(front.at,other_front.at),"shared front row response and timing")
	await shot("duet_bill")
	click(second,"face")
	check(second.detail.visible,"guest can edit face while casting")
	second.body.rig.expression.drag(9,Vector2(0,25))
	await wait(20)
	second.detail.close()
	await wait(32)
	check(first.room.remote.rig.expression.lip_mid.y>0.5,"guest expression replicated")
	await speak(second,"加油")
	await wait(12)
	check(first.subtitle.contains("加油") and not a.spoken,"guest voice is heard without advancing show")
	await speak(first,"我 来 了")
	await wait(12)
	check(second.subtitle.contains("我来了") and not b.spoken,"host voice is heard without advancing show")
	click(second,"role_0")
	click(first,"role_0")
	await wait(10)
	check(a.cast==[0,-1] and b.cast==a.cast and not second.buttons().has("role_0"),"simultaneous request")
	click(first,"role_0")
	await wait(8)
	click(second,"role_0")
	await wait(8)
	click(second,"dance_ready")
	await wait(8)
	check(a.prepared==[false,true] and b.me==0,"guest picks first")
	click(second,"role_0")
	await wait(8)
	check(a.cast==[-1,-1] and not a.prepared.has(true),"release clears ready")
	click(first,"role_0")
	click(second,"role_1")
	await wait(10)
	check(a.cast==[0,1] and b.cast==a.cast,"standard cast")
	for edition in 2:
		if edition==1:
			click(first,"dance_bill")
			await wait(65)
			click(second,"dance_ready")
			await wait(9)
			click(first,"script_1")
			await wait(10)
			check(not b.prepared.has(true) and a.edition==1 and b.edition==1,"fresh invitation")
			check(a.cast==[0,1] and b.cast==a.cast,"keep roles after review")
			click(first,"role_0")
			click(second,"role_1")
			await wait(10)
			click(second,"role_0")
			click(first,"role_1")
			await wait(10)
			check(a.cast==[1,0] and b.cast==a.cast,"swap roles")
		click(first,"dance_ready")
		await wait(8)
		check(first.menu and second.menu and b.prepared[0],"wait for partner")
		if DisplayServer.get_name()!="headless":
			await wait(130)
			await shot("cast_host"+str(edition))
			first.visible=false
			second.visible=true
			await wait(5)
			await shot("cast_guest"+str(edition))
			first.visible=true
			second.visible=false
		click(second,"dance_ready")
		await wait(67)
		check(a.me==edition and b.me==1-edition and a.mark()==[533.0,1067.0][edition] and a.mark()!=b.mark(),"role marks")
		check(not first.menu and not second.menu and not first.partner.visible and not second.partner.visible and first.room.remote.rig.visible,"both onstage")
		await shot("duet_stage"+str(edition))
		if OS.get_cmdline_user_args().has("preview"):
			await pose(8,a.mark(),1)
			await shot("duet_raised")
			first.visible=false
			second.visible=true
			await wait(6)
			await shot("duet_guest")
			second.room.leave()
			first.room.leave()
			quit()
			return
		if a.phase!="play":
			quit(1)
			return
		for idx in a.book.size():
			check(a.beat==idx and b.beat==idx,"beat "+str(idx))
			if idx==2 and edition==0:
				a.remaining=0.08
				await wait(14)
				check(a.missed==["3"] and b.missed==a.missed,"timeout")
				continue
			for s in [first,second]:
				stage=s
				body=s.body
				var d=s.room.dance
				check(not s.buttons().has("dance_reset"),"no reset")
				body.reset_pose(d.mark())
				await wait(6)
				await pose(Session.BOARDS.find(d.target(d.me)),d.mark(),1)
				var f=body.rig.expression
				if d.face(d.me)!="":
					check(not d.passed[d.me],"wrong face")
					click(s,"face")
					match d.face(d.me):
						"微笑": f.drag(9,Vector2(0,25))
						"惊讶": f.drag(8,Vector2(0,65))
						"难过": f.drag(9,Vector2(0,-32))
						"眨眼": f.drag(2,Vector2(0,64))
					s.detail.close()
				if d.line(d.me)!="":
					if idx==3:
						await speak(s,"等等 别 走")
						check(not d.spoken,"wrong phrase")
					await speak(s,d.line(d.me))
					check(d.spoken,"spoken "+str(idx))
				if s==first: check(a.beat==idx,"solo did not advance")
			await wait(78)
			print(edition," beat ",idx+1," hits ",a.hits," ",a.hint," / ",b.hint)
			if a.phase!="review" and a.beat==idx:
				check(false,"not advanced "+str(a.scores))
				a.remaining=0.04
				await wait(14)
		check(a.phase=="review" and b.phase=="review" and a.hits==b.hits and a.hits==a.book.size()-1+edition,"review")
		await shot("duet_result"+str(edition))
	click(second,"dance_home")
	await wait(65)
	check(first.menu and second.menu and first.room.admitted and not a.active(),"return")
	click(first,"bill")
	await wait(88)
	second.room.leave()
	await wait(60)
	check(not first.room.dancing() and first.menu and first.opener.home_x==first.opener.HOME,"disconnection")
	first.room.leave()
	print("Dance check: ",errors," failures")
	quit(int(errors>0))
