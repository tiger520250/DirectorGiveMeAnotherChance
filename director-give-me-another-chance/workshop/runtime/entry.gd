extends RefCounted
const WorkshopEntryView=preload("res://props/entry_view.gd")
## 每幕的通行状态独立于旧剧情。位置为门环在舞台中的横坐标。
var play
var challenges:=preload("res://workshop/runtime/challenges.gd").new()
var beams:=preload("res://workshop/runtime/beam_stage.gd").new()
class Track:
	var step:=0
	var progress:=0.0
var door_track
var bag_track
var spec:Dictionary={}
# 本地特写的手套和推门进度只归本机演员。门板动画和通行权按角色计算。
var reached:=false
var swings:={}
var shadow:Node2D
class OpenPreview extends Node2D:
	var amount:=0.0
	func _draw() -> void:
		preload("res://theatre/door.gd").paint(self,amount,0.0,0.0)

func has_pass(role:String) -> bool:
	return reached if not spec.get("personal",false) else swings.has(role)
var inside:={}
var session
var waiting:=false
var authorized:=false

func reset(driver) -> void:
	play=driver
	var stage=play.stage
	var door=stage.get_node("Door")
	beams.reset(stage,play.opening.stage)
	challenges.reset(driver)
	var doors:Array=play.act.opening.get("doors",[])
	spec={} if doors.is_empty() else doors[0]
	reached=spec.get("open",false)
	swings.clear()
	if is_instance_valid(shadow):
		shadow.hide()
		shadow.queue_free()
	shadow=null
	if spec.get("personal",false):
		if reached:
			for actor in play.opening.stage.actors: swings[actor.role]=1.0
		else:
			shadow=OpenPreview.new()
			shadow.modulate=Color(0.62,0.89,1.0,0.31)
			shadow.hide()
			door.add_child(shadow)
	waiting=false
	authorized=false
	door_track=Track.new()
	door_track.step=2 if reached else 0
	door.visible=not spec.is_empty()
	door.swing=1.0 if reached else 0.0
	door.knock=0
	inside.clear()
	stage.body.wall.set_gate(INF)
	if not spec.is_empty():
		for actor in play.opening.stage.actors:
			inside[actor.role]=actor.x>spec.x+door.CENTER_OFFSET
	position_door(door,stage,0)

func position_door(door,host,dt:float) -> void:
	door.visible=not spec.is_empty()
	if not door.visible: return
	door.position.x=spec.x-door.KNOCKER.x-host.scroll
	door.knock=move_toward(door.knock,0.0,dt/0.38)
	if spec.get("personal",false):
		var ahead:=0.0
		for role in swings:
			swings[role]=move_toward(swings[role],1.0,dt/0.58)
			ahead=maxf(ahead,swings[role])
		door.swing=swings.get(play.input_role() if play.ensemble.manual!="" else play.race_view.perspective(),0.0)
		if is_instance_valid(shadow):
			shadow.visible=not play.race_view.watching and ahead>door.swing+0.001
			if shadow.visible:
				shadow.amount=ahead
				shadow.queue_redraw()
	elif reached and not host.detail.visible: door.swing=move_toward(door.swing,1.0,dt/0.58)
	door.queue_redraw()

func blocked(role:String="") -> bool:
	if spec.is_empty(): return false
	if spec.get("personal",false): return swings.get(play.role if role=="" else role,0.0)<0.7
	return not reached or play.stage.get_node("Door").swing<0.7

func constrain() -> void:
	if spec.is_empty() and beams.rows.is_empty() and challenges.gates.is_empty(): return
	for role in play.ensemble.actors:
		var edge:float=spec.x+play.stage.get_node("Door").CENTER_OFFSET if blocked(role) else INF
		var body=play.ensemble.actors[role]
		var gate:=challenges.nearest(role,body.controls[body.HIP].x,edge)
		var axis:float=edge if gate.is_empty() else gate.row.x
		if beams.apply(role,body,axis): continue
		if is_inf(axis):
			body.wall.set_gate(INF)
			continue
		var right:bool=inside.get(role,false) if gate.is_empty() else gate.inside[role]
		body.wall.set_gate(axis,right)
		var push:=0.0
		for part in [body.HIP,body.CHEST,body.HEAD]: push=maxf(push,body.wall.penetration(body.controls[part],part))
		if push>0.01: body.translate_pose(push if right else -push)

func available() -> bool:
	return not spec.is_empty() and not has_pass(play.input_role()) and not waiting and not play.runner.finished and not play.runner.paused and play.stage.show_run.contact_hand("enter")>=0

func buttons(targets:Dictionary) -> void:
	if not available(): return
	var door=play.stage.get_node("Door")
	targets["workshop_door"]=Rect2(door.position+door.KNOCKER-Vector2(53,53),Vector2(106,106))

func paint(hud) -> void:
	if spec.is_empty() or has_pass(play.input_role()) or play.stage.detail.visible: return
	var door=play.stage.get_node("Door")
	hud._shine(door.position+door.KNOCKER,39,available())

func interact() -> void:
	if not available() or play.stage.detail.visible: return
	if spec.get("personal",false) and door_track.step>=2: door_track=Track.new()
	play.stage.detail.open_entry(play.stage.get_node("Door"))
	if play.stage.detail.visible: notify("opened")

func proposal() -> bool: return false
func free_hand() -> int: return play.stage.show_run.free_hand()

func advance_entry(track) -> bool:
	if track!=door_track or has_pass(play.input_role()) or track.step not in [0,1]: return false
	play.stage.sound.cue("latch" if track.step==0 else "slide")
	track.step+=1
	track.progress=0.0
	return true

func notify(status:String) -> void:
	if spec.is_empty() or has_pass(play.input_role()) or play.runner.finished: return
	if play.replica:
		if status=="completed": waiting=true
		if is_instance_valid(session): session._send("door_input",[spec.id,status])
	else: accept(play.input_role(),status)

func accept(role:String,status:String) -> void:
	if spec.is_empty() or play.runner.finished or has_pass(role): return
	play.moments.append({"kind":"door","role":role,"ref":spec.id,"status":status,"act_epoch":play.runner.act_epoch})
	if status=="opened" and (role==play.role or not spec.get("personal",false)): play.stage.get_node("Door").knock=1.0
	if status=="completed":
		if is_instance_valid(session): session._send("door_result",[spec.id,role,true])
		_grant(role)

func _grant(role:String) -> void:
	if spec.get("personal",false):
		swings[role]=0.0
		if role!=play.role: return
	else:
		# 共享门才会终止另一人的手套操作。个人门由对方自己的完成或取消释放授权。
		authorized=false
	reached=true
	waiting=false
	_close_other()

func _close_other() -> void:
	var detail=play.stage.detail
	if detail.visible and detail.view is WorkshopEntryView and detail.view.kind=="door" and not detail.view.complete(): detail.close()
	door_track.step=2
	door_track.progress=0.0

func receive(msg:Array) -> void:
	if not is_instance_valid(session) or spec.is_empty() or play.runner.finished: return
	if msg.size()<6 or msg[4]!=spec.id: return
	if play.replica:
		if msg.size()!=7 or msg[3]!="door_result" or not msg[5] is String or not msg[6] is bool: return
		var role:String=msg[5]
		if not play.ensemble.actors.has(role) or has_pass(role): return
		if msg[6]: _grant(role)
		elif role==play.role:
			waiting=false
			door_track.step=0
			door_track.progress=0.0
			var d=play.stage.detail
			if d.visible and d.view is WorkshopEntryView and d.view.kind=="door": d.close()
		return
	if msg.size()!=6 or has_pass(play.remote_role) or msg[3]!="door_input" or msg[5] not in ["opened","completed","cancelled"]: return
	if msg[5]=="opened":
		if authorized: return
		var body=play.ensemble.actors.get(play.remote_role)
		if play.peer_fresh and body and not body.fallen:
			var ring:=Vector2(spec.x,play.stage.get_node("Door").KNOCKER.y)
			for hand in 2:
				if not body.carrying[hand] and not body.pinned[hand] and body.controls[hand].distance_to(ring)<=65: authorized=true
		if not authorized:
			session._send("door_result",[spec.id,play.remote_role,false])
			return
	elif not authorized:
		if msg[5]=="completed": session._send("door_result",[spec.id,play.remote_role,false])
		return
	else: authorized=false
	accept(play.remote_role,msg[5])
