extends Node
## One actor, one physical page. Drives the same grab/release path as the close-up.
const Bag=preload("res://props/entry_view.gd")
const Entry=preload("res://workshop/runtime/entry.gd")
const Ring=preload("res://props/ring.gd")
const Letter=preload("res://props/letter.gd")
var play
var key:String
var id:String
var letter
var hand:=-1
var bag_track=Entry.Track.new()
var view
var row:=0
var end_of_line:=false
var phase:="reach"
var waiting:=""
var epoch:=0
var delay:=0.0
var approaching:=false
var dragging:=false
var stroke_step:=-1

func start(driver,actor:String,target:String) -> void:
	play=driver
	key=actor
	id=target
	epoch=play.runner.act_epoch
	letter=play.items[id]
	bag_track.step=2
	play.add_child(self)

func proposal() -> bool: return letter is Ring
func free_hand() -> int:
	var body=play.ensemble.actors[key]
	if hand<0 or body.carrying[hand] or body.pinned[hand]: return -1
	return hand

func notice(kind:String,status:String) -> void:
	play.moments.append({"kind":kind,"role":key,"ref":id,"status":status,"act_epoch":epoch})

func advance_entry(track) -> bool:
	if track!=bag_track or free_hand()<0 or play.satchel.packed.get(id)!=key: return false
	if track.step==4:
		if not play.ensemble.hold(letter,key,hand,true): return false
		play.satchel.reveal(id)
		if is_instance_valid(play.satchel.session): play.satchel.session._send("unpack",[id,key,hand])
		notice("take_prop","completed")
		notice("bag","completed")
	play.stage.sound.cue(["latch","paper","chime" if proposal() else "paper"][track.step-2])
	track.step+=1
	track.progress=0.0
	return true

func stop(cancelled:=true) -> void:
	if cancelled and epoch==play.runner.act_epoch and not play.runner.finished:
		if phase=="bag": notice("bag","cancelled")
		if phase=="read": notice("detail","cancelled")
	if is_instance_valid(view): view.cancel()
	queue_free()

func advance(dt:float) -> bool:
	var body=play.ensemble.actors[key]
	if play.satchel.packed.get(id)==key:
		var clasp:Vector2=play.stage.hud.local_clasp(body)
		if phase=="reach":
			if free_hand()<0: hand=play.ensemble._hand(body,clasp)
			if hand<0:
				waiting="等待空出一只手"
				return true
			waiting="伸手够包扣"
			play.ensemble._aim(body,hand,clasp,dt)
			if body.controls[hand].distance_to(clasp)>44: return true
			phase="bag"
			view=Bag.new()
			view.hide()
			add_child(view)
			view.stage=play.stage
			view.run=self
			view.kind="bag"
			view.track=bag_track
			notice("bag","opened")
		if free_hand()<0: return false
		waiting=["解开包扣","掀起包盖","取出道具"][bag_track.step-2]
		var height:float=[0.0,40.0,80.0][bag_track.step-2]+bag_track.progress*36.0
		play.ensemble._aim(body,hand,clasp-Vector2(0,height),dt)
		view.advance_prop(dt)
		_stroke(view.START[bag_track.step]+view.TRAVEL[bag_track.step],dt)
		if bag_track.step==5:
			view.cancel()
			view.queue_free()
			view=null
			phase="taken"
			return false
		return true
	if play.ensemble.owner(letter)!=key or not letter is Letter: return false
	if phase!="read":
		view=letter.closeup_scene.instantiate()
		view.hide()
		add_child(view)
		view.bind(letter,play.stage,key)
		phase="read"
		notice("detail","opened")
	if letter.guest_hand in [0,1]: play.ensemble._aim(body,letter.guest_hand,body.rig.position+Vector2(70*(2*letter.guest_hand-1),-93),dt)
	view.advance_prop(dt)
	if letter.step()<3:
		waiting=["撕开信封","抽出信纸","展开信纸"][letter.step()]
		_stroke([Vector2(280,-133),Vector2(0,-196),Vector2(224,205)][letter.step()],dt)
		return true
	# 风吹折回上一步时，下次需要重新抓住纸角。
	if dragging or approaching:
		view.cancel()
		dragging=false
		approaching=false
		stroke_step=-1
	if view.finished() and view.lit.is_empty():
		play.observe_for(key,letter,view.seen)
		notice("detail","completed")
		notice("read","completed")
		phase="done"
		return false
	waiting="阅读第 %d / %d 行"%[row+1,view.rows.size()]
	var goal:Vector2=view.cell(row,maxi(0,view.rows[row].length()-1) if end_of_line else 0)
	view.move_eye(view.gaze.move_toward(goal,520*dt))
	if view.gaze==goal:
		if end_of_line: row=(row+1)%view.rows.size()
		end_of_line=not end_of_line
	return true

func _stroke(dest:Vector2,dt:float) -> void:
	delay-=dt
	if delay>0: return
	var step:int=bag_track.step if phase=="bag" else letter.step()
	if stroke_step!=step:
		view.cancel()
		stroke_step=step
		approaching=false
		dragging=false
	if not dragging:
		var here:Vector2=view.handle()
		if not approaching:
			view.press(view.glove)
			approaching=true
			# 上一次松手恰好在新的抓点范围内，不要重复按下。
			dragging=view.attached if phase=="bag" else view.grabbed_step==step
			if dragging:
				approaching=false
				delay=0.06
				return
		view.move(view.glove.move_toward(here,dt*720.0))
		if view.glove.distance_to(here)>0.01: return
		view.cancel()
		approaching=false
		view.press(view.glove)
		dragging=true
		delay=0.06
		return
	# 抓住边缘时手与物件中心有偏移，拖动的终点也必须带上同一偏移。
	dest+=view.motion.offset
	view.move(view.glove.move_toward(dest,dt*720.0))
	if view.glove.distance_to(dest)<0.1:
		view.cancel()
		dragging=false
