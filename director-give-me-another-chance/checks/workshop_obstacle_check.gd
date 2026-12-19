extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const Desk=preload("res://workshop/ui/workbench.gd")
const House=preload("res://workshop/runtime/playhouse.tscn")
const Package=preload("res://workshop/core/package.gd")
var count:=0
var failed:=0
func expect(ok:bool,label:String):
	count+=1
	if not ok:
		failed+=1
		push_error(label)
func frames(n:int):
	for i in n: await physics_frame
func _initialize(): run.call_deferred()
func run():
	var decoded=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/obstacle_race.json"))
	if decoded.error!="": push_error(decoded.error);quit(1);return
	var packed:=Package.pack_book(decoded.book)
	if packed.error!="": push_error(packed.error);quit(1);return
	var unpacked:=Package.unpack_book(packed.bytes)
	if unpacked.error!="": push_error(unpacked.error);quit(1);return
	for preview in [true,false]:
		var house=House.instantiate()
		root.add_child(house)
		var error:String=house.launch(unpacked.book,preview)
		if error!="":push_error(error);quit(1);return
		var p=house.play
		var body=p.stage.body
		p.stage.sound.enabled=false
		await frames(15)
		expect(p.race_start.waiting and p.runner.total_elapsed==0 and p.runner.show_limit==180,"countdown and clock")
		expect(p.finish_line.finish_x==4210 and p.finish_line.racers.size()==1 and p.ensemble.actors.size()==1,"single racer")
		expect(p.personal.has("water") and p.items.water.visible,"personal water cup")
		expect(p.entry.challenges.gates.size()==3 and p.entry.spec.x==3240 and p.entry.beams.rows[0].x==3960,"five obstacles")
		expect(body.wall.x==1020 and is_equal_approx(body.controls[10].x,500.0),"start and first gate "+str([body.wall.x,body.controls[10]]))
		await frames(181)
		expect(not p.runner.finished and p.runner.total_elapsed>0 and p.stage.can_pose(),"running")
		expect(p.stage.buttons().has("talk") and p.stage.buttons().has("face"),"race controls")
		if not preview and OS.get_cmdline_user_args().has("--capture"):
			await RenderingServer.frame_post_draw
			expect(root.get_texture().get_image().save_png("user://obstacle_start.png")==OK,"capture")
		# 单独检查各区提示；移动测试样本不等同于手动通关。
		var origin:Vector2=body.controls[body.HIP]
		for pair in [[700,"微笑"],[1500,"平展双臂"],[2250,"让路我来了"],[3000,"铜环"],[3710,"低梁"],[4100,"终点"]]:
			body.controls[body.HIP]=Vector2(pair[0],origin.y)
			expect(p.task_caption().contains(pair[1]),"guide "+str(pair)+" "+p.task_caption())
		body.controls[body.HIP]=origin
		house.queue_free()
		await frames(5)
	print("Workshop obstacle: ",count," checks, ",failed," failures")
	quit(int(failed>0))
