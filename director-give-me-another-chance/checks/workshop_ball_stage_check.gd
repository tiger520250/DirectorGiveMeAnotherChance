extends SceneTree
const House=preload("res://workshop/runtime/playhouse.tscn")
const Schema=preload("res://workshop/core/schema.gd")
const Casting=preload("res://workshop/core/casting.gd")
var checks:=0
var errors:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
const Bridge=preload("res://workshop/runtime/pose_bridge.gd")
const Boards=preload("res://workshop/assets/catalog.gd")
const Dance=preload("res://plays/ballroom.gd")
func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/silent_ball.json")).book
	for side in 2:
		var house=House.instantiate()
		root.add_child(house)
		var key:String=book.roles[side].id
		var other:String=book.roles[1-side].id
		var err:String=house.launch(book,false,"","",{"role":key})
		if err!="": push_error(err);quit(1);return
		var p=house.play
		p.stage.sound.enabled=false
		for i in Dance.SILENT.size():
			var cue:String="beat_"+str(i+1)
			var pair=Dance.SILENT[i][2]
			var actor=p.ensemble.actors[other]
			var remote=Schema.find(book.assets,"move_"+str(pair[1-side]))
			var asset=Schema.find(book.assets,"move_"+str(pair[side]))
			await frames(85)
			expect(p.pose_card.id==asset.id and not p.pose_card.score.is_empty(),"local target cue")
			if side==0 and i==0 and OS.get_cmdline_user_args().has("--capture"):
				await RenderingServer.frame_post_draw
				var path=ProjectSettings.globalize_path("user://workshop_ball_card.png")
				expect(root.get_texture().get_image().save_png(path)==OK,"save picture")
				print("CAP ",path)
			var score=p.Scorer.evaluate(remote,actor)
			expect(score.matched,"substitute "+str([other,cue,remote.id,score,actor.fallen]))
			var target=Boards.expand(asset)
			var problem=Bridge.apply(p.stage.body,target,book.acts[0].opening.actors[side].x)
			expect(problem=="",problem)
			await frames(55)
			expect(p.runner.event_id!=cue and p.runner.variables.hits==i+1,"pair "+str([cue,p.runner.event_id,p.Scorer.evaluate(asset,p.stage.body),p.Scorer.evaluate(remote,actor)]))
			if p.runner.event_id==cue: break
		expect(p.runner.event_id=="perfect","full run "+key+" "+p.runner.event_id)
		house.queue_free()
		await frames(4)
	print("Workshop dance stage: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
