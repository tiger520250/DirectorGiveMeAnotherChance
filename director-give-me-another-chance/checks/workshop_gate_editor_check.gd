extends "res://checks/workshop_wires_check.gd"
const Package=preload("res://workshop/core/package.gd")
const Uses=preload("res://workshop/core/asset_uses.gd")

func press(b:Button):
	var area:ScrollContainer=desk.props.get_parent()
	area.ensure_control_visible(b)
	await settle(4)
	await click(b.get_global_rect().get_center())

func run():
	desk=Desk.new()
	desk.local_library=Library.new("user://gate_print_preview")
	root.add_child(desk)
	desk.local_library.refresh()
	check(desk.local_library.open("last_cup",desk.doc)=="","示范剧本")
	desk.act_id=desk.doc.book.entry
	await settle()
	desk._switch_view(true)
	await settle(32)
	var plan=desk.layout_view
	var initial=plan.origin()
	var start:Vector2=plan.global_position+initial+Vector2(330,270)*plan.fit()
	var delta:=Vector2(63,-54)
	await drag(start,start+delta)
	check((plan.origin()-initial).distance_to(Vector2(delta.x,0))<1.0 and not desk.doc.dirty,"原始倍率下台板锁定、横向平移不修改作品")
	var point:=Vector2(752,360)
	var focus:Vector2=plan.origin()+point*plan.fit()
	var wheel:=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_UP
	wheel.pressed=true
	wheel.position=plan.global_position+focus
	root.push_input(wheel,true)
	var wheel_up=wheel.duplicate()
	wheel_up.pressed=false
	root.push_input(wheel_up,true)
	await settle()
	check(plan.zoom_factor>1 and focus.distance_to(plan.origin()+point*plan.fit())<1,"缩放保持鼠标下的舞台位置")
	var cast=plan.opening.actors[0]
	var old:float=cast.x
	var camera=plan.origin()
	await drag(plan.global_position+focus,plan.global_position+focus+Vector2(70,0)*plan.fit())
	check(absf(plan.opening.actors[0].x-old-70)<2 and plan.origin().distance_to(camera)<1,"缩放后演员拾取、拖动与镜头保持")
	desk.doc.undo()
	await settle()
	var wide=desk.stage_strip.get_node("Wide")
	var width=plan.size.x
	await click(wide.get_global_rect().get_center())
	check(plan.size.x>width and not desk.adaptive.panes[0].visible and not desk.adaptive.panes[2].visible,"铺开视图")
	await capture("pan")
	await click(wide.get_global_rect().get_center())
	plan.reset_view()
	await settle()
	check(plan.origin().distance_to(initial)<1 and plan.zoom_factor==1,"复位")
	desk._add_challenge()
	await settle(20)
	var assets_count=desk.doc.book.assets.size()
	var first=desk.props.find_child("Goal0",true,false)
	if first==null: push_error("无挑战要求");quit(1);return
	await press(first)
	await capture("gate-choices")
	var pose=desk.props.find_child("Pick_invert",true,false)
	if pose==null: push_error("无内置动作");quit(1);return
	await press(pose)
	var gate=plan.opening.gates[0]
	check(desk.Schema.find(desk.doc.book.assets,gate.ref).data.builtin=="invert" and desk.doc.book.assets.size()==assets_count+1,"仅带入选中动作")
	check(await tap_option("＋ 下一步") and await tap_option("表情"),"追加表情")
	await capture("gate-faces")
	await press(desk.props.find_child("Pick_微笑",true,false))
	check(await tap_option("＋ 下一步"),"追加动作")
	await press(desk.props.find_child("Pick_knight",true,false))
	gate=plan.opening.gates[0]
	var ids=desk.Challenges.refs(gate)
	check(ids.size()==3 and Uses.collect(desk.doc.book,ids[1]).size()==1,"后续要求引用追踪")
	await capture("gate-steps")
	var packed=Package.pack_book(desk.doc.book)
	check(packed.error=="","打包完整挑战："+packed.error)
	if packed.error=="": check(desk.Challenges.refs(Package.unpack_book(packed.bytes).book.acts[0].opening.gates[0])==ids,"打包往返顺序")
	for invalid in [["gone"],[123],"bad",range(13)]:
		var copy=desk.doc.book.duplicate(true)
		copy.acts[0].opening.gates[0].extra_refs=invalid
		check(Package.pack_book(copy).error!="","拒绝错误后续要求")
	await tap_option("↑")
	check(plan.opening.gates[0].ref==ids[1],"上移")
	await tap_option("×")
	check(desk.Challenges.refs(plan.opening.gates[0])==[ids[0],ids[2]],"移除")
	desk.doc.undo()
	await settle()
	check(plan.opening.gates[0].ref==ids[1],"撤销移除")
	check(await tap_option("＋ 下一步") and await tap_option("＋ 摆动作"),"从门直接摆动作")
	desk.studio._return({"id":"own_pose","name":"新造型","kind":"action","data":{"builtin":"fan"}})
	await settle()
	check(desk.Challenges.refs(plan.opening.gates[0]).back()=="own_pose","自定义动作保存到指定步骤")
	desk.doc.create()
	await settle()
	desk._switch_view(true)
	desk._add_challenge()
	await settle()
	await press(desk.props.find_child("Goal0",true,false))
	await press(desk.props.find_child("Pick_solo",true,false))
	check(desk.doc.book.assets.size()==1 and desk.doc.book.assets[0].data.builtin=="solo","空白剧本可直接用单手倒立")
	check(await tap_option("＋ 下一步") and await tap_option("口令"),"追加口令")
	var edit=desk.props.find_children("*","LineEdit",true,false)[0]
	edit.text="让我 过去"
	await tap_option("采用")
	check(desk.doc.book.assets.back().data.get("words")==["让我","过去"] and plan.opening.gates[0].extra_refs.back()==desk.doc.book.assets.back().id,"输入口令自动入库并引用")
	desk.queue_free()
	await settle()
	print("Workshop gate editor: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
