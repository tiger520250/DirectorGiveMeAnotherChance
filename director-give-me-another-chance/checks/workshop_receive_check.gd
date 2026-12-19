extends SceneTree
const House=preload("res://workshop/runtime/playhouse.tscn")
const Package=preload("res://workshop/core/package.gd")
var failures:=0
var checks:=0
func expect(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(why)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
func run():
	for mode in ["walk","wrong","drop","timeout","door","full"]: await visit(mode)
	print("Workshop receive: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
func visit(mode:String):
	var b=JSON.parse_string(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json"))
	var act=b.acts[0]
	var cue=act.events[0]
	cue.effects[0].value="receive"
	var cup=act.opening.props[0]
	if mode!="wrong":
		cup.owner="visitor"
		cup.hand=1
	if mode=="timeout": cue.seconds=0.25
	if mode=="door": act.opening.doors=[{"id":"front","name":"门","x":810,"open":false}]
	if mode=="full":
		for i in 2:
			var spare=cup.duplicate(true)
			spare.id="spare"+str(i)
			spare.owner="host"
			spare.hand=i
			act.opening.props.append(spare)
	var packed=Package.pack_book(b)
	expect(packed.error=="",mode+": "+packed.error)
	if packed.error!="": return
	var house=House.instantiate()
	root.add_child(house)
	var issue=house.launch(Package.unpack_book(packed.bytes).book,false,"","",{"role":"visitor"})
	expect(issue=="",mode+": "+issue)
	if issue!="":house.queue_free();return
	var p=house.play
	p.stage.sound.enabled=false
	var cast=p.ensemble
	var body=p.stage.body
	var item=p.items.glass
	await frames(12)
	if mode=="drop": p.stage.props.drop(item)
	if mode=="walk": body.translate_pose(-130)
	if mode=="walk":
		for i in 810:
			if p.runner.event_id!="serve": break
			await physics_frame
	else: await frames(270 if mode in ["full","door"] else 33)
	var who:String=cast.owner(item)
	var label:String=mode+" owner="+who+" event="+p.runner.event_id+" jobs="+str(cast.jobs)+" positions="+str([item.position,cast.actors.host.controls.slice(0,2)])
	match mode:
		"walk":
			expect(who=="host" and p.runner.event_id=="thanks" and cast.last_status.get("host")=="success",label)
			expect(not body.carrying[1] and not p.stage.props.bindings.has(1) and item.grips.is_empty() and item.guest_hand>=0,"exclusive ownership")
		"wrong": expect(who=="host" and cast.last_status.get("host")=="unavailable" and p.runner.event_id=="leave",label)
		"drop": expect(who=="" and cast.last_status.get("host")=="interrupted" and p.runner.event_id=="leave",label)
		"timeout": expect(who=="visitor" and p.runner.event_id=="leave" and cast.requests.is_empty() and cast.jobs.is_empty(),label)
		"door","full":
			expect(who=="visitor" and cast.jobs.get("host",{}).get("state")=="waiting",label)
			if mode=="door": p.entry.accept("visitor","completed")
			else: cast.release(p.items.spare0)
			for i in 540:
				if p.runner.event_id!="serve": break
				await physics_frame
			expect(cast.owner(item)=="host" and p.runner.event_id=="thanks",mode+": resume with real hand")
	house.queue_free()
	await frames(5)
