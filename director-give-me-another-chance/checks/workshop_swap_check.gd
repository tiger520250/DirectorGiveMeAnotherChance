extends SceneTree
const EntryPanel=preload("res://props/entry_view.gd")
const Stage=preload("res://theatre/theatre.tscn")
const S=preload("res://workshop/core/schema.gd")
const Exchange=preload("res://workshop/runtime/book_exchange.gd")
# A real ENet session with a single delayed outgoing verb. Incoming traffic,
# including cancellation and stage events, still goes through the lobby.
class DelayedLink extends RefCounted:
	var original
	var guest:bool
	var exchange
	var stage
	var waiting:=[]
	var verb:="final_frame"
	func _init(room):
		original=room
		stage=room.stage
		exchange=room.exchange
		guest=room.guest
	func _send(msg:Array,reliable:=true):
		if msg[3]==verb:
			waiting.append(msg.duplicate(true))
		else: original._send(msg,reliable)
	func flush():
		for packet in waiting: original._send(packet,true)
		waiting.clear()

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
	var book:=S.blank("换角三幕")
	book.mode="coop"
	book.max_players=2
	book.roles=[S.role("甲"),S.role("乙")]
	book.roles[0].id="left"
	book.roles[1].id="right"
	book.acts=[S.act("相遇",book.roles),S.act("交换",book.roles),S.act("回来",book.roles)]
	book.entry=book.acts[0].id
	book.acts[1].swap=["left","right"]
	book.acts[1].opening.actors[0].skin="velvet"
	book.acts[1].opening.actors[1].skin="mime"
	for i in 3:
		var cup=preload("res://workshop/core/opening.gd").default_item("Cup","tea",752)
		cup.personal=true
		book.acts[i].opening.props=[cup]
		if i>0: book.acts[i].inherit=[{"field":"props","role":"left"},{"field":"props","role":"right"}]
	for i in 3:
		var cue:Dictionary=book.acts[i].events[0]
		cue.routes=[S.route({"kind":"timeout","seconds":3},book.acts[i+1].entry if i<2 else "@end")]
		cue.role_prompts={"left":"拿起花","right":"递出花"}
	for i in 42:
		book.assets.append({"id":"alpha"+str(i),"name":"甲的秘密"+str(i),"kind":"line","data":{"role":"left","words":["海风","来了"]}})
	book.assets.append({"id":"beta","name":"乙的秘密","kind":"line","data":{"role":"right","words":["灯火","亮了"]}})
	var house=preload("res://workshop/runtime/playhouse.tscn").instantiate()
	root.add_child(house)
	var solo:String=house.launch(book,true,book.acts[1].id,"",{"role":"left"})
	if solo!="": push_error(solo);quit(1);return
	expect(house.play.role=="right" and house.play.understudy.slots==["left"],"start second act with substitute")
	house.play.retry()
	expect(house.play.role=="right" and house.play._lines.size()==1,"retry does not swap twice")
	house.leave()
	await wait_frames(8)
	var issue:String=host.invite(book)
	if issue!="": push_error(issue);quit(1);return
	await wait_frames(12)
	guest.accept({})
	await wait_frames(95)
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
	var link:=DelayedLink.new(g.room)
	g.room=link
	var stale:=[]
	var held_clock:=false
	var checked_ready:=false
	for i in 3:
		var expected:String="right" if i==1 else "left"
		var other:String="left" if i==1 else "right"
		var released:=false
		for tick in 270:
			if not is_instance_valid(g) or not is_instance_valid(h):
				push_error("show closed during handoff: "+str([guest.reason,host.reason]));quit(1);return
			if i==1 and not link.waiting.is_empty():
				if link.verb=="final_frame":
					stale=link.waiting.front().duplicate(true)
					var elapsed:float=h.run.total_elapsed
					var invalid=stale.duplicate(true)
					invalid[5]=h.play.role
					h.receive(invalid)
					await wait_frames(8)
					held_clock=h.run.paused and g.run.paused and h.run.total_elapsed==elapsed and h.run.act_id==book.acts[0].id
					link.verb="act_ready"
					link.flush()
				else:
					var elapsed:float=h.run.total_elapsed
					h.receive(stale)
					var wrong=link.waiting.front().duplicate(true)
					wrong[2]-=1
					h.receive(wrong)
					await wait_frames(12)
					checked_ready=h.run.paused and g.run.paused and not g.waiting_lines and h.run.total_elapsed==elapsed and h.run.elapsed==0.0
					link.verb=""
					link.flush()
			if g.run.act_id==book.acts[i].id and not g.waiting_lines and not g.run.paused: break
			# A guest with no usable final observation of the other actor must
			# still receive the correct grip on crossing the curtain.
			if i>0:
				if i==2 and not released and h.run.act_id==book.acts[1].id and h.run.elapsed>=2.65:
					g.play.stage.props.drop(g.play.items.tea)
					released=true
				if i==2 and released and h.run.act_id==book.acts[1].id:
					# Keep a convincing but stale held sample until the reliable reply arrives.
					h.play.copies.samples.tea={"grips":[0],"point":h.play.ensemble.actors.left.controls[0],"angle":0.0,"count":0}
				elif h.run.act_id==book.acts[i-1].id and not h.run.paused:
					h.play.copies.samples.clear()
					h.play.peer_pose_current=false
				g.play.copies.samples.clear()
				g.play.peer_pose_current=false
			await process_frame
		await wait_frames(22)
		if i==0:
			h.play.stage.props.restore_grips(h.play.items.tea,[0])
			g.play.stage.props.restore_grips(g.play.items.tea,[1])
			await wait_frames(24)
		for peer in [h,g]:
			var hand=0 if peer.play.role=="left" else 1
			var held=[] if i==2 and peer.play.role=="left" else [hand]
			expect(peer.play.items.tea.grips==held,"wrong hand "+str([peer.play.role,i,peer.play.items.tea.grips]))
			expect(peer.play.items.size()==1,"no double cup")
		if i==1:
			expect(held_clock,"wrong-role frame cannot bypass seal or advance the clock")
			expect(checked_ready,"host clock waits for actual guest readiness after the new script arrives")
			link.verb=""
			g.room=link.original
			h.receive(stale)
			expect(h.run.act_id==book.acts[1].id and h.epoch==g.epoch,"duplicate old final frame cannot open twice")
		if i==2: expect(released,"released before handoff")
		expect(not h.run.paused and not g.run.paused and h.play.stage.can_process() and g.play.stage.can_process(),"actors unfrozen after transfer")
		expect(h.run.act_id==book.acts[i].id and h.play.role==expected and g.play.role==other,"active seats "+str(i))
		expect(h.play.remote_role==other and g.play.remote_role==expected,"remote cast")
		expect(g.play._lines.size()==(42 if i==1 else 1),"line count")
		expect(g.play._lines.all(func(row):return row.data.role==other and row.data.words[0]!=("灯火" if i==1 else "海风") and row.data.words[0]!="…"),"local words")
		expect(g.play.book.assets.all(func(row):return row.data.role==other or row.data.words==["…"]),"inactive role redacted")
		expect(g.play.received_prompt==("拿起花" if i==1 else "递出花"),"role note "+str(i)+g.play.received_prompt)
		expect(g.play.ensemble.actors[other]==g.play.stage.body,"own body "+str(i))
		for live in [g,h]:
			expect(live.play.ensemble.actors.left.rig.skin==live.play.stage.SKINS[1 if i==1 else 0],"costume follows role and resets "+str(i))
	host.cancel()
	await wait_frames(18)
	# Same player and role across three acts, ending with no lines at all.
	var scoped=book.duplicate(true)
	scoped.acts[1].erase("swap")
	scoped.assets=[]
	for i in 3:
		scoped.acts[i].events[0].routes[0].when.seconds=1.5
		if i==2: continue
		scoped.assets.append({"id":"secret_"+str(i),"name":"幕内台词","kind":"line","data":{"role":"right","events":[scoped.acts[i].entry],"words":["开场白" if i==0 else "下一幕暗号"]}})
	var error:String=host.invite(scoped)
	if error!="": push_error(error);quit(1);return
	await wait_frames(12)
	guest.accept(scoped)
	await wait_frames(95)
	host.choose("left")
	guest.choose("right")
	await wait_frames(12)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(14)
	if not host.can_start(): push_error("scoped play not ready");quit(1);return
	host.begin()
	await wait_frames(25)
	h=a.room.workshop.live
	g=b.room.workshop.live
	if not h or not g: push_error("scoped opening missing");quit(1);return
	for i in 3:
		for tick in 180:
			if g.run.act_id==scoped.acts[i].id and not g.run.paused and not h.run.paused: break
			await process_frame
		expect(g.run.act_id==scoped.acts[i].id and not g.waiting_lines and not g.run.paused and not h.run.paused,"same-role opening "+str(i))
		var words=JSON.stringify(g.play.book.assets)
		expect(words.contains("开场白")== (i==0) and words.contains("下一幕暗号")== (i==1),"only this act's private words "+str(i))
		expect(g.play._lines.size()==(0 if i==2 else 1),"no redacted choices "+str(i))
		if i>0: expect(not JSON.stringify(guest.book).contains("开场白"),"invitation forgets first act")
		expect(not JSON.stringify([g.house.request,g.run._book]).contains("开场白"),"guest has no duplicate private script in standby state")
	host.cancel()
	await wait_frames(18)
	# Play again without leaving the room. Ignore the ready receipt for an
	# entire opening, then verify cancellation restores both lobby stages.
	var repeat=book.duplicate(true)
	repeat.acts[0].events[0].routes[0].when.seconds=1.0
	for attempt in 2:
		var problem:String=host.invite(repeat)
		if problem!="": push_error(problem);quit(1);return
		await wait_frames(12)
		guest.accept({})
		await wait_frames(95)
		host.choose("left")
		guest.choose("right")
		await wait_frames(12)
		guest.confirm(true)
		host.confirm(true)
		await wait_frames(14)
		if not host.can_start(): push_error("could not restart");quit(1);return
		host.begin()
		await wait_frames(25)
		h=a.room.workshop.live
		g=b.room.workshop.live
		if not h or not g: push_error("no stage after restart");quit(1);return
		expect(h.peer_ready and g.peer_ready,"fresh session is ready")
		if attempt==1:
			h.receive(stale)
			expect(h.run.act_id==book.entry and not h.run.paused,"previous session packet cannot affect a restart")
			g.house.leave()
			await wait_frames(18)
			expect(not a.room.workshop.active and not b.room.workshop.active,"guest exits after reinvite")
			break
		link=DelayedLink.new(g.room)
		link.verb="act_ready"
		g.room=link
		for tick in 240:
			if not link.waiting.is_empty(): break
			await process_frame
		if link.waiting.is_empty(): push_error("not waiting for ready");quit(1);return
		stale=link.waiting.front()
		var frozen:float=h.run.total_elapsed
		await wait_frames(60)
		expect(h.run.total_elapsed==frozen and h.run.paused and g.run.paused,"no clock cost during network stall")
		for tick in 520:
			if host.phase=="closed" and guest.phase=="closed": break
			await process_frame
		expect(host.phase=="closed" and guest.phase=="closed" and host.reason.contains("下一幕") and guest.reason.contains("下一幕"),"missing readiness closes both sides with a reason")
		expect(not a.room.workshop.active and not b.room.workshop.active and a.can_process() and b.can_process() and a.visible and b.visible,"both original stages restored")
		expect(a.room.admitted and b.room.admitted,"timeout preserves the room")
	a.room.leave()
	b.room.leave()
	print("Workshop swap: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
