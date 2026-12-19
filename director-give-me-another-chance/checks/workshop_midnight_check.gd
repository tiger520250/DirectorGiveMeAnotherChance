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
const Speech=preload("res://actors/speech.gd")
const Audit=preload("res://workshop/core/diagnostics.gd")
func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/midnight_ball.json")).book
	var audit=Audit.new()
	audit.scan(book)
	expect(audit.errors==0,"references "+str(audit.rows).left(600))
	var requested=OS.get_cmdline_user_args()
	for side in 2:
		var key:String=book.roles[side].id
		if requested.size()>0 and key not in requested: continue
		var other:String=book.roles[1-side].id
		var house=House.instantiate()
		root.add_child(house)
		var err:String=house.launch(book,false,"","",{"role":key})
		if err!="": push_error(err);quit(1);return
		var p=house.play
		p.stage.sound.enabled=false
		for i in Dance.MIDNIGHT.size():
			var beat=Dance.MIDNIGHT[i]
			var cue:String="beat_"+str(i+1)
			var actor=p.ensemble.actors[other]
			var remote=Schema.find(book.assets,"move_"+str(beat[2][1-side]))
			var asset=Schema.find(book.assets,"move_"+str(beat[2][side]))
			expect(p.runner.event_id==cue and Schema.find(book.acts[0].events,cue).seconds==beat[1],"original beat duration: "+cue)
			if beat.size()>4:
				var line=Schema.find(book.assets,"line_"+str(i+1)+"_"+key)
				var speech=Speech.new()
				speech.use_script([line.data],{})
				for word in beat[4][side].split(" "): expect(speech.choose(word),"available word "+word)
				speech.choices()
				p.accept_line(key,line.id,speech,{})
				await frames(3)
				expect(p.runner.directions(key).has("voice"),"selection is not speech")
				speech.spoken=speech.words.size()
				p.accept_line(key,line.id,speech,{})
				await frames(3)
				expect(not p.runner.directions(key).has("voice") and not p.runner.directions(key).has("action"),"wait for second speaker")
				for f in 150:
					if p.runner.directions(key).has("action"): break
					await physics_frame
				expect(p.runner.directions(key).has("action"),"both lines completed "+cue)
			await frames(70)
			var score=p.Scorer.evaluate(remote,actor)
			expect(score.matched,"substitute "+str([other,cue,remote.id,score,actor.fallen,actor.contacts]))
			if beat.size()>3:
				if beat[3][side]!="": p._restore_face(Boards.official("face",beat[3][side]).face,p.stage.body)
				if beat[3][1-side]!="": expect(actor.rig.expression.matches_expression(beat[3][1-side]),"substitute expression: "+cue+" "+actor.rig.expression.expression_name())
			var problem=Bridge.apply(p.stage.body,Boards.expand(asset),book.acts[0].opening.actors[side].x)
			expect(problem=="",problem)
			await frames(43)
			expect(p.runner.event_id==cue,"full hold required "+cue)
			await frames(27)
			expect(p.runner.variables.hits==i+1,"pair "+str([cue,p.runner.event_id,p.Scorer.evaluate(asset,p.stage.body),p.Scorer.evaluate(remote,actor),actor.rig.expression.expression_name(),p.stage.body.rig.expression.expression_name()]))
			if p.runner.event_id==cue: break
		expect(p.runner.event_id=="perfect","full run "+key+" "+p.runner.event_id)
		house.queue_free()
		await frames(4)
	print("Workshop midnight: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
