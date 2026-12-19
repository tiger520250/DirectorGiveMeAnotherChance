extends RefCounted
## 观战只切换渲染视角，不移动任何身体、碰撞或物品实例。
var play
var watching:=false
var scroll_x:=-1.0
var sequence:=-1
# 切入观战时使用刚收到的公开特写；旧幕和断流时不重放。
var last_detail:Array=[0]
var detail_at:=-1
var last_sent:Array=[]
var door_moving:=false
var camera_serial:=0
var button:Button
var saved_modulate:={}
const Insert=preload("res://workshop/runtime/race_insert.gd")
var insert:Insert

func mount(layer:CanvasLayer) -> void:
	insert=Insert.new()
	layer.add_child(insert)

func reset(driver) -> void:
	if watching: switch(false)
	play=driver
	scroll_x=-1.0
	sequence=-1
	last_detail=[0]
	detail_at=-1
	last_sent=[]
	door_moving=false
	camera_serial=0
	if is_instance_valid(button): button.hide()

func eligible_for_peer() -> bool:
	return not play.runner.finished and play.finish_line.time_for(play.remote_role)>=0 and play.finish_line.time_for(play.role)<0

func eligible() -> bool:
	return play.remote_role!="" and not play.runner.finished and play.finish_line.time_for(play.role)>=0 and play.finish_line.time_for(play.remote_role)<0 and play.ensemble.actors.has(play.remote_role)

func switch(on:bool) -> void:
	if on==watching or (on and not eligible()): return
	var stage=play.stage
	stage.pointer.cancel()
	if stage.detail.visible: stage.detail.close()
	watching=on
	if is_instance_valid(insert): insert.hide()
	if on:
		if detail_at>=0 and is_instance_valid(insert):
			var age:float=(Time.get_ticks_msec()-detail_at)/1000.0
			if age<0.5:
				insert.display(last_detail,play.ensemble.actors[play.remote_role].rig)
				insert.age=age
		for id in play.copies.shadows:
			var item=play.items[id]
			# 遮挡淡化写 self_modulate，观战只改独立的 modulate 通道。
			saved_modulate[id]=item.modulate
			item.modulate=Color.TRANSPARENT
	else:
		for id in saved_modulate:
			if play.items.has(id): play.items[id].modulate=saved_modulate[id]
		saved_modulate.clear()
	play.copies.refresh_shadows()
	if is_instance_valid(button): button.text="返回自己" if watching else "观战对手"

# 进入和离开特写不能等下一次姿势采样。镜头有独立序号，不推进演员和物品的序号。
func send_camera(session:Node, periodic:bool) -> void:
	if not play.finish_line.visible or watching or play.runner.finished: return
	var detail=play.stage.detail
	var sample:Array=Insert.sample(detail) if eligible_for_peer() and detail.visible else [0]
	var reliable:bool=last_sent.is_empty() or last_sent[0]!=sample[0]
	var moving:=false
	if not reliable and sample[0]==3:
		# 按住、接触、换步、停稳和放开不丢；拖动时仍按常规频率采样。
		moving=last_sent[2]!=sample[2] or last_sent[3]!=sample[3]
		reliable=last_sent[1]!=sample[1] or last_sent[4]!=sample[4] or last_sent[5]!=sample[5]
		reliable=reliable or (door_moving and not moving) or (last_sent[2]==0 and sample[2]>0)
	if not periodic and not reliable: return
	door_moving=moving
	last_sent=sample
	camera_serial+=1
	session._send("race_camera",[camera_serial,float(play.stage.scroll),sample],reliable)

func receive(seq:int,x:float,data:Array=[0]) -> void:
	if not Insert.valid(data): return
	if seq<=sequence or not is_finite(x) or x<play.stage.body.extension_left or x>play.stage.body.extension_right: return
	sequence=seq
	scroll_x=x
	last_detail=data.duplicate()
	detail_at=Time.get_ticks_msec()
	if watching and eligible() and is_instance_valid(insert): insert.display(data,play.ensemble.actors[play.remote_role].rig)

func tick() -> void:
	if not is_instance_valid(button): return
	play.copies.refresh_shadows()
	button.visible=eligible()
	if watching and not button.visible: switch(false)

func perspective() -> String:
	return play.remote_role if watching else play.role
