extends Node2D
## 终点在区域左沿。参赛者来自实际选角，不把剧情演员或缺席席位计入竞速。
const Schema=preload("res://workshop/core/schema.gd")
const Course=preload("res://plays/obstacle_course.gd")
var finish_x:=0.0
var racers:Array=[]
var times:Array=[]
var steps:Array=[]
var best:Array=[]
var settled:=false
var expired:=false
var play

func reset(driver) -> void:
	play=driver
	finish_x=0.0
	racers.clear()
	times.clear()
	steps.clear()
	best.clear()
	settled=false
	expired=false
	if not get_parent():
		play.stage.add_child(self)
		play.stage.move_child(self,play.stage.props.get_index())
	if play.book.mode=="race":
		for area in play.act.opening.get("areas",[]):
			if area.get("finish",false): finish_x=area.x-area.w*0.5
	visible=finish_x>0
	set_process(visible)
	if not visible: return
	for actor in play.opening.stage.actors:
		if actor.role not in [play.role,play.remote_role]: continue
		racers.append(actor.role)
		times.append(-1.0)
		steps.append(0)
		best.append(float(actor.x))
	position=Vector2(finish_x-play.stage.scroll,0)
	queue_redraw()

func _process(_dt:float) -> void:
	position.x=finish_x-play.stage.scroll

func _draw() -> void:
	var ink:=Color("20202c")
	var gold:=Color("ffbf39")
	var paper:=Color("fff3cb")
	draw_line(Vector2(0,160),Vector2(0,689),ink,12,true)
	draw_line(Vector2(0,160),Vector2(0,689),gold,5,true)
	draw_circle(Vector2(0,154),9,gold,true,-1,true)
	draw_rect(Rect2(0,166,108,99),ink)
	for j in 6:
		for k in 3:
			if (j+k)%2==0: draw_rect(Rect2(3+j*17,169+k*17,17,17),paper)
	draw_string(ThemeDB.fallback_font,Vector2(0,252),"终点",HORIZONTAL_ALIGNMENT_CENTER,108,26,paper)

func _clear_course(key:String,x:float) -> bool:
	var entry=play.entry
	for g in entry.challenges.gates.values():
		if g.row.x<finish_x and g.amount.get(key,0.0)<0.7: return false
	if not entry.spec.is_empty() and entry.spec.x<finish_x and entry.blocked(key): return false
	for beam in entry.beams.rows:
		if beam.x<finish_x and x<beam.x+beam.width*0.5: return false
	return true

func _progress(key:String,x:float) -> int:
	var n:=0
	var entry=play.entry
	for g in entry.challenges.gates.values():
		if g.row.x<finish_x and g.passed.has(key): n+=1
	if not entry.spec.is_empty() and entry.spec.x<finish_x and entry.has_pass(key): n+=1
	for beam in entry.beams.rows:
		if beam.x<finish_x and x>=beam.x+beam.width*0.5: n+=1
	return n

func direction() -> String:
	if not visible or play.race_start.waiting: return ""
	var body=play.stage.body
	var x:float=body.controls[body.HIP].x
	var entry=play.entry
	if not entry.spec.is_empty() and not entry.has_pass(play.role) and absf(entry.spec.x-x)<=355:
		return "把手搭上铜环，再点击推门"
	for beam in entry.beams.rows:
		var right:float=beam.x+beam.width*0.5+6.0
		if x>=beam.x-355 and x<right: return "贴地爬过低梁"
	if x>=finish_x-355: return "冲过终点线"
	return ""

func time_for(key:String) -> float:
	var index:=racers.find(key)
	return -1.0 if index<0 else times[index]

func receive(key:String,seconds:float) -> void:
	if not play.replica or not visible or not is_finite(seconds) or seconds<0 or seconds>play.runner.show_limit: return
	var index:=racers.find(key)
	if index>=0 and times[index]<0: times[index]=seconds

func evaluate(dt:float) -> Dictionary:
	if not visible or settled or racers.is_empty() or play.replica: return {}
	var run=play.runner
	var now:float=run.total_elapsed+dt
	expired=run.show_limit>0 and now+0.000001>=run.show_limit
	if expired: now=run.show_limit
	for i in racers.size():
		var key:String=racers[i]
		if times[i]>=0 or (key==play.remote_role and not play.peer_pose_current): continue
		var body=play.ensemble.actors[key]
		var x:float=body.controls[body.HIP].x
		best[i]=maxf(best[i],minf(x,finish_x))
		steps[i]=maxi(steps[i],_progress(key,x))
		if x>=finish_x and _clear_course(key,x):
			times[i]=now
			if is_instance_valid(play.entry.session): play.entry.session._send("crossed",[key,now])
	if not expired and times.has(-1.0): return {}
	settled=true
	if racers.size()==1: return {"result":"end" if times[0]>=0 else "fail","winners":[]}
	var winner:=Course.rank(times,steps,best)
	return {"result":"end","winners":racers.duplicate() if winner<0 else [racers[winner]]}

func lines() -> Array:
	var result:Array=["时间到 · 竞速成绩" if expired else "全员冲线"]
	for i in racers.size():
		var label:String=Schema.find(play.book.roles,racers[i]).name.left(10)
		var score:String="%.2f 秒"%times[i] if times[i]>=0 else "未完赛 · %d 关"%steps[i]
		result.append(label+"　"+score)
	return result
