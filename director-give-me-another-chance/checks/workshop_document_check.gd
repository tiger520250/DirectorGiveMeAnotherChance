extends SceneTree
const Document = preload("res://workshop/core/document.gd")
const Schema = preload("res://workshop/core/schema.gd")
var errors := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		push_error(label)

func _initialize() -> void:
	var doc := Document.new()
	var tmp := "user://"+Schema.uid("workshop_test")+".json"
	var legacy := "res://checks/support/fixtures/legacy_last_train.json"
	var initial := FileAccess.get_sha256(legacy)
	var why := doc.open(legacy)
	if why != "":
		push_error("cannot open original: "+why)
		quit(1)
		return
	check(doc.dirty and doc.path=="" and doc.save(legacy,true)!="", "migration should require another path")
	check(initial==FileAccess.get_sha256(legacy), "source changed")
	var act: Dictionary = doc.book.acts.front()
	var start := Schema.find(act.events,act.entry)
	var choice := Schema.find(act.events,start.routes[0].to)
	check(start.routes[0].when.kind=="action" and start.seconds==0 and choice.seconds==15,"timer ran before gate")
	check(choice.routes.map(func(r):return r.when.kind)==["face","voice","timeout"],"lost legacy choices")
	check(doc.save(tmp)=="", "save migrated play")
	var second := Document.new()
	check(second.open(tmp)=="" and second.book.id==doc.book.id,"disk round trip")
	for title in ["新","新戏"]:
		var draft := doc.book.duplicate(true)
		draft.title = title
		doc.commit(draft,"rename")
	doc.undo()
	check(doc.book.title=="最后一班车" and not doc.dirty and not doc.can_undo(),"undo text grouping")
	doc.redo()
	check(doc.book.title=="新戏" and doc.dirty,"redo edit")
	check(doc.save()=="" and doc.book.revision==2,"save twice")
	check(second.save()!="", "overwrote newer revision")
	doc.undo()
	check(doc.book.revision==2 and doc.dirty,"undo lost revision")
	doc.redo()
	check(not doc.dirty,"redo to saved state")
	doc.copy_events(act.id,[start.id,choice.id])
	var added := doc.paste_events(act.id,start.scene)
	var new_act: Dictionary = doc.book.acts[0]
	check(added.size()==2 and Schema.find(new_act.events,added[0]).routes[0].to==added[1],"internal link not copied")
	check(Schema.find(new_act.events,added[1]).routes[1].to==choice.routes[1].to,"lost external exit")
	doc.undo()
	check(not doc.dirty and doc.book.acts[0].events.size()==5,"undo paste")
	var bad := FileAccess.open(tmp,FileAccess.WRITE)
	bad.store_string("{broken")
	bad.close()
	check(doc.open(tmp)!="" and doc.book.title=="新戏", "failed open discarded draft")
	check(Schema.decode('{"version":999}').error!="","unknown version accepted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	print("Workshop document: %d failures" % errors)
	quit(errors)
