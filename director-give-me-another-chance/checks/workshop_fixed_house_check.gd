extends "res://checks/workshop_wires_check.gd"
const Theatre=preload("res://theatre/theatre.tscn")

func run():
	var stage=Theatre.instantiate()
	root.add_child(stage)
	stage.workshop_shelf=Library.new("user://"+desk_uid())
	await settle(80)
	await capture("house-menu")
	stage.activate("workshop")
	for frame in 360:
		if stage.workshop_foyer and not stage.workshop_foyer.opening: break
		await process_frame
	var foyer=stage.workshop_foyer
	await settle(28)
	await capture("library")
	var anchor=foyer.house.house.global_transform
	var shelf_at:Vector2=foyer.scroll.get_global_rect().get_center()-Vector2(0,88)
	await drag(shelf_at,shelf_at-Vector2(288,0))
	await settle(24)
	check(not foyer.program.active() and foyer.scroll.scroll_horizontal>0 and anchor==foyer.house.house.global_transform,"横拖剧本册不移动观众与幕布")
	foyer._page(-3)
	await settle(20)
	foyer.read_program("last_cup")
	await capture("play-read")
	stage.activate("perform")
	await settle(65)
	var performance=foyer.program.public_show.play.stage
	check(not performance.get_node("Risers").visible and performance.body.surface_y(280)==688,"普通工坊剧本没有排练台阶和隐形碰撞")
	await capture("flat-show")
	foyer.program.public_show.leave()
	await settle(10)
	foyer.read_program("last_cup")
	stage.activate("shelf_edit")
	await settle(20)
	desk=foyer.editor
	desk._switch_view(true)
	await settle(24)
	var plan=desk.layout_view
	var back=plan.apron
	var front=back.house
	var cast=plan.opening.actors[0]
	var fixed=front.transform
	var seats=front.get_node("FrontRow").global_transform
	check(front.scene_file_path==stage.get_node("House").scene_file_path and front.preview,"与游戏共用前台场景")
	check(back.Motion.NIGHT==stage.get_node("MenuSky").texture and back.house.motion.anchors==stage.get_node("House").motion.anchors,"主菜单夜景与吊点")
	check(front.get_node("Frame").texture==stage.get_node("House/Frame").texture,"同一帷幕")
	await capture("house-start")
	var shift:=Vector2(-56,-68)
	var sky:Vector2=plan.global_position+plan.origin()+Vector2(418,355)*plan.fit()
	var floor_before:Vector2=back.transform*back.camera*Vector2(750,688)
	await drag(sky,sky+shift)
	check((back.transform*back.camera*Vector2(750,688)).distance_to(floor_before+Vector2(shift.x,0))<2 and front.transform==fixed,"默认视角只平移水平方向，台板和帷幕不升降")
	var where:=Vector2(596,478)
	await drag(desk.tray.get_node("Letter").get_global_rect().get_center(),plan.global_position+plan.origin()+where*plan.fit())
	var letter:Dictionary=plan.opening.props.back()
	check(letter.kind=="Letter" and Vector2(letter.x,letter.y).distance_to(where)<3,"移动镜头后信封按松手位置摆放")
	await capture("world-pan")
	desk.doc.undo()
	plan.reset_view()
	await settle()
	desk._move_object(cast.role,Vector2(190,0))
	desk._choose_object(cast.role,false)
	await settle(15)
	var at:Vector2=plan.global_position+plan.origin()+Vector2(405,330)*plan.fit()
	var delta:=Vector2(700,0)*plan.fit()
	var old:Vector2=plan.origin()
	await drag(at,at+delta)
	check(absf(plan.origin().x-old.x-delta.x)<2 and plan.opening.actors[0].x==190,"复现演员站位190，向右拖动镜头")
	check(back.transform==fixed and front.transform==fixed and front.get_node("FrontRow").global_transform==seats,"平移不带动剧场")
	await capture("house-edge")
	check(not plan._on_stage(back.transform*Vector2(130,600)) and plan._on_stage(back.transform*Vector2(800,450)),"帷幕后不可误抓，台口可选")
	plan.zoom_at(0.55)
	check(absf(plan.origin().y+688*plan.fit()-(back.transform*Vector2(800,688)).y)<0.01,"按钮缩小时演员脚底留在台板上")
	for scale_by in [0.1,20.0]:
		plan.zoom_at(scale_by)
		for corner in [Vector2.ZERO,Vector2(1504,722)]:
			plan._set_focus(corner)
			await settle(2)
			check(front.transform==fixed and back.transform==fixed and front.get_node("FrontRow").global_transform==seats and front.is_visible_in_tree(),"极限镜头固定")
	plan.reset_view()
	desk._resize_stage("3")
	await settle(15)
	plan.pan_to(3008)
	await settle()
	check(front.visible and plan._map.visible and plan._map.position.y>=front.position.y+900*front.scale.y-1,"导览条独立在观众下方")
	await capture("house-long")
	desk._resize_stage("1")
	await settle()
	desk._choose_object(cast.role)
	await settle()
	desk._wide_stage()
	await settle()
	var box:Rect2=plan._boxes[cast.role]
	check(plan._on_stage(plan.origin()+box.position*plan.fit()) and plan._on_stage(plan.origin()+box.end*plan.fit()),"清单选中边缘演员后，头脚均在幕内")
	await capture("house-wide")
	check(front.transform==back.transform and front.transform!=fixed,"铺开只按新窗口重排一次")
	foyer.queue_free()
	stage.queue_free()
	await settle()
	print("Workshop fixed house: ",checks," checks, ",failures," failures")
	quit(int(failures>0))

func desk_uid() -> String:
	return preload("res://workshop/core/schema.gd").uid("fixed_house")
