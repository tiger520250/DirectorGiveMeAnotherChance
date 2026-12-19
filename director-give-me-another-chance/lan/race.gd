extends RefCounted
## 比赛只借用同台的选角、幕布和连接。关卡判定在本人端，房主签收过关与冲线并统一结算。
const Course=preload("res://plays/obstacle_course.gd")
const Session=preload("res://actions/session.gd")
const View=preload("res://theatre/race_stage.gd")
const Personal=preload("res://lan/personal_world.gd")
var worlds:=Personal.new()
var course:=Course.new()
const RUNNER_X:=620.0
var room
var stage
var view
var me:int
var steps:=[0,0]
var positions:=[Course.START,Course.START]
var best:=[Course.START,Course.START]
var times:=[-1.0,-1.0]
var winner:=-1
var countdown:=Course.COUNT_IN
var watching:=false
var finished:=false
var hold:=0.0
var score:=0
var hint:=""
var spoken:=false
var solo:=false
var chatter:=["",""]
var chatter_time:=[0.0,0.0]
var next_scroll:=0.0
var previous_x:=Course.START
var track
var last_notice:=""
var notice_left:=0.0
var next_gate:Dictionary:
	get: return gate(me)
var perspective:int:
	get: return 1-me if watching else me
var time_left:float:
	get: return room.dance.remaining

func gate(role:int) -> Dictionary:
	return course.gates[steps[role]] if steps[role]<course.gates.size() else {}

func begin(session,layout:Course=null) -> void:
	if layout!=null: course=layout
	positions.fill(course.start_x)
	best.fill(course.start_x)
	previous_x=course.start_x
	countdown=course.count_in
	room=session
	stage=room.stage
	me=room.dance.me
	solo=room.dance.solo
	room.dance.remaining=course.seconds
	stage.body.extension_left=course.start_x-RUNNER_X
	stage.body.extension_right=course.finish_x-800
	stage._scroll_to(stage.body.extension_left)
	stage.body.foot_barrier=_limit
	_barrier()
	stage.body.reset_pose(course.start_x)
	stage.props.private_stage=true
	stage.props.set_cast_props(PackedStringArray(course.items.keys()))
	stage.props.show()
	for item in stage.props.items:
		item.position=course.items[str(item.name)]
		worlds.register_prop(item)
	for g in course.gates: worlds.register_gate(g.id)
	track=stage.Run.Track.new(0)
	view=View.new()
	stage.add_child(view)
	stage.move_child(view,stage.props.get_index())
	view.build(self)
	stage.sound.music("score_b")

func stop() -> void:
	stage.pointer.cancel()
	stage.detail.close()
	stage.props.drop_all()
	stage.props.private_stage=false
	stage.props.show()
	stage.body.extension_left=0
	stage.body.extension_right=stage.Body.Motion.EXTENSION
	stage.body.foot_barrier=Callable()
	stage.body.wall.set_gate(INF)
	stage.body.set_physics_process(true)
	if is_instance_valid(view):
		view.dispose()
		view.queue_free()
	view=null

func playing() -> bool:
	return countdown<=0 and not finished and time_left>0 and room.dance.phase=="play"

func near() -> bool:
	return not next_gate.is_empty() and stage.body.rig.position.x>=next_gate.x-355

func goal(kind:String) -> String:
	if not near() or next_gate.get("kind")!=kind: return ""
	return next_gate.rule.title if kind=="face" else next_gate.goal

func door_point() -> Vector2:
	return Vector2(next_gate.get("x",stage.scroll+800)-stage.scroll,462)

func ready_hand() -> bool:
	for i in 2:
		if not stage.body.carrying[i] and (stage.body.controls[i]+stage.body.position).distance_to(door_point())<62: return true
	return false

func buttons(b:Dictionary) -> void:
	if finished and not solo:
		b.spectate=Rect2(1336,44,216,66)
		return
	if not finished: stage.add_performer_buttons(b)
	if not playing(): return
	if near() and next_gate.kind=="door" and ready_hand() and track.step<2:
		b.enter=Rect2(door_point()-Vector2(52,52),Vector2(104,104))
	var slot:=0
	for item in stage.props.items:
		if item.grips.is_empty(): continue
		b["drop_"+str(item.name)]=Rect2(1340,44+76*slot,205,66)
		slot+=1
	stage.Nearby.layout(stage,b)

func command(key:String) -> bool:
	if key=="spectate" and finished and not solo:
		watching=not watching
		stage.sound.cue("paper")
		return true
	if key in ["face","talk"] and not finished: return false
	if not playing(): return true
	if key=="enter":
		if near() and next_gate.kind=="door" and ready_hand() and track.step<2:
			stage.detail.open_entry(stage.get_node("Door"))
		return true
	return not stage.buttons().has(key)

func voice(text:String) -> void:
	if not playing() and countdown<=0: return
	chatter[me]=text.left(12)
	chatter_time[me]=2.6
	if not solo: room._send(["dance",room.epoch,"race_say",chatter[me]])
	if not playing() or not near() or next_gate.kind!="voice": return
	spoken=text==goal("voice").replace(" ","")
	if not spoken:
		last_notice="口令不对，再说一次"
		notice_left=1.6

func _barrier() -> void:
	var w=stage.body.wall
	if next_gate.is_empty(): w.set_gate(INF)
	elif next_gate.kind=="crawl":
		var size:=Course.beam_size(next_gate)
		var half:=size.x*0.5+6
		w.set_beam(next_gate.x-half,next_gate.x+half,size.y)
	else:
		w.set_gate(next_gate.x+(stage.get_node("Door").CENTER_OFFSET if next_gate.kind=="door" else 0.0))

func _wall() -> float:
	# 梁下的横向限制只来自实体碰撞，换手、伸脚或离开梁底都不依赖任务进度。
	if next_gate.is_empty() or next_gate.kind=="crawl": return course.finish_x+130
	return next_gate.x-80

func _limit(_from:Vector2,p:Vector2,_depth:float) -> float:
	var wall=stage.body.wall
	var edge:float=wall.slide(p,_from,wall.RADII[stage.body.FOOT]).x
	return clampf(edge,315,stage.body.limit_right if is_finite(wall.bottom) else wall.x-12)

# 在物理解算后再次约束胯部，防止倒地、倒立或拖胸越过未开的门。
func constrain() -> void:
	if not playing() or room.exit_cue or stage._pending!="": return
	var body=stage.body
	_barrier()
	var x:float=body.rig.position.x
	var bound:=clampf(x,370,_wall())
	for part in [body.HIP,body.CHEST,body.HEAD]:
		var push:float=body.wall.penetration(body.controls[part],part)
		# 梁下的竖直接触由身体求解。入口侧面只拦截这一帧向前的位移。
		if is_finite(body.wall.bottom): push=minf(push,maxf(0,x-previous_x))
		bound=minf(bound,x-push)
	if absf(bound-x)>0.01: body.translate_pose(bound-x)

func _sample(dt:float) -> void:
	var body=stage.body
	var x:float=body.rig.position.x
	positions[me]=x
	best[me]=maxf(best[me],x)
	previous_x=x
	if next_gate.is_empty():
		if x>=course.finish_x:
			finished=true
			_freeze()
			stage.sound.cue("clap")
			if room.guest: _event("finish")
			else: _record(me)
		return
	var g:=next_gate
	var ok:=false
	hint=g.hint
	if (g.kind=="crawl" or near()) and not stage.detail.visible:
		match g.kind:
			"face":
				var match_face:Dictionary=g.rule.evaluate(body.rig.expression)
				score=match_face.score
				ok=score>=g.rule.threshold and match_face.reason=="" and body.held<0
				hint=match_face.reason if not ok else "保持表情"
			"voice": ok=spoken
			"door":
				ok=track.step==2
				if ready_hand(): hint="点击发光的铜环"
			"pose":
				var rule=room.dance.rules[g.goal]
				var result:=Session.Eval.evaluate(Session.Sample.new(body,&"runner"),rule)
				score=floori(result.score)
				ok=result.reason.is_empty() and score>=rule.threshold and body.held<0
				if not result.reason.is_empty(): hint=result.reason
			"crawl":
				# 使用与场景碰撞相同的梁边界。胯部通过出口即完成，手掌无需一直撑地。
				var wall=body.wall
				var hip:Vector2=body.controls[body.HIP]
				var progress:=inverse_lerp(wall.x,wall.right,hip.x)
				ok=hip.x>=wall.right and hip.y>=wall.bottom+wall.RADII[body.HIP]-0.5
				if progress>0.0: hint="向右爬  %d%%"%clampi(floori(progress*100),0,100)
	var duration:float=room.dance.rules[g.goal].seconds if g.kind=="pose" else (g.rule.seconds if g.kind=="face" else 0.0)
	hold=hold+dt if ok else 0.0
	if ok and hold>=duration:
		steps[me]+=1
		_barrier()
		hold=0
		score=0
		spoken=false
		if g.kind=="door": track=stage.Run.Track.new(0)
		last_notice=g.title+"  ·  通过！"
		notice_left=1.25
		if g.kind in ["pose","voice","face","crawl"]: stage.sound.cue("hoist")
		else: stage.sound.cue("chime",1.0,-5.0)
		_event("pass")

func _event(kind:String) -> void:
	room._send(["dance",room.epoch,"race_event",kind,steps[me],positions[me]])

func _record(role:int) -> void:
	if times[role]>=0 or time_left<=0: return
	times[role]=course.seconds-time_left
	best[role]=course.finish_x
	room._send(["dance",room.epoch,"race_time",role,times[role]])

func advance(dt:float) -> void:
	for i in 2: chatter_time[i]=maxf(0,chatter_time[i]-dt)
	notice_left=maxf(0,notice_left-dt)
	if countdown>0:
		var before:=ceili(countdown)
		countdown=maxf(0,countdown-dt)
		if ceili(countdown)!=before: stage.sound.cue("tick" if countdown>0 else "start_whistle")
	else:
		room.dance.remaining=maxf(0,time_left-dt)
		if playing(): _sample(dt)
	for i in course.gates.size():
		var id:String=course.gates[i].id
		if steps[me]>i: worlds.gates[id]=move_toward(worlds.gates[id],1,dt/0.62)
	worlds.advance(dt)
	if watching or stage.pointer.owner_id==stage.Pointer.NONE:
		var target:=next_scroll if watching else clampf(positions[me]-RUNNER_X,stage.body.extension_left,stage.body.extension_right)
		stage._scroll_to(lerpf(stage.scroll,target,1-exp(-12*dt)))
	view.refresh()
	if not room.guest and (time_left<=0 or (solo and finished) or minf(times[0],times[1])>=0): _end()

func _end() -> void:
	winner=-1 if solo else Course.rank(times,steps,best)
	room._send(["dance",room.epoch,"race_end",winner,steps,times,best,time_left])
	_review()

func _freeze() -> void:
	stage.body.finish()
	stage.pointer.reset_selection()
	stage.detail.close()
	stage.body.set_physics_process(false)

func _review() -> void:
	room.dance.age=0
	room.dance.phase="review"
	_freeze()
	view.close_detail()
	stage.sound.cue("bow")

func snapshot() -> void:
	room._send(["dance",room.epoch,"course",room.serial,countdown,time_left,positions[me],stage.scroll if not watching else course.finish_x-800,worlds.capture(),view.detail_state()],false)

func receive(p:Array) -> void:
	if room.dance.phase!="play": return
	var other:=1-me
	match p[2]:
		"race_say":
			if p.size()!=4 or not p[3] is String: return
			chatter[other]=p[3].strip_edges().left(12)
			chatter_time[other]=2.6
			stage.sound.cue("actor")
		"course":
			if p.size()!=10 or not p[3] is int: return
			for i in [4,5,6,7]:
				if not p[i] is float or not is_finite(p[i]): return
			if not worlds.receive(p[3],p[8]): return
			if room.guest:
				countdown=clampf(p[4],0,course.count_in)
				room.dance.remaining=clampf(p[5],0,course.seconds)
			positions[other]=clampf(p[6],315,course.finish_x+130)
			best[other]=maxf(best[other],positions[other])
			next_scroll=clampf(p[7],stage.body.extension_left,stage.body.extension_right)
			view.receive_detail(p[9])
		"race_event":
			if p.size()!=6 or not p[4] is int or not p[5] is float or not is_finite(p[5]) or countdown>0 or time_left<=0: return
			if p[3]=="pass" and p[4]==steps[other]+1 and p[4]<=course.gates.size():
				var g:Dictionary=course.gates[p[4]-1]
				if p[5]>=g.x-355 and p[5]<=g.x+270: steps[other]=p[4]
			elif not room.guest and p[3]=="finish" and steps[other]==course.gates.size() and p[5]>=course.finish_x: _record(other)
		"race_time":
			if room.guest and p.size()==5 and p[3] in [0,1] and p[4] is float and is_finite(p[4]): times[int(p[3])]=clampf(p[4],0,course.seconds)
		"race_end":
			if not room.guest or p.size()!=8 or p[3] not in [-1,0,1] or not p[7] is float or not is_finite(p[7]): return
			for i in [4,5,6]:
				if not p[i] is Array or p[i].size()!=2: return
				for v in p[i]:
					if i==4 and (not v is int or v<0 or v>course.gates.size()): return
					if i!=4 and (not v is float or not is_finite(v)): return
			winner=int(p[3]); steps=p[4]; times=p[5]; best=p[6]; room.dance.remaining=p[7]
			_review()
