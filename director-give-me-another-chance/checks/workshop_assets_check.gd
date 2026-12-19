extends SceneTree
## godot --headless --path <project> --script res://checks/workshop_assets_check.gd
const Studio = preload("res://workshop/assets/studio.gd")
const Catalog = Studio.Catalog
const Score = Studio.Score
const Condition = preload("res://workshop/runtime/conditions.gd")
var studio: Studio
var errors := 0
var count := 0
var output := {}
var cancelled := false

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		errors += 1
		push_error(label)

func wait_ticks(n: int) -> void:
	for i in n: await physics_frame

func asset(kind: String, data: Dictionary) -> Dictionary:
	return {"kind":kind,"id":"keep","name":"示范","data":data}

func roundtrip(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data))

func _press(p: Vector2, down: bool, touch: bool) -> void:
	var e
	if touch:
		e = InputEventScreenTouch.new()
		e.index = 3
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
	e.position = studio.stage.stage.get_global_transform_with_canvas()*p
	e.pressed = down
	root.push_input(e,true)

func _drag(a: Vector2, b: Vector2, touch: bool) -> void:
	_press(a,true,touch)
	for j in 24:
		var e
		if touch:
			e = InputEventScreenDrag.new()
			e.index = 3
		else:
			e = InputEventMouseMotion.new()
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
		e.position = studio.stage.stage.get_global_transform_with_canvas()*a.lerp(b,(j+1)/24.0)
		root.push_input(e,true)
		await physics_frame
	_press(b,false,touch)
	await wait_ticks(8)

func _hold(seconds: float) -> void:
	var spec := {"kind":"action","ref":"raise","seconds":seconds}
	var c := Condition.new(spec,{})
	var second := Condition.new(spec,{})
	var ctx := {"facts":{"action":[{"role":"a","ref":"raise"}]},"early":false}
	check(not c.evaluate(ctx,0.3),"first actor incomplete")
	ctx.facts.action[0].role = "b"
	check(not c.evaluate(ctx,0.25),"two actors cannot pool time")
	check(c.evaluate(ctx,0.25),"second actor complete")
	check(not second.evaluate(ctx,0.25),"independent condition")
	ctx.facts.action = []
	check(not c.evaluate(ctx,0.25),"missing actor clears hold")

func _actions() -> void:
	var body := studio.stage.body
	var start := Catalog.capture("action",body)
	var raise := asset("action",{"builtin":"raise"})
	check(not Score.evaluate(raise,body).matched,"rest != raise")
	await _drag(body.controls[0], Vector2(body.controls[10].x-55,172),false)
	check(not studio.quick.visible,"drag does not open joint settings")
	var hit := Score.evaluate(raise,body)
	check(hit.matched and hit.seconds==0.5,"mouse raises actual hand: "+str(hit))
	_hold(hit.seconds)
	studio._capture()
	studio._save()
	check(output.id=="keep" and output.data.points.size()==15,"stable ID and complete reference")
	var own := roundtrip(output)
	var result := Score.evaluate(own,body)
	check(result.matched and result.score>99,"roundtrip capture: "+str(result))
	var one:=own.duplicate(true)
	one.data.stable=false
	one.data.weights.fill(0)
	one.data.required=[2]
	one.data.allowed=[2]
	one.data.mirror=true
	var contacts:=body.contacts.duplicate()
	for feet in [{2:true},{3:true},{2:true,3:true},{}]:
		body.contacts.clear()
		for foot in feet: body.contacts[foot]=Vector2.ZERO
		var judged:=Score.evaluate(one,body)
		check(judged.matched==(feet.size()==1),"mirror requires exactly one support foot: "+str(feet))
		if judged.matched: check(judged.flip==feet.has(3),"support direction")
	body.contacts.clear()
	body.contacts[3]=Vector2.ZERO
	one.data.mirror=false
	check(not Score.evaluate(one,body).matched,"left support rejected with mirror disabled")
	body.contacts.assign(contacts)
	own.data.required = [0]
	check(not Score.evaluate(own,body).matched,"raised palm cannot support")
	own.data.required = [2,3]
	check(Score.evaluate(own,body).matched,"both feet in contact")
	own.data.allowed = [2,3]
	own.data.weights.fill(0)
	own.data.weights[0] = 1
	own.data.mirror = false
	var before := body.danger
	body.danger = 1.0
	check(not Score.evaluate(own,body).matched,"support outside safety range")
	body.danger = before
	for rule in Catalog.Session.BOARDS:
		var real := Score.Eval.evaluate(Score.Sample.new(body,&"test"),rule)
		var copy := roundtrip(asset("action",Catalog.official("action",rule.id)))
		var got := Score.evaluate(copy,body)
		check(got.matched==(real.reason=="" and real.score>=rule.threshold) and absf(real.score-got.score)<0.01,"training parity "+str(rule.id)+str([real,got]))
	studio._reset()
	await wait_ticks(8)
	check(not Score.evaluate(output,body).matched,"recorded raise must reject idle without hand edits")
	check(not Score.evaluate(own,body).matched,"weighted hand differs")
	own.data.weights[0] = 0
	own.data.weights[1] = 1
	check(Score.evaluate(own,body).matched,"ignored hand")
	await _drag(body.controls[1], Vector2(body.controls[10].x+55,172),true)
	var strict := asset("action",Catalog.official("action","raise"))
	strict.data.mirror = false
	check(not Score.evaluate(strict,body).matched,"wrong side")
	strict.data.mirror = true
	check(Score.evaluate(strict,body).matched and Score.evaluate(strict,body).flip,"touch mirrored hand")
	check(Score.evaluate(output,body).matched and Score.evaluate(output,body).flip,"recorded raise accepts opposite hand")
	start.weights.fill(1)
	var changed := asset("action",start)
	var score: float = Score.evaluate(changed,body).score
	changed.data.threshold = score
	check(score<100 and Score.evaluate(changed,body).matched,"inclusive threshold")
	changed.data.threshold = 100
	check(not Score.evaluate(changed,body).matched,"editable threshold")
	var spins := studio.settings.find_children("*","SpinBox",true,false)
	spins[-1].value=4.5
	studio._capture()
	check(studio.draft.data.weights.back()==4.5,"manual weight survives recapture")
	studio.edit(roundtrip(studio.draft))
	studio._capture()
	check(studio.draft.data.weights.back()==4.5,"saved manual weight survives reopen and recapture")
	studio._focus_mode(true)
	check(studio.draft.data.weights.max()==1.0,"rest capture does not emphasize noise")
	studio.edit(raise)
	studio._save()
	check(output.id!="keep" and not output.data.has("builtin") and raise.data.size()==1,"official save as")
	check(not Score.evaluate(asset("action",{"builtin":"bow"}),body).matched,"no bow at rest")
	var bow := asset("action",{"builtin":"bow"})
	var observer := Score.watch(body)
	body.chest.rotation = 0.7
	observer.session.observe(Score.Sample.new(body,observer.session.actor),0.016,false)
	body.chest.rotation = 0
	observer.session.observe(Score.Sample.new(body,observer.session.actor),0.016,false)
	check(Score.evaluate(bow,body).matched,"bow completes after returning upright")
	var stride := asset("action",{"builtin":"stride"})
	check(not Score.evaluate(stride,body).matched,"no stride at rest")
	body.landed.emit(0,Vector2(610,655),Vector2(750,655))
	body.landed.emit(1,Vector2(730,655),Vector2(920,655))
	check(Score.evaluate(stride,body).matched,"stride from official landed events")
	await wait_ticks(2)
	check(not Score.evaluate(stride,body).matched,"no stale stride")

func _faces() -> void:
	studio.edit(asset("face",{}))
	await wait_ticks(6)
	var view := studio.stage.mirror
	var body := studio.stage.body
	var pt := view.ORIGIN+view.paint.anchor(view.pose,0)*view.ZOOM
	await _drag(pt,pt+Vector2(0,-34),true)
	check(view.pose.brows[0].y< -0.8,"drag painted eyebrow")
	studio._capture()
	studio._save()
	var f := roundtrip(output)
	f.data.parts = [0]
	view.pose.jaw = 1
	check(Score.evaluate(f,body).matched,"ignored jaw")
	view.pose.brows[0] = Vector2.ZERO
	check(not Score.evaluate(f,body).matched,"selected eyebrow")
	view.pose.brows[1] = Vector2.UP
	f.data.mirror = true
	check(Score.evaluate(f,body).matched,"mirrored eyebrow")
	studio.edit(roundtrip(f))
	check(0 in studio.draft.data.parts,"restore integer UI mask")
	f.data.parts = []
	check(not Score.evaluate(f,body).matched,"reject empty parts")
	var raw := Catalog.Smile.evaluate(view.pose)
	check(Score.evaluate(asset("face",{"builtin":"smile"}),body).score==raw.score,"face rule parity")
	for key in Catalog.Legacy.MOODS:
		var data := roundtrip(Catalog.official("face",key))
		check(Catalog.face_rule(data.face).target().matches_expression(key),"example "+key)
	studio._cancel()
	check(cancelled,"cancel signal")

func _run() -> void:
	studio = Studio.new()
	studio.edit(asset("action",{}))
	root.add_child(studio)
	studio.saved.connect(func(data): output=data)
	studio.cancelled.connect(func(): cancelled=true)
	await wait_ticks(8)
	var at:=Vector2(studio.stage.body.controls[2])
	_press(at,true,true)
	_press(at,false,true)
	await wait_ticks(2)
	check(studio.quick.visible and studio.stage.marked_joint==2,"touch opens right foot rules")
	var spin:=studio.quick.find_children("*","SpinBox",true,false)[0] as SpinBox
	spin.value=2.5
	for b in studio.quick.find_children("*","Button",true,false):
		if b.text=="须离地": b.pressed.emit()
	check(studio.draft.data.weights[2]==2.5 and 2 not in studio.draft.data.allowed,"edit selected foot")
	studio._save()
	check(output.data.weights[2]==2.5 and 2 not in output.data.allowed,"capture preserves direct edits")
	at=studio.stage.body.controls[1]
	_press(at,true,false)
	_press(at,false,false)
	check(studio.stage.marked_joint==1,"mouse selects left hand")
	studio.edit(asset("action",{}))
	await wait_ticks(8)
	await _actions()
	await _faces()
	for bad in [{},{"builtin":"missing"},{"builtin":"arc","points":[1]},{"builtin":"raise","relations":[{}]}]:
		check(not Score.evaluate(asset("action",bad),studio.stage.body).matched,"reject malformed data")
	studio.queue_free()
	await process_frame
	print("workshop_assets_check: %d checks, %d failures" % [count,errors])
	quit(1 if errors else 0)
