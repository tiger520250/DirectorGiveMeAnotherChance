extends "res://checks/workshop_wires_check.gd"

func finger(at:Vector2,down:bool,cancel:=false):
	var touch:=InputEventScreenTouch.new()
	touch.pressed=down
	touch.index=2
	touch.position=at
	touch.canceled=cancel
	root.push_input(touch,true)

func run():
	desk=Desk.new()
	desk.local_library=Library.new("user://arrangement_preview")
	root.add_child(desk)
	desk.local_library.refresh()
	check(desk.local_library.open("last_cup",desk.doc)=="","示范剧本")
	desk.act_id=desk.doc.book.entry
	await settle()
	desk._switch_view(true)
	await settle(36)
	var plan=desk.layout_view
	var stage=plan.opening
	var actor=stage.actors[0].role
	var cup=stage.props.filter(func(item):return item.kind=="Cup")[0]
	var desk_prop=stage.props.filter(func(item):return item.kind=="Desk")[0]
	check(desk.tray.visible and desk.tray.get_child_count()==6,"常驻道具架")
	print("stage ",plan.size," tray ",desk.tray.get_global_rect()," right ",desk.props.size," room ",desk.props.get_parent().size)
	await capture("stage")
	await click(plan.global_position+plan.origin()+Vector2(cup.x,cup.y)*plan.fit())
	check(desk.layout_key==cup.id and desk.drawer_label.text==cup.name,"书桌上选中小道具")
	await capture("cup")
	check(await tap_option("放到地上"),"落地快捷键")
	check(plan.opening.props.any(func(item):return item.id==cup.id and item.y==652.5),"杯底落地")
	check(await tap_option("放上书桌"),"放桌上快捷键")
	check(plan.opening.props.any(func(item):return item.id==cup.id and item.y==desk_prop.y-128.5),"杯底在桌面")
	await click(plan.global_position+plan.origin()+Vector2(752,312)*plan.fit())
	check(desk.layout_key==actor,"演员属性")
	await capture("actor")
	await click(plan.global_position+plan.origin()+Vector2(330,320)*plan.fit())
	check(desk.layout_key=="" and desk.drawer_label.text=="布置舞台","点空白回全场")
	var desk_pos:Vector2=plan.global_position+plan.origin()+Vector2(desk_prop.x,desk_prop.y)*plan.fit()
	var before:float=plan.opening.props.filter(func(prop):return prop.id==cup.id)[0].x
	await drag(desk_pos,desk_pos+Vector2(118,0)*plan.fit())
	var current:Dictionary=plan.opening.props.filter(func(prop):return prop.id==cup.id)[0]
	check(absf(current.x-before-118)<2,"书桌上的水杯跟随移动")
	desk.doc.undo()
	await settle()
	check(plan.opening.props.any(func(prop):return prop.id==cup.id and prop.x==before),"一次撤销桌子和杯子")
	var count:int=plan.opening.props.size()
	var start:Vector2=desk.tray.get_node("Letter").get_global_rect().get_center()
	var target:=Vector2(439,564)
	await drag(start,plan.global_position+plan.origin()+target*plan.fit())
	var item:Dictionary=plan.opening.props.back()
	check(plan.opening.props.size()==count+1 and item.kind=="Letter" and Vector2(item.x,item.y).distance_to(target)<3,"从架子拖入信封")
	await capture("letter")
	desk.doc.undo()
	await settle()
	check(plan.opening.props.size()==count and desk.layout_key=="","一次撤销清掉新道具与失效选中")
	await drag(start,desk.header.get_global_rect().get_center())
	check(plan.opening.props.size()==count,"松手在舞台外不添加")
	await click(desk.tray.get_node("Chair").get_global_rect().get_center())
	check(plan.opening.props.size()==count+1 and plan.opening.props.back().kind=="Chair","点取加入一把椅子")
	var ring_at:Vector2=desk.tray.get_node("Ring").get_global_rect().get_center()
	finger(ring_at,true)
	await settle(2)
	finger(ring_at,false)
	await settle()
	check(plan.opening.props.size()==count+2 and plan.opening.props.back().kind=="Ring","触摸点取一枚戒指")
	var n:int=plan.opening.props.size()
	for cancel in [true,false]:
		finger(start,true)
		await settle(2)
		var motion:=InputEventScreenDrag.new()
		motion.position=plan.global_position+plan.origin()+target*plan.fit()
		motion.index=2
		root.push_input(motion,true)
		await settle(2)
		finger(motion.position,false,cancel)
		await settle()
		check(plan.opening.props.size()==n+(0 if cancel else 1) and plan._sample=="","触摸拖入或取消："+str(cancel))
	desk._choose_object("")
	await settle()
	check(await tap_option("拱窗厅") and plan.opening.get("scenery",[])==["hall"],"单屏点景片换布景")
	check(await tap_option("月光") and plan.opening.light=="blue","切换灯光")
	desk._choose_object(actor)
	await settle()
	var draft:=desk.doc.book.duplicate(true)
	draft.acts[0].opening.actors[0].skin="velvet"
	desk.doc.commit(draft)
	await settle()
	for kind in ["face","action"]:
		check(await tap_option("＋ 做表情" if kind=="face" else "＋ 摆动作"),"直接进入演员素材编辑器")
		check(is_instance_valid(desk.studio._layer),"素材编辑器已打开")
		desk.studio._return({"id":"stage_"+kind,"name":"示范","kind":kind,"data":{"builtin":"smile" if kind=="face" else "raise"}})
		await settle()
		check(plan.opening.actors[0][kind]=="stage_"+kind,"保存后直接选用")
	await settle()
	var stamp=plan._cast[actor]
	check(stamp.skin==stamp.Skins[1] and stamp.points[0].y<stamp.points[8].y and is_equal_approx(stamp.face.lip_mid.y,0.78),"戏服、动作、表情一起预览")
	await capture("greet")
	desk.queue_free()
	await settle()
	print("Workshop arrangement: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
