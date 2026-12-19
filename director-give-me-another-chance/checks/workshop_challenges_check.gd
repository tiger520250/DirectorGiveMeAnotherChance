extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const P=preload("res://workshop/core/package.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Speech=preload("res://actors/speech.gd")
var count:=0
var fails:=0
var h
var p
var book:Dictionary
func expect(ok:bool,msg:String):
	count+=1
	if not ok:
		fails+=1
		push_error(msg)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
var stage
var detail
var pointer
func use(side):
	stage=side.play.stage
	detail=stage.detail
	pointer=stage.pointer
func swipe(a: Vector2, delta: Vector2, id := -1) -> void:
	var p: Vector2 = detail.view.position + a - stage.body.position
	pointer.press(id,p)
	for j in 12:
		pointer.move(id,p+delta*(j+1)/12)
		await physics_frame
	pointer.release(id,p+delta)
	await frames(3)


func tap(word: String) -> void:
	if not detail.visible: expect(false,"speech closed before "+word);return
	var index: int = detail.view.bubbles.find(word)
	expect(index>=0,"missing bubble "+word)
	if index<0: return
	var at: Vector2 = detail.view.position+detail.view.center(index)-stage.body.position
	pointer.press(1,at)
	pointer.release(1,at)
	await frames(2)
func pull(sign_lip: int) -> void:
	if not detail.visible:expect(false,"closed before lip drag");return
	await swipe(detail.view.ANCHOR+Vector2(0,30*sign_lip),Vector2(0,79*sign_lip),2)
const Desk=preload("res://workshop/ui/workbench.gd")
const Catalog=preload("res://workshop/assets/catalog.gd")
func shot(key:String):
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var file:=ProjectSettings.globalize_path("user://workshop_gate_"+key+".png")
	expect(root.get_texture().get_image().save_png(file)==OK,"render")
	print(file)
func run():
	var desk:=Desk.new()
	root.add_child(desk)
	await frames(4)
	var draft:=desk.doc.book.duplicate(true)
	draft.title="今晚的口令"
	draft.mode="race"
	draft.assets=[{"id":"face1","name":"眨眨眼","kind":"face","data":Catalog.official("face","smile")},{"id":"phrase","name":"报幕","kind":"line","data":{"words":["让路","我","来","了"]}}]
	draft.assets[0].data.face.lids[0]=[0.6,0.6]
	draft.assets[0].data.parts=[2,10]
	draft.assets[0].data.seconds=0.65
	draft.assets[0].data.threshold=94
	var act:Dictionary=draft.acts[0]
	act.opening.actors[0].x=545
	act.events[0].prompt="走到舞台右边"
	act.events[0].seconds=60
	act.events[0].routes=[S.route({"kind":"timeout"},"@fail")]
	desk.doc.commit(draft)
	await frames(3)
	desk._switch_view(true)
	for b in desk.props.find_children("*","Button",true,false):
		if b is Button and b.text.contains("＋ 挑战门"): b.pressed.emit();break
	await frames(4)
	var id:String=desk.layout_key
	if not desk.doc.book.acts[0].opening.has("gates"): push_error("missing inspector button");quit(1);return
	desk.layout_view.moved.emit(id,Vector2(845,450))
	await frames(4)
	var row:Dictionary=desk.doc.book.acts[0].opening.gates[0]
	expect(row.x==845 and row.personal and row.ref=="face1","add and move personal gate")
	var face_book:=desk.doc.book.duplicate(true)
	for title in ["01   眨眨眼  ›","口令","让路我来了"]:
		for control in desk.props.find_children("*","Button",true,false):
			if control.text==title: control.pressed.emit();break
		await frames(4)
	expect(desk.doc.book.acts[0].opening.gates[0].ref=="phrase","rebinding via inspector")
	desk.doc.undo()
	expect(desk.doc.book.acts[0].opening.gates[0].ref=="face1","undo rebind")
	desk.doc.redo()
	await frames(5)
	await shot("edit")
	var line_book:=desk.doc.book.duplicate(true)
	for bad in [{"x":-1},{"ref":"gone"},{"unknown":"no"},{"personal":1},{"x":545}]:
		var copy:=line_book.duplicate(true)
		copy.acts[0].opening.gates[0].merge(bad,true)
		expect(P.pack_book(copy).error!="","invalid gate "+str(bad))
	desk.queue_free()
	await frames(4)
	var repeated:=face_book.duplicate(true)
	repeated.acts[0].opening.gates[0].extra_refs=["face1","phrase"]
	for raw in [face_book,line_book,repeated]:
		var pkg=P.pack_book(raw)
		if pkg.error!="": push_error(pkg.error);quit(1);return
		book=P.unpack_book(pkg.bytes).book
		h=House.instantiate()
		root.add_child(h)
		var issue=h.launch(book,false)
		if issue!="":push_error(issue);quit(1);return
		p=h.play
		use(h)
		stage.sound.enabled=false
		await frames(25)
		var gate:Dictionary=p.entry.challenges.gates[id]
		expect(stage.body.wall.x==845 and gate.passed.is_empty(),"closed at start")
		if raw!=line_book:
			await shot("face")
			expect(p.task_caption().contains("眨眨眼"),"target label")
			stage.activate("face")
			await frames(25)
			expect(detail.visible and detail.view._guide_rule==gate.steps[0].rule,"target in face view")
			var paths:Dictionary=detail.view._outlines
			var parts=detail.view.P
			expect(detail.view._face_title=="眨眨眼" and paths.has(parts.UPPER_L) and not paths.has(parts.EYE_L) and paths.has(parts.EYE_R),"closed eye has a single lid, open eye keeps pupil")
			var guide:Dictionary=detail.view._workshop_score
			expect(guide.score==p.scores.face1.score and guide.errors.keys().all(func(i):return i in [2,10]),"guide follows enabled eyelids only")
			await shot("guide")
			detail.close()
			await frames(16)
			var expression=stage.body.rig.expression
			expression.upper[0]=0.6
			expression.lower[0]=0.6
			expression.notify_animated()
			await frames(18)
			expect(gate.passed.is_empty(),"partial hold")
			await frames(74)
		if raw==repeated:
			expect(gate.progress[p.role]==1 and gate.passed.is_empty() and stage.body.wall.x==845,"holding one expression does not complete repeated step")
			var face=stage.body.rig.expression
			face.upper[0]=-0.7
			face.notify_animated()
			await frames(10)
			face.upper[0]=0.6
			face.notify_animated()
			await frames(65)
			expect(gate.progress[p.role]==2 and gate.main.kind=="voice" and p.task_caption().contains("3/3"),"next requirement changes from face to voice")
		if raw!=face_book:
			await shot("speech")
			expect(p.task_caption().contains("让路我来了"),"word prompt")
			stage.activate("talk")
			await frames(18)
			if not detail.visible:push_error("speech unavailable");quit(1);return
			for word in ["让路","我","来","了"]: await tap(word)
			expect(gate.passed.is_empty(),"bubbles alone never unlock")
			for lip in [-1,1,-1]: await pull(lip)
			expect(gate.passed.is_empty(),"incomplete speech never unlocks")
			await pull(1)
			await frames(56)
		expect(gate.passed.has(p.role) and is_inf(stage.body.wall.x),"open "+str([gate.steps[0].asset.name,p.scores,gate.held,gate.passed]))
		p.retry()
		await frames(2)
		expect(p.entry.challenges.gates[id].passed.is_empty() and p.entry.challenges.gates[id].progress[p.role]==0 and stage.body.wall.x==845,"retry closes")
		h.queue_free()
		await frames(5)
	print("Workshop challenge gates: ",count," checks, ",fails," failures")
	quit(int(fails>0))
