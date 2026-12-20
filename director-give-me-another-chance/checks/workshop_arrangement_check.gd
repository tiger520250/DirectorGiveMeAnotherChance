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
	check(desk.tray.visible and desk.tray.get_child_count()==desk.tray.Registry.BUILTINS.size()+1,"常驻道具架")
	print("stage ",plan.size," tray ",desk.tray.get_global_rect()," right ",desk.props.size," room ",desk.props.get_parent().size)
	await capture("stage")
	for category in 3:
		desk.tray.category.select(category+1)
		desk.tray.category.item_selected.emit(category+1)
		await settle()
		for data in desk.tray.Registry.BUILTINS:
			check(desk.tray.get_node(data.kind).visible==(data.category==category),"道具分类 "+data.title)
	desk.tray.category.select(0)
	desk.tray.category.item_selected.emit(0)
	await settle(35)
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
	desk._add_area()
	await settle()
	var zone:Dictionary=plan.opening.areas.back().duplicate()
	var handle:Vector2=plan.global_position+plan._handles[Vector2.RIGHT]
	await drag(handle,handle+Vector2(80,0)*plan.fit())
	var resized:Dictionary=plan.opening.areas.back()
	check(absf(resized.w-zone.w-80)<=2 and resized.x-resized.w/2==zone.x-zone.w/2,"拉右边只移动右边界")
	desk.doc.undo()
	await settle()
	check(plan.opening.areas.back()==zone,"撤销一次恢复判定框")
	mouse(handle,true)
	move(handle-Vector2(500,0),true)
	check(plan._resized.size.x==40,"拖过对边时保留最小宽度")
	check(desk.step_back(),"返回键取消拖动")
	mouse(handle,false)
	await settle()
	check(plan.opening.areas.back()==zone,"取消不写入草稿")
	check(plan._snap("Cup",Vector2(302,649)).y==652.5,"杯底接近台板自动对齐")
	desk._toggle_rack()
	desk._toggle_guides()
	await settle()
	var original:=desk.doc.book.duplicate(true)
	check(plan.clean and plan._handles.is_empty() and not desk.tray.visible,"净景隐藏控制点和道具架")
	var center:Vector2=plan.global_position+plan.origin()+Vector2(zone.x,zone.y)*plan.fit()
	await drag(center,center+Vector2(50,0))
	check(desk.doc.book==original and desk.step_back() and not desk.tray.visible,"净景不写入剧本，退出还原收起状态")
	desk._toggle_rack()
	await settle()
	var first:=InputEventScreenTouch.new()
	first.index=5
	first.position=Vector2(310,351)
	first.pressed=true
	var second:=first.duplicate() as InputEventScreenTouch
	second.index=7
	second.position.x+=120
	plan._gui_input(first)
	plan._gui_input(second)
	var stretch:=InputEventScreenDrag.new()
	stretch.index=7
	stretch.position=second.position+Vector2(60,0)
	plan._gui_input(stretch)
	for touch in [first,second]:
		touch.pressed=false
		plan._gui_input(touch)
	check(is_equal_approx(plan.zoom_factor,1.5) and not plan._pinch and plan._pointer==-2 and desk.doc.book==original,"双指缩放后没有残留拖动")
	plan.reset_view()
	var overlap:Vector2=plan.global_position+plan.origin()+Vector2(zone.x,zone.y)*plan.fit()
	desk._add_item("Ring",Vector2(zone.x,zone.y))
	await settle()
	var snapshot:=desk.doc.book.duplicate(true)
	mouse(overlap,true)
	await settle(40)
	mouse(overlap,false)
	check(plan._overlap.visible and plan._layers.get_child_count()>=2,"长按重叠处弹出层列表")
	for choice in plan._layers.get_children():
		if choice.text.contains(zone.name):
			choice.pressed.emit()
			break
	check(not plan._overlap.visible and desk.layout_key==zone.id and desk.doc.book==snapshot,"选中下层判定区而不移动道具")
	desk._resize_stage("3")
	await settle()
	await click(plan._map.global_position+Vector2(30,15))
	check(plan.expanded_map,"多屏舞台打开全览")
	await click(plan._map.global_position+Vector2(plan._map.size.x-18,20))
	check(plan.offset_x==3008 and desk.step_back() and not plan.expanded_map,"全览点击末屏并返回")
	desk.queue_free()
	await settle()
	print("Workshop arrangement: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
