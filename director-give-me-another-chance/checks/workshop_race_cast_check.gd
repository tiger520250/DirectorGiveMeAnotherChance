extends SceneTree
const House=preload("res://workshop/runtime/playhouse.tscn")
const Schema=preload("res://workshop/core/schema.gd")
const Casting=preload("res://workshop/core/casting.gd")
const Opening=preload("res://workshop/core/opening.gd")
var checks:=0
var errors:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
func _initialize(): run.call_deferred()
func run():
	var book:Dictionary=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/duet.json")).book
	book.mode="race"
	book.roles[1].substitute=false
	book.roles.append({"id":"judge","name":"裁判","control":"npc","substitute":false})
	var a:Dictionary=book.acts[0].opening
	a.actors.append(Schema.actor("judge",1100))
	var letter:=Opening.default_item("Letter","note",650)
	letter.bag="right"
	var cup:=Opening.default_item("Cup","water",450)
	cup.owner="left"
	var box:=Opening.default_item("Crate","box",760)
	Opening._set_grips(box,[{"role":"left","hand":1},{"role":"right","hand":0}])
	a.props=[letter,cup,box]
	var route:Dictionary=book.acts[0].events[0].routes[0]
	route.when.kind="each"
	route.to="@end"
	route.winners=["left","right"]
	var original:=book.duplicate(true)
	expect(Casting.solo(book).size()==2,"either lane available")
	for key in ["left","right"]:
		for preview in [false,true]:
			var house=House.instantiate()
			root.add_child(house)
			var err:String=house.launch(book,preview,"","",{"role":key})
			if err!="": push_error(err);quit(1);return
			var p=house.play
			p.stage.sound.enabled=false
			for retry in [false,true]:
				if retry: p.retry()
				for n in 5: await physics_frame
				expect(p.ensemble.actors.size()==2 and p.ensemble.actors.has("judge") and p.ensemble.actors.has(key),"real entrant + judge")
				expect(p.understudy.slots.is_empty(),"no understudy")
				expect(p.items.has("note")== (key=="right") and p.items.has("water")== (key=="left"),"only present belongings")
				expect(p.items.has("box") and not p.items.box.lifted(),"incomplete co-lift stays on floor")
				expect(p.opening.errors.is_empty() and book==original,"valid retry and clean source")
			for n in 40: p.runner.advance(1.0/60.0,[{"kind":"action","ref":"wave","role":key}])
			expect(p.runner.finished and p.runner.winners==[key],"each and winners use actual entrants: "+str(p.runner.winners))
			house.queue_free()
			await process_frame
	var two:=book.duplicate(true)
	Casting.seat_competitors(two,"left","right")
	expect(two==original,"network peers keep initial belongings")
	var exchange=preload("res://workshop/runtime/book_exchange.gd").new(true)
	exchange.book=book.duplicate(true)
	exchange.book.roles.append({"id":"third","name":"第三位","control":"player","substitute":false})
	exchange.phase="ready"
	exchange.cast=["left","right"]
	exchange.prepared=[true,true]
	expect(exchange.can_start(),"two people can race without third competitor")
	exchange.book.mode="coop"
	expect(not exchange.can_start(),"required teammate missing")
	book.min_players=2
	expect(Casting.solo(book).is_empty(),"respect required minimum")
	print("Workshop race casting: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
