extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
var checks:=0
var failed:=0
func expect(ok:bool,reason:String):
	checks+=1
	if not ok:
		failed+=1
		push_error(reason)
func _initialize(): run.call_deferred()
func run():
	for ordered in [false,true]:
		await run_cases(ordered)
	print("Workshop branch release: ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func run_cases(ordered:bool):
	for late in [false,true]:
		for override_priority in [false,true]:
			var book:=S.blank("压哨谢幕")
			var part:Dictionary=book.acts[0]
			var key:String=book.roles[0].id
			var initial:Dictionary=part.events[0]
			var success:=S.event(initial.scene,"完成")
			var timeout:=S.event(initial.scene,"超时")
			var reaction:=S.event(initial.scene,"掌声")
			book.variables={"晚到的提示":0,"鼓掌":0,"允许":true}
			var clip={"duration":2.0,"rows":[[0.0,0,0,-100,500],[1.9,3,0]]}
			book.assets=[{"id":"wave","kind":"recording","name":"招手","data":clip}]
			var fx:={"kind":"recording","role":key,"ref":"wave"}
			initial.timeline=[{"at":0.05,"effect":fx},{"at":0.35,"effect":{"kind":"add","ref":"晚到的提示","value":1}}]
			var deadline:=S.route({"kind":"timeout","seconds":0.3},timeout.id)
			if ordered:
				deadline.when={"kind":"sequence","children":[{"kind":"auto"},deadline.when.duplicate(true)]}
			deadline.priority=1 if override_priority else 0
			var sound:={"kind":"noise","role":key}
			var allowed:={"kind":"not","children":[{"kind":"variable","ref":"允许","value":false}]}
			var condition:={"kind":"all","children":[allowed,{"kind":"any","children":[sound,{"kind":"fall","role":key}]}]}
			initial.routes=[deadline,S.route(condition,success.id),S.route(sound,reaction.id,"parallel")]
			reaction.effects=[{"kind":"add","ref":"鼓掌","value":1}]
			reaction.routes=[S.route({"kind":"auto"},"@return")]
			for cue in [timeout,success]: cue.routes=[S.route({"kind":"timeout","seconds":8.0},"@end")]
			part.events.append_array([success,timeout,reaction])
			var h=House.instantiate()
			root.add_child(h)
			var issue:String=h.launch(book,true)
			expect(issue.is_empty(),"cannot launch: "+issue)
			if not issue.is_empty(): quit(1);return
			var p=h.play
			p.stage.sound.enabled=false
			var driver=p.runner
			driver.advance(0.05,[])
			expect(p.ensemble.performances.has(key),"timeline should be driving the lead")
			var spoken:=[{"kind":"noise","role":key,"spoken":true}]
			driver.advance(0.25,[] if late else spoken)
			var expected:String=timeout.id if late or override_priority else success.id
			expect(driver.event_id==expected,"wrong deadline winner "+str([ordered,late,override_priority,driver.event_id,expected]))
			expect(not p.ensemble.performances.has(key) and p.stage.body.held<0,"recording still owns actor after branch")
			driver.advance(0.1,spoken)
			expect(driver.event_id==expected and driver.variables["鼓掌"]==(0 if late else 1),"parallel reaction stole main branch or triggered twice")
			expect(driver.variables["晚到的提示"]==0,"old timeline still firing")
			h.leave()
			for i in 3: await process_frame
