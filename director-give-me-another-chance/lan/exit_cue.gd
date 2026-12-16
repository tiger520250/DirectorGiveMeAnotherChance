extends RefCounted
## 各自播放同一条舞台指令。断线不阻塞动画；退出窗口只影响发起关闭的本机。
const Remote = preload("res://lan/remote_actor.gd")
const Farewell = preload("res://theatre/farewell.gd")
const Bow = preload("res://theatre/curtain_call.gd")
const BUTTON := Rect2(44,44,172,68)
var duet := false
var quit_local := false
var elapsed := 0.0
var returned := false
var start := Vector2.ZERO
var visibility := {}
var costume := 0
var solo:Bow
var scripted:=false
var skip:=false
var flight:=-1.0
var solo_close:=-1.0
var drop_back:=false

func begin(room, together: bool, quitting: bool) -> void:
	duet=together
	quit_local=quitting
	var stage=room.stage
	room.panel_open=false
	room.entrance=0
	var staying:bool=not duet and not room.guest
	if staying and stage.menu:
		start=room.remote.origin
		return
	scripted=room.dancing()
	stage.pointer.cancel()
	stage.detail.close()
	stage._travel=0
	stage._cargo.clear()
	stage._pending=""
	stage.wipe=0
	stage.props.drop_all()
	if scripted and room.dance.race:
		var r=room.dance.race
		r.watching=false
		stage._scroll_to(stage.body.rig.position.x-r.RUNNER_X)
		r.view.refresh()
	stage.body.set_physics_process(false)
	start=stage.body.position
	if duet:
		costume=maxi(stage.SKINS.find(room.remote.rig.skin),0)
		stage._exit_show(true)
	elif staying:
		var other=room.remote
		if not room.member: room.admitted=false
		start=other.origin
		# 两人在不同分区时，仍让观众看见离场的演员。
		start.x=clampf(start.x-stage.scroll,300,1300)+stage.scroll
		other.rig.show()
		solo=Bow.new(stage,true)
		stage.say(room._short_name(other.label)+"离开了舞台，本场提前谢幕。",5.8)
		stage.sound.cue("bow")
	else:
		stage.sound.cue("paper")

func prepare(stage) -> void:
	if stage.room.dance:
		stage.room.dance.phase=""
		stage.room.dance.clear_play()
	stage._show_menu()
	for node in stage.get_children():
		if node is CanvasItem and node!=stage.farewell:
			visibility[node]=node.visible

func can_leave(stage) -> bool:
	if returned or skip or solo_close>=0 or (flight>=0 and stage.room.guest): return false
	return solo!=null or (duet and stage.farewell and stage.farewell.bow and stage.farewell.elapsed<Farewell.LAST_CLOSE)

func request(room, quitting:=false) -> void:
	quit_local=quit_local or quitting
	if not can_leave(room.stage): return
	if duet: room._send(["curtain_skip",room.epoch])
	shorten(room.guest)

func shorten(guest_leaves:bool) -> void:
	if returned: return
	if duet and guest_leaves:
		if flight<0: flight=0
	else: skip=true

static func lift(t:float) -> Vector2:
	t=clampf(t/0.94,0,1)
	return Vector2(17*sin(t*PI)*sin(t*9),28*sin(PI*minf(t*3,1))-1040*pow(maxf(0,(t-0.19)/0.81),2))

func _joint(room,dt:float) -> void:
	var stage=room.stage
	var cue=stage.farewell
	if not cue or not cue.bow: return
	if flight>=0: flight+=dt
	var side:=1 if room.guest else -1
	var offset:=lift(flight)
	stage.body.position=Vector2(side*156,0)+(offset if room.guest else Vector2.ZERO)
	if room.remote:
		var other=room.remote
		var mark:=Vector2(-side*156,0)+(Vector2.ZERO if room.guest else offset)
		other.receive(stage,Remote.capture(stage.body.rig,mark),costume,other.label)
		other.advance(stage,1.0)
		other.rig.modulate=stage.body.modulate
	if skip or (room.guest and flight>=0.94): cue.elapsed=maxf(cue.elapsed,Farewell.LAST_CLOSE)
	if cue.elapsed<Farewell.END: return
	for node in visibility:
		if is_instance_valid(node): node.visible=visibility[node]
	visibility.clear()
	stage.get_node("House/FrontRow").modulate=Color.WHITE
	stage.hud.self_modulate=Color.WHITE
	cue.queue_free()
	stage.farewell=null
	stage.pointer.set_process_input(true)
	drop_back=room.guest and flight>=0
	_home(room)

func _stay(room,dt:float) -> void:
	var stage=room.stage
	if room.remote: room.remote.rig.position=start-Vector2(stage.scroll,0)+lift(elapsed)
	if solo: solo.advance(stage,dt)
	if elapsed<0.94: return
	if room.member:
		room.peer.disconnect_peer(room.member)
		room.member=0
	if not scripted and room.remote: room._drop_actor()
	if solo and not skip and solo.players[0].time<2.8: return
	if scripted or skip:
		# 布景完全遮住后再释放赛道和长镜头，避免谢幕末尾闪回空排练室。
		if solo_close<0:
			solo_close=0
			stage.sound.cue("curtain")
		solo_close+=dt
		stage.wipe=minf(0.5,solo_close/0.74)
		if stage.wipe>=0.5: _home(room)
		return
	if solo: stage.body.set_physics_process(true)
	room.exit_cue=null
	if quit_local: stage.get_tree().quit()

func advance(room,dt: float) -> void:
	var stage=room.stage
	var actor=stage.body
	dt=minf(dt,0.1)
	elapsed+=dt
	if not returned:
		if duet: _joint(room,dt)
		elif not room.guest: _stay(room,dt)
		else:
			actor.position=start+lift(elapsed)
			if elapsed>=0.87 and elapsed-dt<0.87: stage.sound.cue("curtain")
			if elapsed>=0.87:
				stage.wipe=0.5*smoothstep(0.87,1.38,elapsed)
				stage.get_node("House").refresh()
			if elapsed>=1.38:
				drop_back=true
				_home(room)
		return
	if drop_back:
		var t:=clampf((elapsed-0.34)/0.66,0,1)
		var bounce:=maxf(0,elapsed-1.0)
		actor.position.y=-855*(1-t*t)-absf(sin(14*bounce))*63*exp(-6*bounce)
		if elapsed>=1.0 and elapsed-dt<1.0: stage.sound.cue("thud")
	if elapsed>=(1.52 if drop_back else 0.8):
		actor.position=Vector2.ZERO
		actor.set_physics_process(true)
		room.exit_cue=null
		if quit_local: stage.get_tree().quit()

func _home(room) -> void:
	var stage=room.stage
	returned=true
	elapsed=0
	if room.dance: room.dance.phase=""
	room.leave(false)
	stage._pending=""
	stage.wipe=0
	stage._show_menu()
	stage.marquee.age=0
	stage.body.position=Vector2(0,-855) if drop_back else Vector2.ZERO
	stage.get_node("House").pull(1.0,false)
