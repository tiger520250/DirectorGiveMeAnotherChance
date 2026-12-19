extends SceneTree
const Schema=preload("res://workshop/core/schema.gd")
const Original=preload("res://plays/ballroom.gd")
const Runner=preload("res://workshop/runtime/runner.gd")
const Diagnostics=preload("res://workshop/core/diagnostics.gd")
var failures:=0
var count:=0
func expect(ok:bool,message:String):
	count+=1
	if not ok:
		failures+=1
		push_error(message)
func _initialize():
	var decoded=Schema.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/silent_ball.json"))
	if not decoded.has("book"): push_error(str(decoded));quit(1);return
	var book:Dictionary=decoded.book
	var issues=Diagnostics.new().scan(book)
	expect(issues.is_empty(),"validation: "+str(issues).left(900))
	for skip in [-1,2,99]:
		var show=Runner.new(false)
		show.start(book)
		for i in Original.SILENT.size():
			var beat=Original.SILENT[i]
			var cue=Schema.find(book.acts[0].events,show.event_id)
			expect(cue.get("seconds")==beat[1] and cue.get("prompt")==beat[0],"duration or cue "+str(i))
			var pair=[]
			for side in 2:
				var id="move_"+str(beat[2][side])
				expect(Schema.find(book.assets,id).data.builtin==str(beat[2][side]),"references original board")
				pair.append({"kind":"action","role":book.roles[side].id,"ref":id})
			show.advance(0.8,[pair[0]])
			show.advance(0.8,[pair[1]])
			show.advance(0.64,pair)
			expect(show.event_id==cue.get("id"),"no staggered pass")
			if skip==i or skip==99: show.advance(float(beat[1])-2.24,[])
			else: show.advance(0.01,pair)
			expect(show.variables["missed_"+str(i+1)]==(skip==i or skip==99),"accurate missed beat")
			show.advance(0.02,[])
		show.advance(0.02,[])
		expect(show.variables.hits==(6 if skip<0 else (0 if skip==99 else 5)),"hit count")
		expect(show.event_id==("perfect" if skip<0 else "curtain"),"ending: "+show.event_id)
		show.advance(3,[])
		expect(show.finished and show.result=="end","all paths finish")
	print("Workshop dance: ",count," checks, ",failures," failures")
	quit(1 if failures else 0)
