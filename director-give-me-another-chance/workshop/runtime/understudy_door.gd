extends Node
## 房主驱动替演。每只手有自己的手套轨迹，最终只向同一扇门提交一次结果。
const Glove=preload("res://props/entry_view.gd")
const Entry=preload("res://workshop/runtime/entry.gd")
var play
var key:String
var epoch:int
var hand:=-1
var track=Entry.Track.new()
var view:Glove
var phase:="walk"
var wait:=0.0
var waiting:=""

func start(driver,actor:String) -> void:
	play=driver
	key=actor
	epoch=play.runner.act_epoch
	play.add_child(self)

func stop(cancelled:=true) -> void:
	if is_instance_valid(view):
		view.cancel()
		if cancelled and epoch==play.runner.act_epoch: play.entry.accept(key,"cancelled")
	if epoch==play.runner.act_epoch: play.ensemble.posed.erase(key)
	queue_free()

func advance_entry(current) -> bool:
	if current!=track or play.entry.has_pass(key) or track.step not in [0,1]: return false
	play.stage.sound.cue("latch" if track.step==0 else "slide")
	track.step+=1
	track.progress=0.0
	return true

func advance(dt:float) -> bool:
	var gate=play.entry
	if gate.has_pass(key) or epoch!=play.runner.act_epoch: return false
	var cast=play.ensemble
	var actor=cast.actors[key]
	var npc=cast.drivers[key]
	var door=play.stage.get_node("Door")
	var ring:=Vector2(gate.spec.x,door.KNOCKER.y)
	var right:bool=gate.inside.get(key,false)
	# 右侧站位沿门轴镜像；接触距离始终相对实际铜环。
	var approach_x:float=ring.x+(2.0*door.CENTER_OFFSET if right else 0.0)
	if hand<0 or actor.carrying[hand] or actor.pinned[hand]:
		if view: return false
		hand=cast._hand(actor,ring)
	if hand<0:
		waiting="等待空出一只手"
		return true
	if phase=="walk":
		# 同侧手被占用时靠得更近，给跨身伸手留出余量。
		var reach:=126.0 if hand==(0 if right else 1) else 64.0
		npc.target_x=clampf(approach_x+(reach if right else -reach),actor.limit_left+55,actor.limit_right-55)
		if npc._swing>=0 or absf(actor.feet[0].x-npc.target_x+55)>1 or absf(actor.feet[1].x-npc.target_x-55)>1:
			waiting="走到门前"
			if not actor.pinned[0] and not actor.pinned[1]:
				npc.action="walk"
				npc._stride(dt)
			return true
		phase="reach"
	var target:=Vector2(approach_x,ring.y)
	if view:
		target.y+=30.0*(track.progress if track.step==0 else 1.0)
		if track.step==1: target.x+=track.progress*24.0*(-1 if right else 1)
	cast._aim(actor,hand,target,dt)
	if phase=="reach":
		waiting="伸手够铜环"
		if actor.fallen or actor.controls[hand].distance_to(ring)>55: return true
		view=Glove.new()
		view.hide()
		add_child(view)
		view.stage=play.stage
		view.kind="door"
		view.run=self
		view.track=track
		view.press(view.glove)
		phase="place"
		gate.accept(key,"opened")
		return true
	view.advance_prop(dt)
	wait-=dt
	if wait>0: return true
	if phase=="place":
		waiting="握住铜环"
		view.move(view.glove.move_toward(view.handle(),dt*760.0))
		if view.glove.distance_to(view.handle())<0.01:
			view.cancel()
			phase="grip"
			wait=0.08
		return true
	if phase=="grip":
		view.press(view.glove)
		phase="drag"
		wait=0.08
		return true
	waiting="下压铜环" if track.step==0 else "推开门板"
	view.move(view.glove.move_toward(view.START[track.step]+view.TRAVEL[track.step],dt*440.0))
	if view.complete():
		view.cancel()
		gate.accept(key,"completed")
		return false
	if not view.attached:
		view.cancel()
		view.press(view.glove)
		phase="place"
	return true
