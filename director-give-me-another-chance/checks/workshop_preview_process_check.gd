extends SceneTree
## Process boundary regression: real Playhouse scene, real workbench receipt polling.
const Desk=preload("res://workshop/ui/workbench.gd")
const Store=preload("res://workshop/core/preview_exchange.gd")
const S=preload("res://workshop/core/schema.gd")
var total:=0
var errors:=0
func _initialize():
	if OS.get_cmdline_user_args().is_empty(): parent_run.call_deferred()
	else: child_run.call_deferred()

func expect(value:bool,label:String):
	total+=1
	if not value:
		errors+=1
		push_error(label)

func child_run():
	if change_scene_to_file("res://workshop/runtime/playhouse.tscn")!=OK: quit(2);return
	await scene_changed
	var host=current_scene
	for i in 18: await physics_frame
	if not host.standalone or not host.play.preview or host.play.book.title!="未保存的排演" or host.play.runner.event_id!="reaction":
		push_error("wrong launch or draft")
		quit(3);return
	host.leave()

func parent_run():
	var desk=Desk.new()
	root.add_child(desk)
	for i in 4: await process_frame
	var draft:Dictionary=desk.doc.book.duplicate(true)
	draft.title="未保存的排演"
	var part:Dictionary=draft.acts[0]
	var second:=S.event(part.scenes[0].id,"听见脚步")
	second.id="reaction"
	second.routes=[S.route({"kind":"timeout","seconds":15},"@end")]
	var route:=S.route({"kind":"auto"},second.id)
	part.events[0].routes=[route]
	part.events.append(second)
	desk.doc.commit(draft)
	desk.preview_origin=desk.doc._digest(desk.doc.book)
	var token:=S.uid("preview")
	var path:="res://workshop/assets/.exchange/"+token+".show.json"
	var folder:=ProjectSettings.globalize_path(path.get_base_dir())
	if DirAccess.make_dir_recursive_absolute(folder)!=OK or Store.write_file(path,{"book":draft,"act":part.id,"cue":"","options":{}})!=OK:
		push_error("ticket write");quit(1);return
	var args:=PackedStringArray(["--headless","--path",ProjectSettings.globalize_path("res://"),"--quit-after","600","--script","res://checks/workshop_preview_process_check.gd","--","--show-ticket="+token])
	var pid:=OS.create_process(OS.get_executable_path(),args)
	if pid<0: push_error("child launch");quit(1);return
	desk.preview_pid=pid
	desk.preview_file=path
	var until:=Time.get_ticks_msec()+25000
	while desk.preview_pid>=0 and Time.get_ticks_msec()<until:
		OS.delay_msec(16)
		await process_frame
	expect(desk.preview_pid<0,"child exit and poll")
	expect(not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".return"),"ticket cleanup")
	expect(desk.doc.dirty and desk.doc.book==draft,"unsaved draft intact")
	var record:Dictionary=desk.reports.get(desk.Practice.fingerprint(draft),{})
	expect(record.get("natural",{}).get(route.id)==1 and record.get("assisted",{}).is_empty(),"natural branch receipt: "+str(record))
	desk.queue_free()
	for i in 3: await process_frame
	print("Workshop preview process: ",total," checks, ",errors," failures")
	quit(int(errors>0))
