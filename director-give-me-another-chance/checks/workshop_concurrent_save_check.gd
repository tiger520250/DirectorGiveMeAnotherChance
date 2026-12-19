extends SceneTree
const Doc=preload("res://workshop/core/document.gd")
const S=preload("res://workshop/core/schema.gd")

func put(file:String,text:String) -> void:
	var stream:=FileAccess.open(file,FileAccess.WRITE)
	stream.store_string(text)
	stream.close()

func ready(file:String) -> bool:
	var until:=Time.get_ticks_msec()+10000
	while not FileAccess.file_exists(file):
		if Time.get_ticks_msec()>=until: return false
		OS.delay_msec(3)
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var doc:=Doc.new()
	if args.size()==2:
		var file:String=args[0]
		var label:String=args[1]
		if doc.open(file)!="": quit(1);return
		var edit:=doc.book.duplicate(true)
		edit.title=label
		doc.commit(edit)
		put(file+label+".ready","ok")
		if not ready(file+".go"): quit(2);return
		var error:=doc.save()
		var status:="winner" if error.is_empty() else "unexpected: "+error
		if error.contains("另存") and doc.dirty and doc.book.title==label:
			if doc.save(file+label+".json")=="": status="copy"
		put(file+label+".result",status)
		quit()
		return
	var file:="user://"+S.uid("write_race")+".json"
	if doc.save(file)!="": quit(3);return
	for label in ["red","blue"]:
		var pid:=OS.create_process(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://checks/workshop_concurrent_save_check.gd","--",file,label])
		if pid<=0: quit(4);return
	if not ready(file+"red.ready") or not ready(file+"blue.ready"): quit(5);return
	put(file+".go","ok")
	if not ready(file+"red.result") or not ready(file+"blue.result"): quit(6);return
	var first:=FileAccess.get_file_as_string(file+"red.result")
	var second:=FileAccess.get_file_as_string(file+"blue.result")
	var win:="red" if first=="winner" else "blue"
	var copy:="blue" if win=="red" else "red"
	var ok:=[first,second].count("winner")==1 and [first,second].count("copy")==1
	ok=ok and doc.open(file)=="" and doc.book.title==win and doc.book.revision==2
	ok=ok and doc.open(file+copy+".json")=="" and doc.book.title==copy and doc.book.revision==2
	if ok:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(doc.path))
		var edit:=doc.book.duplicate(true)
		edit.title="draft"
		doc.commit(edit)
		ok=doc.save().contains("另存") and doc.dirty and not FileAccess.file_exists(doc.path)
	if ok:
		for suffix in ["",".go","red.ready","blue.ready","red.result","blue.result"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file+suffix))
	print("Concurrent documents: ",ok," ",first," / ",second)
	quit(int(not ok))
