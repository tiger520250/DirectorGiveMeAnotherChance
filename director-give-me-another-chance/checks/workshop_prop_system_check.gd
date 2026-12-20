extends SceneTree
const Physics = preload("res://props/runtime/prop_physics.gd")
const Prop = preload("res://props/prop.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Opening = preload("res://workshop/core/opening.gd")
const Package = preload("res://workshop/core/package.gd")
const House = preload("res://workshop/runtime/playhouse.tscn")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func frames(count: int) -> void:
	for i in count: await physics_frame

func check_step(body) -> void:
	var cup = Opening.Registry.create(Opening.default_item("Cup","step",554))
	var cups: Array[Prop] = [cup]
	cup.velocity = Vector2(-120,0)
	Physics.fall(cup,1.0/60,body,cups,false)
	check(cup.position.x < 553 and is_equal_approx(cup.position.y+cup.extent().y,656.0),"滑上台阶当帧按新位置落地")
	cup.free()

func run() -> void:
	var book := Schema.blank("开拍")
	var actor: String = book.roles[0].id
	var part: Dictionary = book.acts[0]
	var poster := Opening.default_item("Poster","poster",425)
	var flower := Opening.default_item("Bouquet","flower",700)
	var slate := Opening.default_item("Slate","board",840)
	var first := Opening.default_item("Letter","first",310)
	var second := Opening.default_item("Letter","second",1100)
	flower.owner = actor
	slate.owner = actor
	slate.hand = 1
	part.opening.props = [poster,flower,slate,first,second]
	var cue: Dictionary = part.events[0]
	cue.routes = [Schema.route({"kind":"detail","ref":"board","role":actor,"value":"completed"},"@end")]
	poster.owner = actor
	check(not Opening.issues(part.opening).is_empty(),"装饰不能被握持")
	poster.owner = ""
	var packed := Package.pack_book(book)
	if not packed.error.is_empty():
		push_error(packed.error)
		quit(1)
		return
	var decoded := Package.unpack_book(packed.bytes)
	check(decoded.error.is_empty(),"三类道具可随作品包往返")
	cue.routes[0].when.game="打节拍"
	var variant := Package.pack_book(book)
	check(variant.error=="" and Package.unpack_book(variant.bytes).book.acts[0].events[0].routes[0].when.game=="打节拍","分支保留道具玩法")
	cue.routes[0].when.game="锁红轮"
	check(Package.pack_book(book).error!="","不能给场记板套用红轮特写")
	cue.routes[0].when.erase("game")
	var house = House.instantiate()
	root.add_child(house)
	var problem: String = house.launch(decoded.book,true,"","",{"audio_enabled":false})
	if problem!="":
		push_error(problem)
		quit(1)
		return
	await frames(20)
	var play = house.play
	var stage = house.stage
	var props = stage.props
	check_step(stage.body)
	check(play.prop_manager.decorations.has("poster") and not play.items.has("poster") and props.items.size()==4,"装饰与物理隔离")
	check(props.bindings.get(0)==play.items.flower and props.bindings.get(1)==play.items.board,"双手分别拿花和场记板")
	check(play.items.first.definition==play.items.second.definition,"同类道具复用定义")
	play.items.first.tear = 0.75
	play.items.second.pull = 0.25
	check(play.items.second.tear==0 and play.items.first.pull==0,"两封信进度独立")
	var old_board = play.items.board
	stage.activate("inspect_"+str(old_board.name))
	await frames(24)
	check(stage.detail.visible,"手持场记板可打开特写")
	props.drop(old_board)
	check(not stage.detail.visible and not play.runner.finished,"脱手关闭特写并保持剧情")
	play.retry()
	await frames(18)
	check(not is_instance_valid(old_board) and play.items.first.tear==0 and play.items.second.pull==0,"重试恢复入幕状态")
	check(play.items.size()==4 and play.prop_manager.decorations.size()==1,"重试不会堆积实例")
	stage.activate("inspect_"+str(play.items.board.name))
	await frames(25)
	var detail = stage.detail
	var view = detail.view
	if not view:
		push_error("打板入口不可用")
		quit(1)
		return
	var point: Vector2 = view.handle()+view.position
	detail.press(1,point)
	detail.release(1,point+Vector2.DOWN*245,true)
	check(detail.visible and not view.complete(),"触控取消不会完成打板")
	detail.press(1,point)
	detail.move(1,point+Vector2.DOWN*245)
	detail.release(1,point+Vector2.DOWN*245,false)
	await frames(8)
	check(not detail.visible and play.runner.finished and play.runner.result=="end","打板完成分支")
	house.leave()
	await frames(10)
	var duet: Dictionary = Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	var board := Opening.default_item("Slate","cue_board",1110)
	board.owner = "right"
	duet.acts[0].opening.props = [board]
	duet.acts[0].events[0].routes[0].when = {"kind":"detail","ref":"cue_board","role":"right","value":"completed"}
	house = House.instantiate()
	root.add_child(house)
	problem = house.launch(duet,true,"","",{"role":"left","audio_enabled":false})
	check(problem.is_empty(),"替演入场")
	await frames(90)
	check(house.play.runner.event_id=="thanks","替演通过同一套手势打板")
	house.leave()
	await frames(8)
	print("Workshop prop system: ",failures," failures")
	quit(1 if failures else 0)
