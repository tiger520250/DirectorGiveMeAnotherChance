extends Node2D
## 单台剧院最多两位演员。独立轮询 ENet，不替换工程全局 multiplayer。
const Remote = preload("res://lan/remote_actor.gd")
const Ticket = preload("res://lan/ticket.gd")
const ExitCue = preload("res://lan/exit_cue.gd")
var exit_cue: ExitCue

func departing() -> bool:
	return exit_cue!=null and (guest or exit_cue.duet or exit_cue.returned or exit_cue.solo!=null)

func depart(quitting := false, notified := false) -> void:
	if exit_cue:
		exit_cue.request(self,quitting)
		return
	if not admitted:
		leave()
		return
	var together:=guest if notified else not guest
	if not notified: _send(["exit_cue",epoch,together])
	if world: world.clear()
	exit_cue=ExitCue.new()
	exit_cue.begin(self,together,quitting)

const PORT := 28461
const EDITION := "director-7"
const Exchange=preload("res://workshop/runtime/book_exchange.gd")
var exchange: Exchange
var workshop: CanvasLayer
var stage
const Rehearsal = preload("res://lan/rehearsal.gd")
const Ensemble = preload("res://lan/ensemble.gd")
const Dance = preload("res://lan/dance.gd")
var dance: Dance
var coop: Ensemble

func dancing() -> bool: return dance!=null and dance.active()
var world: Rehearsal
var ticket
var peer: ENetMultiplayerPeer
var remote: Remote
var guest := false
var member := 0
var admitted := false
var nick := "白脸演员"
var waiting := 0.0
var entrance := 0.0
var spawn := 935.0
var epoch := 0
var sent := 0.0
var serial := 0
var last_frame := -1
var last_world := -1
var applying := false
var status := ""
var panel_open := false:
	set(value):
		panel_open=value
		if ticket:
			ticket.visible=value
			if not value:
				ticket.nick.release_focus()
				ticket.address.release_focus()
		queue_redraw()
		if stage and value: stage.pointer.reset_selection()

func _ready() -> void:
	stage=get_parent()
	ticket=Ticket.new()
	add_child(ticket)
	ticket.hide()
	z_index=6
	process_priority=10

func locked() -> bool:
	return departing() or panel_open or entrance>0 or (guest and not admitted)

func available() -> bool:
	return not dancing() and exit_cue==null and not stage.farewell and stage._pending=="" and stage.show_run.state=="" and stage._travel==0 and not stage.detail.visible and not stage.intermission

static func local_address(ip: String) -> bool:
	if not ip.is_valid_ip_address() or ip.contains(":"): return false
	return ip.begins_with("10.") or ip.begins_with("192.168.") or ip.begins_with("127.") or (ip.begins_with("172.") and int(ip.get_slice(".",1)) in range(16,32))

func host() -> bool:
	if peer or not available(): return false
	var server := ENetMultiplayerPeer.new()
	if server.create_server(PORT,1)!=OK:
		status="无法开放舞台，请检查端口"
		return false
	peer=server
	peer.peer_disconnected.connect(_lost)
	peer.peer_connected.connect(_incoming)
	status="舞台已开放 · 等待同伴"
	return true

func join(ip: String) -> bool:
	if peer or not available(): return false
	if not local_address(ip):
		status="请输入房主的局域网 IPv4 地址"
		return false
	var client := ENetMultiplayerPeer.new()
	if client.create_client(ip,PORT)!=OK:
		status="无法连接这座舞台"
		return false
	peer=client
	guest=true
	waiting=7.0
	peer.peer_connected.connect(_incoming)
	peer.peer_disconnected.connect(_lost)
	status="正在联系房主…"
	return true

func _incoming(id: int) -> void:
	if not peer: return
	if exit_cue:
		peer.disconnect_peer(id)
		return
	if guest:
		member=1
		_send(["knock",EDITION])
	elif not available() or member or not local_address(peer.get_peer(id).get_remote_address().trim_prefix("::ffff:")):
		peer.disconnect_peer(id)
	else:
		member=id
		waiting=5.0

func _lost(id: int) -> void:
	if id!=member: return
	# 停发必须发生在 poll() 的当前帧，销毁连接则推迟到回调结束。
	member=0
	if not exit_cue: _disconnected.call_deferred(peer)

func _disconnected(connection: ENetMultiplayerPeer) -> void:
	if peer!=connection or not peer or member!=0 and admitted and peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED: return
	if exit_cue: return
	if admitted and not stage.menu:
		depart(false,true)
		return
	if guest:
		var inside := admitted
		leave(inside)
		status="舞台已关闭" if inside else "未能加入，请检查地址和空位"
		if inside: stage.say(status,2.4)
	else:
		_drop_actor()
		status="舞台已开放 · 等待同伴"

func _drop_actor() -> void:
	if exchange:
		exchange._close("对方已离开房间")
		exchange=null
	if workshop:
		workshop.dismiss()
		workshop.queue_free()
		workshop=null
	if dance: dance.clear_play()
	if dancing() and not stage.farewell:
		stage.opener.home_x=stage.opener.HOME
		stage.pointer.cancel()
		stage._pending=""
		stage.wipe=0
		stage._show_menu()
		stage.say("舞伴已离场，双人演出结束。",3)
	dance=null
	if world: world.clear()
	world=null
	coop=null
	if guest: stage.get_node("House").motion.swings.clear()
	if remote: remote.rig.queue_free()
	queue_redraw()
	remote=null
	member=0
	admitted=false
	last_frame=-1
	last_world=-1
	waiting=0
	entrance=0

func leave(back := true) -> void:
	var return_home := guest and admitted and back
	if peer:
		peer.close()
		peer=null
	_drop_actor()
	guest=false
	panel_open=false
	stage.opener.home_x=stage.opener.HOME
	status=""
	if return_home:
		stage.pointer.cancel()
		stage._pending=""
		stage._travel=0
		stage.wipe=0
		stage._show_menu()

func _exit_tree() -> void:
	if peer: peer.close()
	peer=null
	remote=null
	ticket=null
	stage=null

func command(key: String) -> bool:
	if applying: return false
	if exit_cue and key in ["menu","depart","dance_home","exit"]:
		exit_cue.request(self,key=="exit")
		return true
	if admitted and ((key=="menu" and not guest) or (key=="dance_home" and dance.phase=="play")):
		depart()
		return true
	if departing() or (exit_cue and key in ["menu","start","bill","lan"]): return true
	if key.begins_with("story_") and dancing() and dance.solo and dance.phase=="bill":
		dance.clear_play()
		dance=null
		stage.show_run.state="bill"
		stage.opener.home_x=stage.opener.HOME
		return false
	if key.begins_with("script_") and not peer and stage.show_run.state=="bill":
		var which:=key.trim_prefix("script_").to_int()
		if which not in range(Dance.Book.PROGRAMS.size()): return true
		stage.show_run.state=""
		dance=Dance.new(self)
		dance.solo=true
		dance.edition=which
		dance.phase="bill"
		dance._select(which)
		return true
	if (admitted or (dancing() and dance.solo)) and dance.command(key): return true
	if key=="lan":
		if available(): ticket.open()
		return true
	if key=="depart" and guest:
		depart()
		return true
	if not peer: return false
	if guest and key in ["bill","perform","menu","start","restart","leave_bill"]: return true
	if key=="bill" and not admitted: leave(false)
	if admitted and not guest and key=="start":
		world.clear()
		epoch+=1
		_send(["change",epoch,key])
	if admitted and guest and key.begins_with("house:"):
		if key.begins_with("house:piece:"):
			# 本地先反馈，房主回传挂件的统一起摆时间。
			var motion=stage.get_node("House").motion
			var idx:=key.get_slice(":",2).to_int()
			if idx not in range(motion.HANG.size()): return true
			motion.swings[idx]=stage.time
			stage.sound.cue("chime",pow(2.0,motion.NOTES_BY_PIECE[idx]/12.0))
		_send(["tap",key])
		return true
	return false

func _send(message: Array, reliable := true) -> void:
	if not peer or not member or peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED: return
	# A disconnect can invalidate the ENet channels before _lost is polled.
	var connection := peer.get_peer(member)
	if not connection or connection.get_state()!=ENetPacketPeer.STATE_CONNECTED: return
	peer.set_target_peer(member)
	peer.transfer_mode=MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	peer.put_packet(var_to_bytes(message))

func _spot() -> float:
	var x: float=stage.body.rig.position.x
	for dx in [254,-254,370,-370,500,-500]:
		var q: float=x+dx
		if q<stage.body.limit_left+92 or q>stage.body.LIMIT_R-92: continue
		if stage.props.floor_at(q-65)==688 and stage.props.floor_at(q+65)==688 and absf(q-stage.partner.body.rig.position.x)>128: return q
	return 752

func _welcome(menu: bool) -> void:
	stage.pointer.cancel()
	stage.get_node("House").motion.swings.clear()
	stage.opener.home_x=867.0
	if menu:
		stage._show_menu()
		stage.marquee.age=1.5
		entrance=1.65
	else:
		stage._rehearse()
		stage.body.reset_pose(spawn)
		stage._scroll_to(stage._camera_goal(spawn))
		stage._area()
		entrance=1.1
	stage.body.set_physics_process(true)
	panel_open=false

func _arrive(dt: float) -> void:
	entrance=maxf(0,entrance-dt)
	var b=stage.body
	if stage.menu:
		var t:=1.0-entrance/1.65
		b.position=Vector2(690*(1-smoothstep(0,1,t)),-absf(sin(t*PI*6))*13*(1-t))
		for i in 2:
			var stride:=sin(t*TAU*3+i*PI)*(1-t)
			b.feet[i]=Vector2(867+(i*2-1)*55+stride*26,655-maxf(0,stride)*28)
	else:
		var t:=1.0-entrance/1.1
		var y:=minf(t/0.73,1)
		b.position.y=-810*(1-y*y)
		b.drop=sin(clampf((t-0.73)/0.27,0,1)*PI)*54
	if entrance<=0:
		b.position=Vector2(-stage.scroll,0)
		if not stage.menu: stage.sound.cue("thud")

func _snapshot() -> void:
	serial+=1
	var body=stage.body
	var frame := ["frame",epoch,serial,stage.menu,nick,stage.skin_index,Remote.capture(body.rig,body.position+Vector2(stage.scroll,0))]
	if not guest:
		var motion=stage.get_node("House").motion
		frame.append_array([stage.time,stage.wipe,motion.nod_at,motion.cheer_at,motion.fan,stage.subtitle,stage.reveal.count,stage.speech_left,stage.audience_speaking,stage.actor_speaking,motion.swings,motion.response.snapshot()])
	_send(frame,false)
	# 姿态与排练数据分别排序，避免演员、道具、景片一起超过单个数据包的容量。
	if dancing(): dance.snapshot()
	elif not stage.menu:
		_send(["world",epoch,serial,world.capture()],false)
		coop.tick()

func _receive(packet: Variant) -> void:
	if not packet is Array or packet.is_empty(): return
	if exit_cue: return
	if packet[0]=="stage_line":
		if not admitted or not remote or packet.size()!=4 or packet[1]!=epoch or not packet[2] is String or not packet[3] is bool: return
		if packet[2].length()>80 or (packet[3] and not stage.speech_cards.valid(packet[2])): return
		stage.speech_cards.put(remote.rig,packet[2],stage.time)
		return
	if packet[0]=="warmup":
		if admitted and stage.menu and packet.size()==3 and packet[1]==epoch and packet[2] is String:
			stage.sound.cue("actor")
			stage.speech_cards.put(remote.rig,packet[2].left(16),stage.time)
		return
	if dancing() and packet[0] not in ["exit_cue","frame","dance"]: return
	match packet[0]:
		"workshop_live":
			if admitted and workshop and workshop.live: workshop.live.receive(packet)
		"workshop":
			if admitted and exchange and stage.menu: exchange.receive(packet)
		"dance":
			if admitted: dance.receive(packet)
		"exit_cue":
			if admitted and packet.size()==3 and packet[1]==epoch and packet[2] is bool and packet[2]==guest:
				depart(false,true)
		"assist","where","point","paired","unpair","lift","crate_lifted","book","book_closed":
			if admitted: coop.receive(packet)
		"grab", "grant", "release", "push", "handoff", "revoke":
			if admitted: world.message(packet)
		"voice":
			if admitted and not guest and not stage.menu and packet.size()==3 and packet[1]==epoch and packet[2] is String:
				stage.say(packet[2].left(100),3.0,true)
		"knock":
			if guest or admitted: return
			if packet.size()!=2 or packet[1]!=EDITION or not available():
				peer.disconnect_peer(member)
				return
			spawn=867.0 if stage.menu else _spot()
			_send(["welcome",epoch,stage.menu,spawn])
			_admit()
		"welcome":
			if not guest or admitted or packet.size()!=4 or not packet[1] is int or not packet[2] is bool or not packet[3] is float: return
			epoch=packet[1]
			spawn=clampf(packet[3],stage.Training.LEFT,2430)
			_admit()
			_welcome(packet[2])
		"change":
			if not guest or not admitted or packet.size()!=3 or not packet[1] is int or packet[1]<=epoch or packet[2] not in ["menu","start"]: return
			world.clear()
			epoch=packet[1]
			panel_open=false
			stage.pointer.cancel()
			stage.detail.close()
			stage._travel=0
			stage._cargo.clear()
			entrance=0
			stage.body.position=Vector2(-stage.scroll,0)
			applying=true
			stage.activate(packet[2])
			applying=false
		"tap":
			if guest or not admitted or packet.size()!=2 or not packet[1] is String: return
			var key: String=packet[1]
			var idx:=key.get_slice(":",2).to_int()
			if key=="house:director" or (key=="house:fan:"+str(idx) and idx in range(25)) or (key=="house:piece:"+str(idx) and idx in range(stage.get_node("House").motion.pieces.size())):
				stage.activate(key)
		"world":
			if not admitted or stage.menu or packet.size()!=4 or packet[1]!=epoch or not packet[2] is int or packet[2]<=last_world: return
			last_world=packet[2]
			world.receive(packet[3])
		"frame":
			if not admitted or packet.size()!=(19 if guest else 7) or packet[1]!=epoch or not packet[2] is int or packet[2]<=last_frame: return
			if packet[3]!=stage.menu or not packet[4] is String or not packet[5] is int or not packet[6] is PackedFloat32Array: return
			last_frame=packet[2]
			remote.receive(stage,packet[6],packet[5],packet[4].strip_edges().left(12))
			if guest: _house(packet)

func _admit() -> void:
	exchange=Exchange.new(not guest)
	exchange.outgoing.connect(_send)
	workshop=load("res://workshop/ui/network_lobby.gd").new()
	add_child(workshop)
	workshop.bind_room(self)
	waiting=0
	admitted=true
	panel_open=false
	status="双人同台"
	remote=Remote.new(stage)
	world=Rehearsal.new(self)
	coop=Ensemble.new(self)
	dance=Dance.new(self)

func _house(frame: Array) -> void:
	for i in [7,8,9,10,11,13,14]:
		if typeof(frame[i]) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(frame[i]): return
	if not frame[12] is String or not frame[15] is bool or not frame[16] is bool: return
	stage.time=frame[7]
	if stage._pending!="" and frame[8]>0 and frame[8]<1: stage.wipe=maxf(stage.wipe,frame[8])
	var motion=stage.get_node("House").motion
	motion.response.receive(frame[18])
	motion.nod_at=frame[9]
	motion.cheer_at=frame[10]
	motion.fan=int(frame[11])
	if frame[17] is Dictionary:
		for i in motion.HANG.size():
			var at=frame[17].get(i)
			if at is float and is_finite(at) and at<=stage.time and stage.time-at<4.0:
				if at>motion.swings.get(i,-20.0): motion.swings[i]=at
	if dancing(): return
	if stage.subtitle!=frame[12]: stage.say(frame[12].left(160),maxf(0,frame[14]))
	stage.reveal.count=clampi(int(frame[13]),0,stage.subtitle.length())
	stage.audience_speaking=frame[15]
	stage.actor_speaking=frame[16]

# 谢幕期间普通操偶输入锁住，只响应退场及系统返回。
func _input(event: InputEvent) -> void:
	if not exit_cue or not exit_cue.can_leave(stage): return
	if not event.is_action_pressed("ui_cancel"):
		if not (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)): return
		if not event.pressed or not ExitCue.BUTTON.has_point(stage.get_global_transform_with_canvas().affine_inverse()*event.position): return
	get_viewport().set_input_as_handled()
	exit_cue.request(self)

func _process(dt: float) -> void:
	if exit_cue:
		if peer and peer.get_connection_status()!=MultiplayerPeer.CONNECTION_DISCONNECTED:
			peer.poll()
			for i in mini(64,peer.get_available_packet_count()):
				var sender:=peer.get_packet_peer()
				var data:=peer.get_packet()
				if sender==member and exit_cue.duet and data.size()<128:
					var packet=bytes_to_var(data)
					if not packet is Array or packet!=["curtain_skip",epoch]: continue
					exit_cue.shorten(not guest)
		exit_cue.advance(self,dt)
		queue_redraw()
		return
	if not peer:
		if dancing() and dance.solo: dance.advance(dt)
		return
	queue_redraw()
	peer.poll()
	if admitted and member==0: return
	if peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED:
		_disconnected(peer)
		return
	for i in mini(64,peer.get_available_packet_count()):
		var sender:=peer.get_packet_peer()
		var data:=peer.get_packet()
		if sender==member and data.size()<=4096: _receive(bytes_to_var(data))
	if waiting>0:
		waiting-=dt
		if waiting<=0:
			if not guest and member: peer.disconnect_peer(member)
			_disconnected(peer)
	if not admitted or exit_cue: return
	if exchange: exchange.advance(dt)
	if workshop and workshop.active: return
	if entrance>0: _arrive(dt)
	remote.advance(stage,dt)
	if dancing(): dance.advance(dt)
	elif guest and not stage.menu: world.advance(dt)
	sent-=dt
	if sent<=0:
		sent=maxf(0.0,sent+0.04)
		_snapshot()
	queue_redraw()

func attendance() -> String:
	if guest and not admitted: return "连接中"
	return "同台 2/2" if admitted else "开放 1/2"

func _short_name(who: String) -> String:
	return who if who.length()<=6 else who.left(5)+"…"

func _draw() -> void:
	if not stage or exit_cue or dancing(): return
	if panel_open:
		var alpha:=smoothstep(0,0.35,float(ticket.age))*(1.0-smoothstep(0,0.32,float(ticket.closing)))
		draw_rect(Rect2(-800,-600,3200,2100),Color(0.05,0.05,0.10,alpha*0.71))
		for x in [110,730]:
			var knot: Vector2=ticket.transform*Vector2(x,-8)
			var top:=Vector2(x+380,-900)
			draw_line(top,knot,Ticket.INK,10,true)
			draw_line(top,knot,Ticket.GOLD,4,true)
		return
	if not peer or stage.detail.visible or stage._pending!="" or stage.show_run.state!="" or stage.farewell: return
	var base:=Vector2(244,49) if stage.menu else Vector2(1070,126)
	var banner:=Rect2(base,Vector2(448,48))
	draw_rect(banner.grow(4),Ticket.INK,true,-1,true)
	draw_rect(banner,Ticket.TEAL,true,-1,true)
	draw_circle(base+Vector2(19,24),6+sin(stage.time*4),Ticket.MINT if admitted else Ticket.GOLD,true,-1,true)
	var other: String=remote.label if remote else ""
	if other.is_empty(): other="入场中" if admitted else "等待入场"
	var names: String="房主  %s     ·     来客  %s" % [_short_name(other if guest else nick),_short_name(nick if guest else other)]
	draw_string(stage.hud.heavy,base+Vector2(30,32),names,HORIZONTAL_ALIGNMENT_CENTER,408,20,Ticket.PAPER)
	if not remote or not remote.rig.visible or remote.age>4: return
	var p:=remote.rig.position+Vector2(0,-285)
	p.y=clampf(p.y,150,634)
	draw_string(stage.hud.heavy,p-Vector2(114,0),_short_name(remote.label),HORIZONTAL_ALIGNMENT_CENTER,228,23,Color("ffde82"))
