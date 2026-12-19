@tool
extends Node
## Runs the same studio against a live actor outside the editor's @tool tree.
signal overlay_changed(active: bool)
signal received(asset: Dictionary, book_id: String, route: String)
signal notice(message: String, problem: bool)
const Schema = preload("res://workshop/core/schema.gd")
const Storage = preload("res://plays/workshop/story.gd")
var ticket := ""
var book_id := ""
var route_id := ""
var child_pid := -1
var _timer := 0.0
var _layer: CanvasLayer

func _ready() -> void:
	set_process(false)

func request(asset: Dictionary, book: String, route := "") -> void:
	if not ticket.is_empty() or is_instance_valid(_layer):
		notice.emit("请先保存或取消正在编辑的素材",true)
		return
	book_id = book
	route_id = route
	var base: String="res://workshop/assets/record_studio" if asset.kind=="recording" else "res://workshop/assets/studio"
	if not Engine.is_editor_hint():
		var panel = load(base+".gd").new()
		_layer = CanvasLayer.new()
		_layer.layer = 80
		add_child(_layer)
		_layer.add_child(panel)
		overlay_changed.emit(true)
		panel.saved.connect(_return)
		panel.cancelled.connect(_return.bind({}))
		panel.edit(asset.duplicate(true))
		return
	ticket = Schema.uid("edit")
	var folder := ProjectSettings.globalize_path(_base().get_base_dir())
	if DirAccess.make_dir_recursive_absolute(folder) != OK or Storage.write_file(_base()+".in.json",asset)!=OK:
		ticket = ""
		notice.emit("无法写入临时素材",true)
		return
	child_pid = OS.create_process(OS.get_executable_path(), PackedStringArray(["--path",ProjectSettings.globalize_path("res://"),base+".tscn","--","--asset-ticket="+ticket]))
	if child_pid < 0:
		_cleanup()
		notice.emit("无法启动演员编辑窗口",true)
		return
	set_process(true)
	notice.emit("素材窗口已启动，保存后会回到当前作品",false)

func _base() -> String:
	return "res://workshop/assets/.exchange/"+ticket

func _process(delta: float) -> void:
	_timer += delta
	if _timer < 0.25 or ticket == "": return
	_timer = 0.0
	var result_path := _base()+".out.json"
	if not FileAccess.file_exists(result_path) and OS.is_process_running(child_pid): return
	var result := preload("res://workshop/core/preview_exchange.gd").read_file(result_path) if FileAccess.file_exists(result_path) else {}
	_cleanup()
	if result.get("status")=="cancelled": _return({})
	elif result.get("status")=="saved" and result.get("asset") is Dictionary: _return(result.asset)
	else: notice.emit("素材窗口已关闭，未收到保存结果",true)

func _cleanup() -> void:
	set_process(false)
	if ticket.is_empty(): return
	for ext in [".in.json",".out.json"]:
		var file: String = _base()+ext
		if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	ticket = ""
	child_pid = -1

func _return(asset: Dictionary) -> void:
	if is_instance_valid(_layer):
		_layer.queue_free()
		_layer = null
		overlay_changed.emit(false)
	if asset.is_empty(): notice.emit("取消编辑，原素材未改动",false)
	else: received.emit(asset,book_id,route_id)
