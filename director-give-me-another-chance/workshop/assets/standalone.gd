extends Control
## 插件用 -- --asset-ticket=<唯一标识>；插件先创建 res://workshop/assets/.exchange/，写入 <票号>.in.json。
const Studio = preload("res://workshop/assets/studio.gd")
const Legacy = preload("res://plays/workshop/story.gd")
var output := ""
var studio := Studio.new()

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := "face" if "--face" in args else "action"
	var asset := {"id":"","kind":kind,"name":"新表情" if kind=="face" else "新动作","data":{}}
	for arg in args:
		if not arg.begins_with("--asset-ticket="): continue
		var ticket := arg.trim_prefix("--asset-ticket=")
		if not ticket.is_valid_ascii_identifier() or ticket.length()>80:
			get_tree().quit(2)
			return
		var base := "res://workshop/assets/.exchange/"+ticket
		output = base+".out.json"
		asset = Legacy.read_file(base+".in.json")
		if FileAccess.file_exists(output) or asset.get("kind") not in ["action","face"] or not asset.get("name") is String or not asset.get("id") is String or not asset.get("data") is Dictionary:
			get_tree().quit(2)
			return
		break
	get_tree().auto_accept_quit = false
	add_child(studio)
	studio.saved.connect(func(data): _finish({"status":"saved","asset":data}))
	studio.cancelled.connect(func(): _finish({"status":"cancelled"}))
	studio.edit(asset)

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST: _finish({"status":"cancelled"})

func _finish(result: Dictionary) -> void:
	if output.is_empty() and result.status=="saved":
		output = "user://workshop_asset_"+Studio.Schema.uid("demo")+".out.json"
	if not output.is_empty():
		if Legacy.write_file(output,result)!=OK:
			studio.hint.text = "未能写入素材，请检查目录权限与可用空间后重试"
			if result.status=="cancelled": get_tree().quit(3)
			return
		print(ProjectSettings.globalize_path(output))
	get_tree().quit()
