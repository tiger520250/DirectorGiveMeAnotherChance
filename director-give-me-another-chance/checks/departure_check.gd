extends "res://checks/dance_check.gd"
## 覆盖选本后两种主动退场和谢幕途中的再次退场，不关闭测试窗口。
func play():
	check(first.room.host() and second.room.join("127.0.0.1"),"open")
	await wait(145)
	click(first,"bill")
	await wait(100)
	click(first,"script_2")
	await wait(12)
	click(first,"role_1")
	click(second,"role_0")
	await wait(18)
	click(first,"dance_ready")
	click(second,"dance_ready")
	await wait(98)
	check(first.room.dance.race and second.room.dance.race,"race loaded")

func dismiss(s):
	var event:=InputEventScreenTouch.new()
	event.position=s.get_global_transform_with_canvas()*s.buttons().depart.get_center()
	event.pressed=true
	s.room._input(event)

func _run():
	first=Stage.instantiate()
	second=Stage.instantiate()
	stage=first
	for s in [first,second]:
		root.add_child(s)
		s.sound.enabled=false
	body=stage.body
	second.hide()
	second.room.nick="阿星"
	await wait(60)
	await play()
	click(second,"dance_home")
	await wait(43)
	check(first.room.exit_cue.solo and first.subtitle.contains("阿星") and first.room.remote.rig.position.y<200,"flight")
	await wait(51)
	check(first.body.chest.rotation < -0.7 and first.buttons().has("depart"),"survivor bow")
	await shot("solo_bow")
	dismiss(first)
	await wait(124)
	check(first.menu and second.menu and not first.room.peer and not second.room.peer and not first.props.private_stage,"solo dismiss")
	await play()
	click(first,"dance_home")
	await wait(146)
	check(first.farewell and second.farewell and first.subtitle.contains("房主") and first.room.remote.rig.visible,"group bow")
	await shot("duet_bow")
	dismiss(second)
	await wait(44)
	check(first.room.remote.rig.position.y<210 and second.body.position.y < -200,"leave during bow")
	await wait(264)
	check(first.menu and second.menu and not first.room.peer and not second.room.peer and first.can_pose() and second.can_pose(),"independent stages")
	print("Departure check: ",errors," failures")
	quit(int(errors>0))
