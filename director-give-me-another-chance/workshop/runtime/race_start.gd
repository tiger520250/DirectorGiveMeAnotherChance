extends RefCounted
## 客机可以平滑倒数，但只有房主的发令才能真正放行。
var remaining:=0.0
var waiting:=false
var flash:=0.0
var play

func reset(driver) -> void:
	play=driver
	remaining=0.0
	flash=0.0
	for area in play.act.opening.get("areas",[]):
		if area.get("finish",false): remaining=area.get("count_in",0)
	waiting=remaining>0

func tick(dt:float) -> bool:
	flash=maxf(0,flash-dt)
	if not waiting: return false
	var before:=ceili(remaining)
	remaining=maxf(0.0,remaining-dt)
	if remaining<0.000001: remaining=0.0
	if remaining>0 and ceili(remaining)!=before: play.stage.sound.cue("tick")
	if not play.replica and before!=ceili(remaining):
		if is_instance_valid(play.entry.session): play.entry.session._send("count_in",[ceili(remaining)])
		if remaining==0: _start()
	return true

func receive(seconds:int) -> void:
	if not play.replica or not waiting or seconds<0 or seconds>10: return
	if seconds==0: _start()
	else: remaining=minf(remaining,float(seconds))

func _start() -> void:
	waiting=false
	remaining=0.0
	flash=0.48
	play.stage.sound.cue("start_whistle")

func draw(hud) -> void:
	if (not waiting and flash<=0) or play.stage.detail.visible or play.runner.finished: return
	var center:=Vector2(800,153)
	var opacity:=1.0 if waiting else smoothstep(0,0.25,flash)
	var paper:=Color("fff3cb",opacity)
	var gold:=Color("ffbf39",opacity)
	var progress:=remaining-floorf(remaining)
	if progress<0.0001: progress=1.0
	hud.draw_circle(center,63,Color("201c2c",opacity*0.88),true,-1,true)
	hud.draw_arc(center,61,-PI/2,TAU*progress-PI/2,64,gold,6,true)
	hud._text(str(maxi(1,ceili(remaining))) if waiting else "跑！",center,72 if waiting else 45,paper)
