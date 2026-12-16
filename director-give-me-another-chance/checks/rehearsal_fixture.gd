extends RefCounted
## 独立测试用例之间还原场地，游戏里没有这个指令。
static func restore(stage) -> void:
	var body=stage.body
	var props=stage.props
	var room=stage.room
	var training:bool=stage.training
	body.reading_memory.clear()
	if room.admitted:
		props.drop_all()
	else:
		stage.partner.reset(true)
		props.reset()
	var home:float= stage.Props.SPAN if props.room else 0.0
	if training: home = stage.Training.center(stage.Training.nearest(body.rig.position.x))-752
	stage._scroll_to(home)
	body.reset_pose(752 + stage.scroll)
	stage.tasks.clear_streak()
	stage.say("",0)
