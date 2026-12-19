extends SceneTree
const History=preload("res://workshop/core/trial_history.gd")
const S=preload("res://workshop/core/schema.gd")
const N=40

func mark(path:String) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string("ok")
	f.close()

func wait_file(path:String) -> bool:
	var deadline:=Time.get_ticks_msec()+12000
	while not FileAccess.file_exists(path):
		if Time.get_ticks_msec()>deadline or FileAccess.file_exists(path.trim_suffix(".done")+".error"): return false
		OS.delay_msec(3)
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2:
		var book:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
		var mode:String=args[1]
		if mode=="challenger":
			# The owner is a sibling process, not a child of this writer.
			if History.clear(book)==ERR_BUSY: mark(args[0]+".blocked")
			mark(args[0]+".attempted")
			quit()
			return
		if mode=="owner":
			var guard:=History.WriteGuard.new()
			if guard.acquire(ProjectSettings.globalize_path(History._path(book)))!=OK:
				quit(5)
				return
			mark(args[0]+".held")
			# Simulate an interrupted writer without terminating another process.
			var stopped:=wait_file(args[0]+".stop")
			quit(0 if stopped else 6)
			return
		mark(args[0]+mode+".ready")
		if not wait_file(args[0]+".go"):
			quit(2)
			return
		var delta:={}
		delta[mode]={book.acts[0].events[0].routes[0].id:1}
		for i in N:
			var err:=History.accumulate(book,delta,{})
			if err!=OK:
				var detail:=FileAccess.open(args[0]+mode+".error",FileAccess.WRITE)
				detail.store_string(error_string(err)+" at "+str(i))
				detail.close()
				push_error(error_string(err))
				quit(3)
				return
		mark(args[0]+mode+".done")
		quit(0)
		return
	var source:=S.blank()
	var route:=S.route({"kind":"auto"},"@end")
	source.acts[0].events[0].routes=[route]
	var path:="user://"+S.uid("concurrent_trial")+".json"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(source,"",true,true))
	file.close()
	for mode in ["natural","assisted"]:
		var pid:=OS.create_process(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://checks/workshop_concurrent_trial_check.gd","--",path,mode])
		if pid<0:
			quit(4)
			return
	var ok:=wait_file(path+"natural.ready") and wait_file(path+"assisted.ready")
	mark(path+".go")
	ok=ok and wait_file(path+"natural.done") and wait_file(path+"assisted.done")
	if not ok:
		for item in DirAccess.get_files_at("user://"):
			if item.begins_with(path.get_file()) and item.ends_with(".error"): print("writer error: ",item," ",FileAccess.get_file_as_string("user://"+item))
	var report:=History.read(source)
	for mode in ["natural","assisted"]:
		var saved:int=report.get(mode,{}).get(route.id,0)
		print(mode,": ",saved,"/",N)
		ok=ok and saved==N
	if ok:
		var owner:=OS.create_process(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://checks/workshop_concurrent_trial_check.gd","--",path,"owner"])
		ok=owner>0 and wait_file(path+".held")
		var challenger:=OS.create_process(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://checks/workshop_concurrent_trial_check.gd","--",path,"challenger"])
		ok=ok and challenger>0 and wait_file(path+".attempted") and FileAccess.file_exists(path+".blocked")
		print("Sibling writer protected: ",ok)
		var extra:={"natural":{route.id:1}}
		if ok:
			ok=History.accumulate(source,extra,{})==ERR_BUSY and History.clear(source)==ERR_BUSY and History.read(source)==report
			print("Live writer protected: ",ok)
		mark(path+".stop")
		var end:=Time.get_ticks_msec()+4500
		while owner>0 and OS.is_process_running(owner) and Time.get_ticks_msec()<end: OS.delay_msec(4)
		if ok:
			ok=not OS.is_process_running(owner) and History.accumulate(source,extra,{})==OK
			var after:=History.read(source)
			ok=ok and after.natural[route.id]==N+1 and after.assisted[route.id]==N
			print("Abandoned writer recovered: ",ok)
	if ok:
		ok=History.clear(source)==OK and History.read(source).is_empty()
		for suffix in ["","natural.ready","assisted.ready",".go","natural.done","assisted.done",".held",".stop",".attempted",".blocked"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("Concurrent trial history: ",ok)
	quit(0 if ok else 1)
