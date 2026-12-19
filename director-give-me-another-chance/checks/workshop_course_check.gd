extends "res://checks/dance_check.gd"
const Layout=preload("res://plays/obstacle_course.gd")
const Heat=preload("res://lan/race.gd")
func _run():
	first=Stage.instantiate()
	stage=first
	root.add_child(stage)
	stage.sound.enabled=false
	body=stage.body
	await wait(4)
	var layout:=Layout.new()
	layout.start_x=550.0
	layout.finish_x=1700.0
	layout.count_in=1.0
	layout.seconds=42.0
	layout.gates=[{"id":"under","kind":"crawl","x":1100.0,"width":300.0,"bottom":450.0,"hint":"低头","title":"穿过横梁"}]
	layout.items={"Cup":Vector2(720,652.5)}
	var heat:=Heat.new()
	stage.room.dance=preload("res://lan/dance.gd").new(stage.room)
	stage.room.dance.solo=true
	stage.room.dance.cast=[0,1]
	heat.begin(stage.room,layout)
	check(heat.countdown==1.0 and heat.time_left==42.0,"clock from layout")
	check(heat.positions==[550.0,550.0] and body.extension_right==900.0,"course endpoints")
	check(heat.view.layers.has("under") and heat.view.layers.under[0].beam==Vector2(300,450),"custom beam drawing")
	check(body.wall.x==944 and body.wall.right==1256 and body.wall.bottom==450,"matching wall shape")
	check(heat.worlds.props.Cup.position.x==720,"prop placement")
	check(Layout.new().gates.size()==5 and Layout.ITEMS.Cup.x==785,"original unchanged")
	heat.stop()
	first.queue_free()
	await process_frame
	print("Workshop course layout: ",errors," failures")
	quit(int(errors>0))
