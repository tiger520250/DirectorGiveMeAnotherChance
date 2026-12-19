extends RefCounted
## 自由排练的道具动作。行走和关节求解沿用搭档控制器，持有权只在接触时转移。
const Body = preload("res://theatre/body.gd")
const Prop = preload("res://props/prop.gd")
const Room = preload("res://props/prop_room.gd")
const LEFT := Body.LIMIT_L + 55.0
const RIGHT := Body.LIMIT_R - 32.0
var npc
var room: Room
var actor: Body
var player: Body
var seat: Prop
var cup: Prop
var letter: Prop
var task := ""
var phase := ""
var age := 0.0
var cooldown := 0.0
var seat_first := true
var side := 0
var receiver := -1
var source := Vector2.ZERO
var goal := 0.0
var previous_room := false
var reach := Vector2.ZERO
var tilt := 0.0
var gaze := Vector2.ZERO
var dip := 0.0


func _init(controller, props: Room) -> void:
	npc = controller
	room = props
	actor = npc.body
	player = npc.player
	seat = room.get_node("Chair")
	cup = room.get_node("Cup")
	letter = room.get_node("Letter")


func floor_for_actor(x: float, bottom: float) -> float:
	if seat.occupied and seat.supports(x) and bottom<=seat.top()+1.5: return seat.top()
	return room.base_height(x)


func reset() -> void:
	stop()
	previous_room = false
	seat_first = true
	cooldown = 0


func stop() -> void:
	room.guest_release(cup,actor)
	room.guest_release(letter,actor)
	seat.occupied = false
	task = ""
	phase = ""
	cooldown = 4.0
	if not actor.fallen: npc._start("rest",1.2)


func _phase(next: String) -> void:
	phase = next
	age = 0
	npc._start("walk" if next=="walk" else task,4.0)


func _walk(kind: String, x: float) -> void:
	task = kind
	goal = clampf(x,LEFT,RIGHT)
	npc.target_x = goal
	_phase("walk")


func button_text() -> String:
	if (npc.take.book and npc.stage.show_run.state!="scene") or actor.fallen or player.fallen: return ""
	if task=="receive": return "取消递信"
	if letter.guest_hand>=0: return "接回信" if task!="return" else "取消接回"
	if cup.guest_hand<0 and letter.lifted() and letter.grips[0]<2: return "递给她"
	return ""


func exchange() -> void:
	if button_text().is_empty(): return
	if task=="receive":
		stop()
		return
	if letter.guest_hand>=0:
		if task=="return":
			task = "hold"
			_phase("hold")
			return
		receiver = -1
		for i in 2:
			if player.pinned[i] or player.carrying[i]: continue
			if receiver<0 or player.controls[i].distance_to(letter.position)<player.controls[receiver].distance_to(letter.position): receiver = i
		if receiver<0:
			npc.stage.say("先腾出一只手接信。",2.5)
			return
		_walk("return",player.controls[receiver].x)
		return
	seat.occupied = false
	_walk("receive",letter.position.x)


func _free(item: Prop) -> bool:
	if not room.available(item): return false
	for i in 2:
		if item.touches(player.controls[i],22): return false
	return true


func _choose() -> void:
	var px := player.rig.position.x
	for j in 2:
		var sitting := seat_first
		seat_first = not seat_first
		if sitting:
			if not _free(seat) or absf(px-seat.position.x)<165 or not seat.supports(seat.position.x): continue
			if seat.position.x<LEFT or seat.position.x>RIGHT: continue
			if absf(seat.position.y + seat.extent().y - Body.level(seat.position.x))>4: continue
			source = seat.position
			_walk("sit",source.x)
			return
		if not _free(cup) or cup.position.y>530 or cup.position.y<260: continue
		source = cup.position
		var approach := -1 if px>source.x else 1
		var x := source.x + approach*111
		if x<LEFT or x>RIGHT or absf(px-x)<155: continue
		side = 0 if approach>0 else 1
		_walk("drink",x)
		return
	cooldown = 3


func _reach(point: Vector2) -> void:
	var shoulder := actor.to_local(actor.arms[side].global_position)
	reach = (point-shoulder).rotated(-actor.chest.rotation).limit_length(178)
	gaze = actor.controls[Body.HEAD].direction_to(point)
	tilt = signf(point.x-actor.rig.position.x)*0.12


func _carry(item: Prop, center: Vector2, angle: float) -> void:
	var grip := item.anchor.origin.rotated(angle-item.anchor.get_rotation())
	item.anchor = Transform2D(angle,grip)
	_reach(center-grip)


func _sit() -> void:
	if not seat.supports(actor.rig.position.x) or source.distance_to(seat.position)>3:
		stop()
		return
	seat.occupied = true
	dip = (seat.top()-Body.HIP_DEPTH-461+2)*smoothstep(0,0.5,age)*(1-smoothstep(3.25,3.9,age))
	tilt = 0.1*sin(age*2)
	gaze = actor.controls[Body.HEAD].direction_to(player.controls[Body.HEAD])
	if age>4.25: stop()


func _drink() -> void:
	if cup.guest_hand<0:
		if not _free(cup) or source.distance_to(cup.position)>4 or age>2:
			stop()
			return
		dip = maxf(0,source.y-462)
		_reach(source+Vector2((2*side-1)*27,0))
		if age>0.42 and room.guest_take(cup,actor,side): _phase("sip")
		return
	var s := 2*side-1
	var raise := smoothstep(0.05,1.16,age)*(1-smoothstep(2.38,3.5,age))
	var tip := smoothstep(1.07,1.63,age)*(1-smoothstep(2,2.45,age))
	dip = maxf(0,source.y-462)*(1-raise)
	var mouth := actor.controls[Body.HEAD]+Vector2(s*43,57)
	var point := source.lerp(mouth,raise)
	point.y -= 12+sin(raise*PI)*32
	_carry(cup,point,-s*tip*0.86)
	tilt = -s*tip*0.19
	if age>3.95: stop()


func _letter() -> void:
	if task=="hold":
		_carry(letter,actor.rig.position+Vector2((2*side-1)*95,-86),0.10*sin(age*1.4))
		return
	var taking := task=="receive"
	var point := letter.position if taking else player.controls[receiver]
	var dir := signf(point.x-actor.rig.position.x)
	if taking: side = 1 if dir>0 else 0
	dip = clampf(point.y-451,0,123)
	if taking:
		_reach(point-Vector2(dir*33,0))
		if age>0.35 and room.guest_take(letter,actor,side,true):
			task = "hold"
			_phase("hold")
			if not npc.take.book: npc.stage.say("她接住了信。腾出一只手就能接回来。",2.6)
			return
	else:
		_carry(letter,point,0)
		if age>0.35 and room.return_letter(actor,receiver):
			stop()
			return
	if age>2.5:
		npc.stage.say("把手伸到她面前，再试一次。",2.5)
		if taking: stop()
		else:
			task = "hold"
			_phase("hold")


func tick(dt: float) -> bool:
	if npc.take.book:
		if task not in ["receive","hold"]: return false
		if task=="hold":
			age += dt
			dip = 0
			_letter()
			return false
	cooldown -= dt
	if previous_room!=room.room:
		previous_room = room.room
		cooldown = 0
		if task in ["sit","drink"] and cup.guest_hand<0: stop()
	if not room.room and task.is_empty() and actor.rig.position.x>1300 and npc.action!="dust":
		_walk("home",npc.HOME)
	if task.is_empty() and room.room and cooldown<=0 and npc.action not in ["dust","highfive","clap","concern"]:
		_choose()
	if task.is_empty(): return false
	age += dt
	dip = 0
	tilt = 0
	gaze = Vector2.ZERO
	if task=="receive" and (not letter.lifted() or letter.grips[0]>=2 or player.fallen or (npc.stage.detail.visible and npc.stage.show_run.live())):
		stop()
		return false
	if task=="return" and (player.fallen or player.carrying[receiver] or player.pinned[receiver]):
		task = "hold"
		_phase("hold")
	if phase=="walk":
		if task=="sit" and (not _free(seat) or source.distance_to(seat.position)>4 or absf(player.rig.position.x-source.x)<156): stop()
		if task=="drink" and (not _free(cup) or source.distance_to(cup.position)>4): stop()
		if task in ["receive","return"]:
			var point := letter.position if task=="receive" else player.controls[receiver]
			var dir := 1 if point.x>=player.rig.position.x else -1
			goal = clampf(point.x+dir*117,LEFT,RIGHT)
			if task=="return":
				goal = clampf(point.x-(2*side-1)*117,LEFT,RIGHT)
				_carry(letter,actor.rig.position+Vector2((2*side-1)*96,-88),0)
		npc.target_x = goal
		if age>35:
			if task=="return":
				task = "hold"
				_phase("hold")
				return true
			stop()
			return false
		if npc._swing<0 and absf(actor.feet[0].x-goal+55)<3 and absf(actor.feet[1].x-goal-55)<3:
			if task=="home": stop()
			else:
				reach = actor.hands[side]
				_phase("reach")
		return not task.is_empty()
	if task=="sit": _sit()
	elif task=="drink": _drink()
	elif not task.is_empty(): _letter()
	return not task.is_empty()
