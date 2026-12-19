extends SceneTree
## Exercise both the immediate and delayed forms of concurrent actor requests.
const House=preload("res://workshop/runtime/playhouse.tscn")
const S=preload("res://workshop/core/schema.gd")
var failures:=0
var checks:=0
func expect(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(why)
func _initialize(): run.call_deferred()
func run():
	for delayed in [false,true]:
		for scenario in ["main","side","main_tie","side_tie"]:
			var main_first:bool=scenario.begins_with("main")
			var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json")).book
			var part:Dictionary=book.acts[0]
			var cue:Dictionary=part.events[0]
			var offer:Dictionary=cue.effects[0].duplicate(true)
			var side:=S.event(cue.scene,"支线 · 走向客人")
			var main:=S.event(cue.scene,"主线 · 递杯")
			var approach:={"kind":"npc","role":"host","target_role":"visitor","value":"approach"}
			var trigger:={"kind":"noise","role":"visitor"}
			var fork:=S.route(trigger,side.id)
			fork.mode="parallel"
			fork.priority=1 if main_first else 8
			var go:=S.route(trigger.duplicate(),main.id)
			go.priority=8 if main_first else 1
			if scenario.ends_with("_tie"):
				fork.priority=4
				go.priority=4
			cue.routes=[go,fork] if scenario=="main_tie" else [fork,go]
			cue.effects=[]
			for event in [main,side]:
				var effect:Dictionary=offer if event.id==main.id else approach
				if delayed: event.timeline=[{"at":0.3,"effect":effect}]
				else: event.effects=[effect]
				event.routes=[S.route({"kind":"result","role":"host","value":"busy"},"@end")]
			part.events=[cue,main,side]
			var h=House.instantiate()
			root.add_child(h)
			var err:String=h.launch(book,true)
			if err!="": push_error(err);quit(1);return
			var p=h.play
			p.stage.sound.enabled=false
			if OS.get_cmdline_user_args().has("--capture") and not delayed and scenario=="main":
				for i in 180:
					if p.stage.can_perform(): break
					await physics_frame
				expect(p.stage.can_perform(),"stage not open for visual check")
				for i in 35: await physics_frame
			p.runner.advance(0.01,[{"kind":"noise","role":"visitor","spoken":true}])
			if delayed: p.runner.advance(0.3,[])
			var desired:String=main.id if main_first else side.id
			var job:Dictionary=p.ensemble.jobs.get("host",{}).get("effect",{})
			var what:="scenario=%s, delayed=%s"%[scenario,delayed]
			expect(job.get("event_id")==desired,"wrong actor owner: "+what+str(job))
			if main_first and not delayed and scenario=="main":
				h.debug_panel.show()
				h._process(0.5)
				expect(h.info.text.contains("优先级 8") and h.info.text.contains("并行") and h.info.text.contains("等待：") and h.info.text.contains("执行中：") and h.info.text.contains("正忙"),"missing live priority explanation")
				var args:=OS.get_cmdline_user_args()
				if args.has("--capture"):
					h._pause()
					for i in 3: await process_frame
					var old:=h.debug_panel.get_global_rect() as Rect2
					var button:Button=h.dock_button
					for down in [true,false]:
						var ev:=InputEventMouseButton.new()
						ev.button_index=MOUSE_BUTTON_LEFT
						ev.pressed=down
						ev.position=button.get_global_rect().get_center()
						root.push_input(ev,true)
						await process_frame
					for i in 4: await process_frame
					expect(h.debug_panel.position.x<100 and not h.debug_panel.get_global_rect().intersects(old) and p.runner.paused and p.ensemble.jobs.has("host"),"moving inspector should uncover the actor without cancelling the job")
					await RenderingServer.frame_post_draw
					expect(root.get_texture().get_image().save_png(args[args.find("--capture")+1])==OK,"save priority screen")
					h._pause()
			var notices:Array=p.ensemble.notices.duplicate(true)
			expect(notices.size()==1 and notices[0].get("status")=="busy","expected one busy receipt: "+what+str(notices))
			p.runner.advance(0.01,notices)
			expect(p.runner.finished!=main_first,"busy branch belongs only to losing event: "+what)
			if main_first: expect(p.runner.active_events()==[main.id] and p.ensemble.jobs.has("host"),"losing lane cancelled winner")
			h.leave()
			for i in 3: await process_frame
	await stale_timeline()
	# Fixed-fps tests may outrun the audio thread after leaving the last show.
	for i in 20:
		OS.delay_msec(10)
		await process_frame
	print("Workshop actor priority: ",checks," checks, ",failures," failures")
	quit(int(failures>0))

func stale_timeline():
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json")).book
	var part:Dictionary=book.acts[0]
	var first:Dictionary=part.events[0]
	var order:Dictionary=first.effects[0].duplicate(true)
	var next:=S.event(first.scene,"真正的交接")
	next.effects=[order]
	next.routes=[S.route({"kind":"timeout","seconds":5},"@end")]
	first.effects=[]
	first.timeline=[{"at":0.5,"effect":order}]
	first.routes=[S.route({"kind":"timeout","seconds":0.5},next.id)]
	part.events=[first,next]
	var h=House.instantiate()
	root.add_child(h)
	var err:String=h.launch(book,true)
	if err!="": push_error(err);quit(1);return
	var p=h.play
	p.stage.sound.enabled=false
	var issued:=[]
	p.runner.effect_requested.connect(func(item):issued.append(item))
	p.runner.advance(0.5,[])
	expect(issued.size()==1 and issued[0].event_id==next.id and issued[0].kind=="npc","timeline task already out of scope acquired the actor: "+str(issued))
	expect(p.ensemble.jobs.has("host") and p.ensemble.jobs.host.effect.event_id==next.id and p.ensemble.notices.is_empty(),"expired timeline task interfered with current performer")
	h.leave()
	for i in 3: await process_frame
