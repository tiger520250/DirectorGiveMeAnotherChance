extends SceneTree
const Runner=preload("res://workshop/runtime/runner.gd")
const S=preload("res://workshop/core/schema.gd")
const P=preload("res://workshop/core/package.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
var count:=0
var errors:=0
func expect(value:bool,note:String):
	count+=1
	if not value:
		errors+=1
		push_error(note)
func _initialize(): run.call_deferred()
func run():
	var driver=preload("res://workshop/runtime/performance.gd")
	var timed_cue={"seconds":36,"routes":[{"mode":"parallel","when":{"kind":"timeout","seconds":38}},{"mode":"jump","when":{"kind":"timeout","seconds":46}}]}
	expect(driver.stage_clock(timed_cue,35.9)=="剩余 1 秒","patience deadline")
	expect(driver.stage_clock(timed_cue,36)=="补救还剩 10 秒","nonjump reminder cannot shorten recovery")
	expect(driver.stage_clock(timed_cue,45.9,true)=="补救 1秒","compact grace countdown")
	expect(driver.stage_clock({"seconds":12,"routes":[]},13)=="已超时","no fake grace period")
	timed_cue.routes[1].when.seconds=15
	expect(driver.stage_clock(timed_cue,12)=="剩余 3 秒","earlier automatic exit")
	var b:=S.blank("抢拍")
	var first:Dictionary=b.acts[0]
	var actor:String=b.roles[0].id
	var a:Dictionary=S.find(first.events,first.entry)
	var cut:=S.event(first.scenes[0].id,"插曲")
	cut.seconds=2
	cut.routes=[S.route({"kind":"timeout"},"@return")]
	first.events.append(cut)
	var second=S.act("终场",b.roles)
	b.acts.append(second)
	var finish=S.find(second.events,second.entry)
	finish.routes=[S.route({"kind":"fall","role":actor},"@end")]
	a.routes=[S.route({"kind":"fall","role":actor},cut.id,"insert"),S.route({"kind":"area","role":actor,"ref":"zone"},finish.id)]
	first.opening.areas=[{"id":"zone","name":"终点","x":1250,"y":400,"w":120,"h":200,"part":"hips"}]
	b.show_seconds=8
	var item=P.pack_book(b)
	expect(item.error=="","valid clock package "+item.error)
	if item.error!="":quit(1);return
	var loaded=P.unpack_book(item.bytes).book
	expect(loaded.show_seconds==8,"share roundtrip")
	var r=Runner.new(true)
	r.start(loaded)
	r.advance(0.25,[],1.0)
	expect(r.seconds_left()==7 and r.elapsed==0.25,"slow motion must not extend the competition clock")
	r.start(loaded)
	r.advance(1,[{"kind":"fall","role":actor}])
	expect(r.event_id==cut.id,"insert begins")
	r.paused=true
	r.advance(4,[])
	expect(r.seconds_left()==7,"debug pause holds both clocks")
	r.paused=false
	r.advance(2,[])
	expect(r.event_id==a.id and r.elapsed==1 and r.seconds_left()==5,"insert costs only global time")
	r.advance(1,[{"kind":"area","role":actor,"ref":"zone"}])
	expect(r.act_id==second.id and r.seconds_left()==4,"carry through act change")
	r.advance(7,[])
	expect(r.time_up and r.total_elapsed==8 and r.finished and r.result=="fail","overshoot clipped; default cut")
	r.retry_act()
	expect(not r.time_up and not r.finished and r.seconds_left()==4,"retry preserves act entry time")
	r.advance(4,[{"kind":"fall","role":actor}])
	expect(r.finished and r.result=="end" and not r.time_up,"finish on the final tick")
	r.start(b,second.id)
	expect(r.seconds_left()==8,"direct act rehearsal gets full run time")
	var deadline=S.route({"kind":"show_timeout"},"@end")
	deadline.winners=[actor]
	b.rules=[deadline]
	var timed=P.pack_book(b)
	expect(timed.error=="","custom winners on show deadline: "+timed.error)
	r.start(b)
	r.advance(7,[{"kind":"fall","role":actor}])
	r.advance(1,[])
	expect(r.finished and r.result=="end" and r.winners==[actor] and r.event_id==cut.id,"show rule wins during insert")
	for t in [-1,0,2.5,86401,"8"]:
		var bad=b.duplicate(true)
		bad.show_seconds=t
		expect(P.pack_book(bad).error!="","reject bad limit or unbound timer "+str(t))
	var no_timer=loaded.duplicate(true)
	no_timer.erase("show_seconds")
	r.start(no_timer)
	r.advance(1000,[])
	expect(not r.finished and r.total_elapsed==1000,"legacy unlimited show")
	var h=House.instantiate()
	root.add_child(h)
	var issue=h.launch(loaded,false,"","",{"role":actor})
	expect(issue=="","launch "+issue)
	if issue=="":
		var p=h.play
		p.stage.sound.enabled=false
		for f in 55:await physics_frame
		if OS.get_cmdline_user_args().has("--capture"):
			await RenderingServer.frame_post_draw
			var path=ProjectSettings.globalize_path("user://workshop_clock.png")
			expect(root.get_texture().get_image().save_png(path)==OK,"capture")
			print("CAP ",path)
		p.stage.activate("talk")
		for f in 18:await physics_frame
		expect(p.stage.detail.visible,"mouth open")
		for f in 452:await physics_frame
		expect(p.runner.finished and not p.stage.detail.visible and p.task_caption()=="整场时间到","live timeout closes detail: "+str([p.task_caption(),p.runner.total_elapsed,p.stage.stage_rate,p.stage.can_perform()]))
	h.queue_free()
	for i in 5:await physics_frame
	print("Workshop clock: ",count," checks, ",errors," failures")
	quit(int(errors>0))
