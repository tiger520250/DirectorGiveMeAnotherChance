extends SceneTree
const Stage = preload("res://theatre/theatre.tscn")
const Read = preload("res://props/letter_view.gd")
var stage
var detail
var pointer
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		print("FAIL ",label)

func wait(n := 3) -> void:
	for j in n: await physics_frame

func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("talk-"+key+".png"))==OK,key)

func click(p: Vector2) -> void:
	var world: Vector2 = p-stage.body.position
	pointer.press(-1,world)
	pointer.release(-1,world)

func bubble(w: String) -> void:
	var i: int = detail.view.bubbles.find(w)
	check(i>=0,"offered "+w)
	if i>=0: click(detail.view.position+detail.view.center(i))

func enter() -> void:
	click(stage.buttons()["talk"].get_center())
	await wait(12)
	check(detail.visible and stage.stage_rate==0.4,"mouth open")

func _run() -> void:
	stage = Stage.instantiate()
	root.add_child(stage)
	stage._rehearse()
	pointer = stage.pointer
	detail = stage.detail
	await wait(10)
	await shot("entry")
	await enter()
	var v = detail.view
	await shot("blur")
	bubble("他")
	check(v.line.words.is_empty(),"no guess through blur")
	var upper: Vector2 = v.position+Vector2(0,-23)
	pointer.press(2,upper)
	pointer.move(2,upper-Vector2(0,77))
	check(v.last=="呜" and stage.subtitle=="呜……" and v.line.spoken==0,"wordless caption")
	pointer.release(2,upper-Vector2(0,77))
	click(detail.BACK.get_center())
	var letter = stage.props.get_node("Letter")
	letter.tear=1
	letter.pull=1
	letter.unfold=1
	var reader := Read.new()
	stage.add_child(reader)
	reader.hide()
	reader.bind(letter,stage)
	reader.move_eye(reader.cell(1,0))
	reader.move_eye(reader.cell(1,4))
	await enter()
	v = detail.view
	bubble("他")
	await wait(14)
	await shot("part")
	check(v.line.known.has("活着") and not v.line.known.has("不会"),"first row only")
	bubble("不会")
	check(v.line.words.size()==1,"blocked unread")
	bubble("还")
	bubble("活着")
	check("".join(v.line.words)=="他还活着","alternate path")
	click(v.position+v.BACKSPACE.get_center())
	check(v.line.words.size()==2,"undo word")
	click(detail.BACK.get_center())
	for i in range(1,5):
		reader.move_eye(reader.cell(i,0))
		reader.move_eye(reader.cell(i,letter.lines[i-1].length()-1))
	reader.queue_free()
	stage.body.rig.expression.jaw=0.3
	await enter()
	v = detail.view
	for options in v.line.branches.values():
		for w in options:
			check(v.line.known.has(w),"readable word "+w)
	bubble("他")
	await wait(12)
	await shot("all")
	for w in ["不会","回来","了"]: bubble(w)
	check(v.line.words.size()==4 and v.line.spoken==0,"compose in silence")
	var lower: Vector2 = v.position+Vector2(0,56)
	pointer.press(3,lower)
	pointer.move(4,lower+Vector2(0,95))
	pointer.move(3,lower+Vector2(0,14))
	check(v.line.spoken==0,"ignore second touch and tremor")
	pointer.move(3,lower+Vector2(0,76))
	pointer.release(3,lower+Vector2(0,76))
	check(v.line.spoken==0,"wrong lip cannot speak")
	for i in 4:
		var mouth: Vector2 = upper if i%2==0 else lower
		var pull: Vector2 = mouth+Vector2(0,-76 if i%2==0 else 76)
		pointer.press(3,mouth)
		pointer.move(3,pull)
		pointer.move(3,mouth)
		pointer.move(3,pull)
		check(v.line.spoken==i+1,"one word per pull")
		await wait(10)
		check(v.gap==0,"lip springs back while held")
		pointer.release(3,pull)
		if i==1: await shot("say")
	await wait(12)
	check(not detail.visible,"automatic return")
	check(stage.actor_speaking and stage.subtitle=="他不会回来了","spoken subtitle")
	check(is_equal_approx(stage.body.rig.expression.jaw,0.3),"restore expression")
	await enter()
	v = detail.view
	bubble("我")
	check(v.line.words.size()==1 and v.line.spoken==0,"new sentence")
	pointer.press(-1,upper)
	pointer.move(-1,upper-Vector2(0,66))
	check(v.last=="我","upper lip")
	stage.body._collapse(1)
	await wait()
	check(not detail.visible and stage.stage_rate==1.0,"fall closes view")
	print("Speech check: ",errors," failures")
	quit(errors)
