extends SceneTree
## 直接验证仓库里的可分享作品包，避免另存一份会过期的测试剧本。
const Package = preload("res://workshop/core/package.gd")
const Runner = preload("res://workshop/runtime/runner.gd")
const House = preload("res://workshop/runtime/playhouse.tscn")
const ROLE := "apprentice"
var book: Dictionary
var failures := 0
var coverage := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func frames(n: int) -> void:
	for i in n: await physics_frame

func fact(kind: String, ref: String, value := "") -> Dictionary:
	var row := {"kind":kind,"role":ROLE,"ref":ref}
	if value!="": row.value = value
	return row

func check_copy() -> void:
	var leaf = preload("res://workshop/ui/program_leaf.gd").new()
	var lines := {}
	for asset in book.assets:
		if asset.kind=="line": lines[asset.id]=asset.data
	for act in book.acts:
		var pages = leaf.pages_for(act,{},leaf.regular,leaf.bold)
		check(pages.size()==1,"开演戏单一幕一页："+act.name)
		for event in act.events:
			var rows: PackedStringArray = event.prompt.split("　")
			check(rows.size()<=3 and Array(rows).all(func(row):return row.length()<=12),"演出单不截字："+event.name)
			for branch in event.routes:
				if branch.when.kind!="voice": continue
				var line: Dictionary = lines[branch.when.ref]
				var words := "".join(line.words)
				check(event.id in line.events and event.prompt.contains("「"+words+"」"),"说词与可选气泡一致："+words)
	leaf.free()

func route(blame: bool, save_cat: bool, slow: bool, ending: String) -> void:
	var r := Runner.new()
	r.start(book)
	var cup := fact("hold_prop","cup")
	var toast := fact("hand_prop","cup","present")
	var high := fact("area","ring")
	var low := fact("area","bottom")
	var winch := fact("hold_prop","winch")
	var slipped := false
	var missed := false
	var lost := false
	var kept_word := false
	for tick in 90:
		if r.finished: break
		var facts := []
		if r.act_id=="curtain":
			cup.ref = "full_cup"
			toast.ref = "full_cup"
		match r.event_id:
			"shadow","polish","release_moon": facts = [cup,fact("detail",cup.ref,"completed")]
			"practice_ding","double_ring": facts = [fact("detail","bell","completed")]
			"bolt": facts = [fact("detail","governor","completed")]
			"evidence": facts = [cup]
			"drink": facts = [cup,toast]
			"first","ready","hold_line": facts = [cup,toast,high]
			"pull","prompt_pull","pour","sneeze": facts = [cup,toast,low]
			"reach": facts = [high]
			"tug": facts = [low]
			"confess": facts = [fact("voice","kitten" if blame else "myself")]
			"brake": facts = [fact("detail","governor","completed")]
			"quick_pedal": facts = [fact("area","pedal")]
			"thread": facts = [winch,fact("detail","winch","completed")]
			"rescue": facts = [fact("voice","halt")]
			"wobble":
				if save_cat: facts = [{"kind":"support","role":ROLE,"target_role":"lampcat"}]
			"grumble","glad":
				check(blame==(r.event_id=="grumble"),"猫记得第一幕的证词")
				facts = [fact("voice","clearcat") if blame else fact("action","wave")]
			"pass_winch","recover_box":
				if slow and not missed:
					missed = true
					facts = [{"kind":"result","role":"lampcat","status":"interrupted"}]
				else:
					facts = [winch]
			"crank":
				facts = [winch,fact("detail","winch","cancelled" if slow and not slipped else "completed")]
				slipped = true
			"signal": facts = [winch,fact("hand_prop","winch","heart")]
			"flash","late_flash": facts = [winch,fact("hand_prop","winch","signal")]
			"slate":
				if not slow: facts = [fact("hold_prop","slate"),fact("detail","slate","completed")]
			"clap_back": facts = [fact("voice","start")]
			"toast_cup":
				if slow and not lost: lost = true
				else: facts = [cup,toast]
			"fetch": facts = [cup]
			"kept_word":
				kept_word = true
				r.advance(1.0,[fact("face","grin")])
				check(r.event_id=="kept_word","月亮落稳、孩子回应之前不抢先谢幕")
			"finale":
				check(kept_word,"先把月亮还给孩子，再选择谢幕")
				if ending=="toast": facts = [fact("voice","cheers")]
				elif ending=="smiles": facts = [fact("face","grin")]
				else: facts = [fact("voice","star")]
			"call_name": facts = [fact("voice","name")]
		if slow:
			match r.event_id:
				"pull","ready","pour": facts = [cup]
				"quick_pedal": facts.clear()
				"flash": facts = [winch]
		r.advance(9.0,facts)
	coverage.merge(r.coverage)
	check(r.result=="end" and r.event_id==ending and not r.assisted,"谢幕："+ending+" / "+r.event_id)

func drag(body, part: int, target: Vector2) -> void:
	var start: Vector2 = body.controls[part]
	body.begin(part,start)
	for i in 32:
		body.aim_drag(start.lerp(target,(i+1)/32.0))
		await physics_frame
	body.finish()
	await frames(15)

func rehearsal() -> void:
	var scene = House.instantiate()
	root.add_child(scene)
	var issue: String = scene.launch(book.duplicate(true),false,"","",{"audio_enabled":false})
	if not issue.is_empty():
		check(false,issue)
		scene.queue_free()
		return
	var stage = scene.stage
	var play = scene.play
	var runner = play.runner
	check(runner.event_id=="duo" and play.scenery.panels==["moon_lit"],"从师徒排练开始")
	await frames(620)
	check(runner.event_id=="reach" and play.scenery.panels==["moon_show"],"不动手就等在金环前")
	check(not play.items.bell.visible and not play.items.has("cup"),"空手排练，不提前显示敲铃特写")
	var pointer = stage.pointer
	var palm: Vector2 = stage.body.controls[1]
	var high := Vector2(860,275)
	var low := Vector2(860,453)
	pointer.press(2,palm)
	for i in 32:
		pointer.move(2,palm.lerp(high,(i+1)/32.0))
		await physics_frame
	await frames(12)
	check(runner.event_id=="tug" and play.scenery.cable<0.1,"先碰上方金环")
	for i in 32:
		pointer.move(2,high.lerp(low,(i+1)/32.0))
		await physics_frame
	pointer.release(2,low)
	await frames(60)
	check(runner.event_id=="vanish" and play.scenery.panels==["moon_empty"] and play.scenery.cable>0.9,"拉铃后纸月亮升走")
	await frames(155)
	check(runner.event_id=="practice_ding" and play.items.bell.visible and play.scenery.panels==["moon_wings"],"空台只留一只可点的铃")
	stage.activate(stage.command_at(stage.to_local(play.items.bell.global_position)))
	var detail = stage.detail
	var v = detail.view
	if v:
		var at: Vector2 = v.position
		detail.press(2,at+v.handle())
		detail.move(2,at+v.ring_at(v.SWING))
		check(v.beat==1 and runner.event_id=="practice_ding","只敲一次不能开演")
		detail.release(2,at+v.ring_at(-v.SWING),false)
	await frames(110)
	check(runner.event_id=="success" and play.scenery.panels==["moon_lit"],"排练敲两声，月亮确实回来")
	for i in 360:
		if runner.event_id=="promise" and not play.changing_act: break
		await physics_frame
	check(runner.event_id=="promise" and not play.changing_act and play.items.has("cup"),"换幕上杯子，先答应前排还月亮")
	scene.leave()
	await frames(6)

func brake_pedal() -> void:
	var scene = House.instantiate()
	root.add_child(scene)
	var issue: String = scene.launch(book.duplicate(true),true,"plumbing","brake",{"audio_enabled":false})
	if not issue.is_empty():
		check(false,issue)
		scene.queue_free()
		return
	await frames(24)
	var body = scene.stage.body
	var play = scene.play
	var wheel = play.items.governor
	check(play.items.size()==1 and play.scenery.panels==["moon_rig"],"只摆一只红轮")
	await drag(body,0,Vector2(540,275))
	await drag(body,0,Vector2(540,453))
	check(play.runner.event_id=="brake" and play.scenery.rotor==0 and wheel.rotation==0,"拖手不能转轮或跳过点刹")
	check(not scene.stage.buttons().has("inspect_"+str(wheel.name)),"没有重复红轮按钮")
	scene.leave()
	await frames(6)

func bolt_test() -> void:
	var scene = House.instantiate()
	root.add_child(scene)
	var issue: String = scene.launch(book.duplicate(true),true,"plumbing","bolt",{"audio_enabled":false})
	if not issue.is_empty():
		check(false,issue)
		scene.queue_free()
		return
	await frames(20)
	var play = scene.play
	var wheel = play.items.governor
	var stage = scene.stage
	var detail = stage.detail
	var command: String = stage.command_at(stage.to_local(wheel.global_position))
	check(command=="inspect_"+str(wheel.name) and not wheel.lifted(),"固定红轮不占手")
	stage.activate(command)
	var v = detail.view
	if v:
		var at: Vector2 = v.position
		detail.press(1,at+v.handle(0))
		detail.release(1,at,true)
		check(v.locked==-1,"触控取消不会上锁")
		detail.press(1,at+v.handle(0))
		detail.release(1,at,false)
		check(v.locked==0,"第一道销")
		v.advance_prop(3.5)
		check(v.locked==-1 and v.slipped,"另一只手慢了，销子弹开")
		detail.close()
		await frames(5)
		check(play.runner.event_id=="bolt","退出可重新锁轮")
		stage.activate(command)
		v=detail.view
		for side in [1,0]:
			detail.press(1,at+v.handle(side))
			detail.release(1,at,false)
		await frames(48)
	check(not detail.visible and play.runner.event_id=="safe" and not wheel.visible,"两道销可以倒序锁定，完成后收起")
	scene.leave()
	await frames(6)

func handover() -> void:
	var scene = House.instantiate()
	root.add_child(scene)
	var problem: String = scene.launch(book.duplicate(true),true,"rig","wobble",{"audio_enabled":false})
	if not problem.is_empty():
		check(false,problem)
		scene.queue_free()
		return
	await frames(36)
	var play = scene.play
	var body = scene.stage.body
	await drag(body,1,Vector2(822,342))
	check(play.runner.event_id=="saved" and play.runner.variables.knows_name,"伸手扶肩，记住阿九")
	await frames(222)
	await drag(body,1,Vector2(723,155))
	await frames(166)
	var cat = play.ensemble.actors.lampcat
	var props = scene.stage.props
	var box = play.items.winch
	check(cat.rig.skin==play.Wardrobe.SKINS[play.Wardrobe.INDEX.cat],"猫使用演员戏服")
	check(props.offered_items.has(box) and play.ensemble.owner(box)=="lampcat","猫主动递出")
	check(scene.stage.speech_cards.messages.has(cat.get_instance_id()),"猫师傅自己说话")
	body.begin(1,body.controls[1])
	body.aim_drag(box.position)
	await frames(26)
	body.finish()
	props.offer(1)
	await frames(4)
	if not box.lifted(): props.take()
	await frames(12)
	check(play.runner.event_id=="thread" and play.ensemble.owner(box)==ROLE,"接过真实道具")
	scene.stage.activate("inspect_"+str(box.name))
	await frames(21)
	var detail = scene.stage.detail
	var rope = detail.view
	check(rope!=null and box.game=="穿吊绳","摇月机先穿绳")
	if rope:
		var base: Vector2 = rope.position
		detail.press(1,base+rope.end)
		detail.move(1,base+rope.PEGS[0])
		detail.release(1,base,true)
		check(rope.step==0,"取消还原穿绳进度")
		detail.press(1,base+rope.end)
		detail.release(1,base+rope.PEGS[0],false)
		rope.advance_prop(2.5)
		check(rope.step==0 and rope.slipped,"超时滑一环")
		detail.press(1,base+rope.end)
		for point in rope.PEGS: detail.move(1,base+point)
		detail.release(1,base+rope.end,false)
		await frames(45)
	check(play.runner.event_id=="crank" and box.game=="" and not detail.visible,"同一台摇月机换回摇柄")
	scene.stage.activate("inspect_"+str(box.name))
	await frames(24)
	var v = detail.view
	if v:
		var at: Vector2 = v.position+v.handle()
		detail.press(1,at)
		detail.release(1,at+Vector2.DOWN*200,false)
		check(not v.complete() and v.wound==0,"不能直接穿过轮轴")
		for half in 2:
			if half==1:
				check(v.jammed(),"只摇把手不能越过卡扣")
				var latch: Vector2 = v.position+v.Art.CATCH
				detail.press(1,latch)
				detail.release(1,latch,true)
				check(v.jammed(),"系统取消不能打开保险")
				detail.press(1,latch)
				detail.release(1,latch,false)
				check(v.unlocked,"点金星解锁")
			detail.press(1,v.position+v.handle())
			for j in range(1,31):
				var angle: float = v.Art.START+(half*30+j)*PI/20
				detail.move(1,v.position+v.Art.AXLE+Vector2.from_angle(angle)*v.Art.RADIUS)
			detail.release(1,v.position+v.handle(),half==1)
			check(detail.visible and not v.complete(),"中途换手或系统取消不算完成")
		detail.press(1,v.position+v.handle())
		detail.release(1,v.position+v.handle(),false)
		await frames(8)
	check(not detail.visible and play.runner.event_id=="signal","转到顶后松手，等待举手试灯")
	scene.leave()
	await frames(6)

func gestures() -> void:
	var scene = House.instantiate()
	root.add_child(scene)
	var issue: String = scene.launch(book.duplicate(true),true,"mistake","double_ring",{"audio_enabled":false})
	if not issue.is_empty():
		check(false,issue)
		scene.queue_free()
		return
	await frames(16)
	var stage = scene.stage
	var detail = stage.detail
	var bell = scene.play.items.bell
	stage.activate(stage.command_at(stage.to_local(bell.global_position)))
	var v = detail.view
	if v:
		var at: Vector2 = v.position
		detail.press(1,at+v.handle())
		detail.release(1,at+v.ring_at(-v.SWING),false)
		check(v.beat==0,"反向不能抢拍")
		detail.press(1,at+v.handle())
		detail.move(1,at+v.ring_at(v.SWING))
		detail.move(1,at+v.ring_at(-v.SWING))
		detail.release(1,at,true)
		check(v.beat==0 and not v.complete(),"中断退回上一拍")
		detail.press(1,at+v.handle())
		detail.release(1,at+v.ring_at(v.SWING),false)
		v.advance_prop(1.8)
		check(v.beat==0 and v.overtime,"甩铃超时留在特写")
		for angle in [v.SWING,-v.SWING]:
			detail.press(1,at+v.handle())
			detail.release(1,at+v.ring_at(angle),false)
		await frames(48)
	check(not detail.visible and scene.play.runner.event_id=="snap","金铃分两次拖动也能完成")
	await frames(88)
	check(scene.play.scenery.panels==["moon_wings"] and not bell.visible,"同样的两声铃，正式演出时月亮没有回来")
	for game in ["擦月亮","穿吊绳"]:
		var prop=preload("res://props/core/prop_registry.gd").lookup("MoonCup" if game=="擦月亮" else "MoonWinch")
		v=prop.scene_for(game).instantiate()
		v.bind(null,stage)
		if game=="擦月亮":
			v.press(v.MARKS[0])
			v.move(v.MARKS[0]+Vector2(60,0))
			v.cancel()
			check(v.clean==0 and v.dirt[0]==v.RUB,"擦拭中断还原本笔")
		for i in 480:
			v.perform_step(1.0/60)
			if v.complete(): break
		check(v.complete(),"替演可完成 "+game)
		v.free()
	for kind in ["MoonCup","PourCup","FlyBell","FlyBrake","BeatSlate","FlyGovernor"]:
		var data=preload("res://props/core/prop_registry.gd").lookup(kind)
		v = data.closeup_scene.instantiate()
		v.bind(null,stage)
		if kind in ["MoonCup","PourCup"]:
			v.press(v.handle())
			v.finish(v.handle())
			v.cancel()
			check(v.payoff<0,"只点杯子不算通过")
			v.press(v.handle())
			v.move(v.handle()+Vector2.UP*120 if v.pour else v.moon()+Vector2(2,182))
			check(v.ready(),"杯子对准")
			v.cancel()
			check(v.payoff<0,"系统中断不算松手")
		if kind=="BeatSlate":
			v.press(v.handle())
			v.move(v.handle()+Vector2.DOWN*236)
			v.finish(v.handle())
			v.cancel()
			check(v.hits==0 and v.misses==1,"错拍后拍板复位")
		for i in 480:
			v.perform_step(1.0/60)
			if v.complete(): break
		check(v.complete(),"替演可完成 "+kind)
		v.free()
	scene.leave()
	await frames(6)

func change_and_brake() -> void:
	var scene = House.instantiate()
	root.add_child(scene)
	var issue: String = scene.launch(book.duplicate(true),false,"mistake","honest",{"audio_enabled":true})
	if not issue.is_empty():
		check(false,issue)
		scene.queue_free()
		return
	var stage = scene.stage
	var play = scene.play
	var sound = stage.sound
	check(play.caption_source=="前排" and stage.audience_speaking,"观众台词不是导演")
	check(sound.next.has("laugh"),"前排起哄用笑声回应")
	for i in 330:
		if play.changing_act: break
		await physics_frame
	check(play.changing_act and not stage.can_perform(),"合幕时屏蔽操作")
	await frames(31)
	check(stage.get_node("House").cover>0.98 and play.act.id=="mistake","换景前完全合幕")
	await frames(13)
	check(play.act.id=="plumbing" and play.runner.elapsed==0,"换幕不消耗新幕倒计时")
	await frames(29)
	check(not play.changing_act and stage.can_perform(),"开幕后恢复操作")
	var wheel = play.items.governor
	var at: Vector2 = stage.to_local(wheel.global_position)
	var cmd: String = stage.command_at(at)
	check(cmd=="inspect_"+str(wheel.name) and stage.command_at(wheel.detail_tag(at,stage.time).get_center())==cmd,"轮心和提示牌都能点")
	stage.activate(cmd)
	var detail = stage.detail
	var panel = detail.view
	if panel:
		var point: Vector2 = panel.position+panel.CENTER
		detail.press(4,point)
		detail.release(4,point,false)
		check(panel.phase==0 and panel.misses==1,"不能乱按过关")
		for turn in 3:
			for i in 190:
				if panel.on_mark(): break
				await physics_frame
			detail.press(4,point)
			detail.release(4,point,true)
			check(panel.phase==turn,"触控中断不算命中")
			detail.press(4,point)
			detail.release(4,point,false)
		await frames(45)
	check(play.runner.event_id=="quick_pedal" and not detail.visible,"连续三次点刹后只需踩脚")
	await drag(stage.body,3,Vector2(842,667))
	check(play.runner.event_id=="bolt" and play.items.governor==wheel and wheel.game=="锁红轮","同一只红轮改为插销玩法")
	sound.enabled=false
	check(not sound.playing and sound.get_children().all(func(channel): return not channel.playing),"静音停止全部声道")
	scene.leave()
	await frames(8)

func bow_test() -> void:
	var scene = House.instantiate()
	var bill = preload("res://theatre/theatre.tscn").instantiate()
	root.add_child(bill)
	root.add_child(scene)
	var issue: String = scene.launch(book.duplicate(true),false,"curtain","toast",{"audio_enabled":false,"bill_stage":bill})
	if not issue.is_empty():
		check(false,issue)
		scene.queue_free()
		bill.queue_free()
		return
	scene.change_scene("open")
	var play = scene.play
	for i in 520:
		if play.runner.finished: break
		await physics_frame
	await frames(96)
	check(scene.stage.curtain_call!=null and play.ensemble.actors.size()==2,"正式演出全员谢幕")
	for actor in play.ensemble.actors.values(): check(actor.chest.rotation < -0.76,"正式演出鞠躬")
	var stage = scene.stage
	var body = stage.body
	var pointer = stage.pointer
	check(not stage.can_pose(),"行礼期间不能抢控制权")
	await frames(92)
	for actor in play.ensemble.actors.values(): check(absf(actor.chest.rotation)<0.05,"鞠躬后起身")
	check(stage.can_pose() and body.is_physics_processing() and not stage.can_perform(),"谢幕后只交还角色操控")
	var result: String = play.runner.result
	var coverage_before: Dictionary = play.runner.coverage.duplicate()
	var palm: Vector2 = body.controls[0]
	var cup: Vector2 = play.items.full_cup.position
	pointer.press(pointer.MOUSE,palm)
	for i in 24:
		pointer.move(pointer.MOUSE,palm+Vector2(-2,-6)*(i+1))
		await physics_frame
	pointer.release(pointer.MOUSE,palm+Vector2(-48,-144))
	await frames(12)
	check(body.controls[0].distance_to(palm)>75 and play.items.full_cup.position.distance_to(cup)>70,"谢幕后鼠标挥手，杯子跟手")
	var foot: Vector2 = body.controls[3]
	pointer.press(2,foot)
	for i in 24:
		pointer.move(2,foot+Vector2(3*(i+1),-25*sin(PI*(i+1)/24.0)))
		await physics_frame
	pointer.release(2,foot+Vector2(72,0))
	await frames(16)
	check(body.controls[3].x>foot.x+35,"谢幕后触控迈步，不被谢幕动画拉回")
	check(play.runner.finished and play.runner.result==result and play.runner.coverage==coverage_before,"自由活动不改变结局")
	check(stage.buttons().has_all(["menu","restart"]),"保留返回和重演")
	scene.stage.activate("restart")
	await frames(80)
	check(not scene.stage.curtain_call and not play.runner.finished and scene.stage.body.is_physics_processing(),"再演一次恢复操控")
	scene.leave()
	bill.queue_free()
	await frames(6)

func run() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../作品/谁把月亮喝了？.playbook").simplify_path()
	var decoded := Package.unpack_book(FileAccess.get_file_as_bytes(path))
	if decoded.error!="":
		push_error(decoded.error)
		quit(1)
		return
	book = decoded.book
	check_copy()
	for blame in [true,false]:
		for save_cat in [true,false]:
			for slow in [true,false]:
				for end in ["toast","smiles","debut" if save_cat else "stand_in"]:
					route(blame,save_cat,slow,end)
	for act in book.acts: check(act.opening.pages==1,"无需跨屏赶路")
	await rehearsal()
	await brake_pedal()
	await bolt_test()
	await bow_test()
	await gestures()
	await change_and_brake()
	await handover()
	print("Moon: 24 paths, ",coverage.size()," routes, ",failures," failures")
	quit(int(failures>0))
