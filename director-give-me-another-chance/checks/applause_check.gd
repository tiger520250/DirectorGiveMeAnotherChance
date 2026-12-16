extends "res://checks/dance_check.gd"
func _run():
	stage=Stage.instantiate()
	root.add_child(stage)
	body=stage.body
	await wait(80)
	var rule=preload("res://actions/arc.tres")
	var s=Session.Sample.new(body,&"dancer")
	s.points=rule.points.duplicate()
	s.points[0]=Vector2(-109,218)
	s.points[1]=Vector2(109,218)
	s.points[6]=Vector2(-118,296)
	s.points[7]=Vector2(118,296)
	var result=Session.Eval.evaluate(s,rule)
	print("wide arc ",result)
	check(result.score>=rule.threshold and result.reason=="","raised hands 218 apart")
	s.points[0].y=285
	check(Session.Eval.evaluate(s,rule).reason!="","low hand still blocked")
	var front=stage.get_node("House").motion.response
	var watch=front.Improvisation.new()
	var points=preload("res://actions/split.tres").points.duplicate()
	points[3]+=Vector2(44,49)
	var palms={0:points[0],1:points[1]}
	check(watch.observe(points,palms,1.0)=="" and watch.observe(points,palms,1.28)=="sky_split","improvised split after hold")
	watch.reacted(1.28)
	check(watch.observe(points,palms,3.0)=="","held pose does not spam")
	palms.erase(0)
	watch.observe(points,palms,3.1)
	check(watch.observe(points,palms,3.4)=="one_palm","switch to one palm without standing")
	check(watch.shape(points,{})=="","no imaginary support")
	front.play(stage,"sky_split")
	var remote=preload("res://theatre/house_response.gd").new()
	remote.receive(front.snapshot())
	check(remote.mood(stage.time)==["tilt","mirror"] and remote.text==front.text,"shared audience response")
	front.play(stage,"small",false)
	await wait(4)
	check(stage.sound.next.has("scattered_claps"),"soft applause triggered")
	var clappers:=0
	for i in 26:
		if front.clap_delay(i)>=0: clappers+=1
	check(clappers in [2,3],"select audience")
	print("Applause check: ",errors," failures")
	quit(int(errors>0))
