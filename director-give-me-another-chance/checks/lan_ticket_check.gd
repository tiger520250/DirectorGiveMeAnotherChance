extends SceneTree
const Stage=preload("res://theatre/theatre.tscn")
var errors:=0
var s
var t
func _initialize(): run.call_deferred()
func wait(n:int):
	for i in n: await process_frame
func check(value:bool,what:String):
	if not value:
		print("FAIL ",what)
		errors+=1
func click(key:String):
	if not t.actions.has(key):
		check(false,"missing "+key)
		return
	var p: Vector2=t.get_global_transform_with_canvas()*t.actions[key].get_center()
	await gesture(p,p)
func gesture(start:Vector2,end:Vector2,touch:=false):
	for down in [true,false]:
		var e:InputEvent=InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
		e.position=start if down else end
		if not touch: e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		root.push_input(e,true)
		await wait(2)
func snap(key:String):
	if OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("ticket_"+key+".png"))
func run():
	s=Stage.instantiate()
	root.add_child(s)
	s.sound.enabled=false
	t=s.room.ticket
	await wait(100)
	s.activate("lan")
	await wait(10)
	check(t.position.y<0,"hanging entrance")
	await wait(63)
	await snap("start")
	var outside:Vector2=s.get_global_transform_with_canvas()*s.MENU.audio.get_center()
	var audio_before:bool=s.sound.enabled
	for local in [Vector2(420,-18),Vector2(120,337)]:
		var inside:Vector2=t.get_global_transform_with_canvas()*local
		await gesture(inside,inside)
	await gesture(outside,outside+Vector2(56,0))
	await gesture(t.get_global_transform_with_canvas()*t.nick.get_rect().get_center(),outside)
	check(t.closing==0 and s.room.panel_open,"paper, title and drags stay open")
	await gesture(outside,outside)
	check(t.closing>0 and s.room.panel_open,"outside click lifts ticket")
	await wait(24)
	check(not s.room.panel_open and s.sound.enabled==audio_before,"no click through to sound")
	s.activate("lan")
	await wait(45)
	t.nick.text="小丑先生"
	await click("host")
	check(s.room.peer!=null and s.room.nick=="小丑先生","open by click")
	if not s.room.peer:
		quit(1)
		return
	await wait(38)
	await snap("single")
	await gesture(outside,outside,true)
	await wait(26)
	check(not s.room.panel_open and s.room.peer!=null,"close keeps host")
	var other=Stage.instantiate()
	root.add_child(other)
	other.hide()
	other.sound.enabled=false
	other.room.nick="红桃皇后"
	other.room.join("127.0.0.1")
	await wait(141)
	check(s.room.admitted and s.room.remote.label=="红桃皇后","roster")
	await snap("menu")
	s.activate("lan")
	await wait(84)
	await snap("duet")
	await click("leave")
	check(t.confirm and s.room.admitted,"confirm before closing room")
	await click("back")
	check(not t.confirm and s.room.admitted,"cancel shutdown")
	await click("leave")
	await click("leave")
	await wait(125)
	check(s.farewell!=null and other.farewell!=null and s.room.remote.rig.visible,"shared bow")
	await wait(322)
	check(not s.room.peer and not other.room.peer,"both left")
	s.queue_free()
	other.queue_free()
	await wait(5)
	print("Ticket UI: ",errors," failures")
	quit(errors)
