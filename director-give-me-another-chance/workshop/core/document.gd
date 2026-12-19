@tool
extends RefCounted
## One editing session. History holds detached documents, never game state.
const Schema = preload("res://workshop/core/schema.gd")
const Fragments = preload("res://workshop/core/fragments.gd")
const MAX_HISTORY := 64
const MAX_HISTORY_BYTES := 33554432
signal changed
var book: Dictionary = Schema.blank()
var path := ""
var source := ""
var dirty := false
var clipboard: Array = []
var _past: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _clean := ""
var _token := ""
var _origin := ""
var _bytes := 0

func _init() -> void:
	_clean = _digest(book)

func _digest(value: Dictionary) -> String:
	return JSON.stringify(value,"",true,true).sha256_text()

func _adopt(value: Dictionary, file: String, converted: bool) -> void:
	book = value.duplicate(true)
	source = file if converted else ""
	path = "" if converted else file
	_clean = "" if converted else _digest(book)
	# Keep res:// intact: exported Android assets live in the APK, not the host filesystem.
	_origin = "" if path.is_empty() else FileAccess.get_sha256(path)
	_past.clear()
	_future.clear()
	_bytes = 0
	_token = ""
	dirty = converted
	changed.emit()

func create(title := "未命名剧本") -> void:
	_adopt(Schema.blank(title),"",false)

func open(file: String) -> String:
	var input := FileAccess.open(file,FileAccess.READ)
	if not input: return "无法读取剧本："+error_string(FileAccess.get_open_error())
	if input.get_length() > Schema.MAX_BYTES: return "剧本超过 8 MiB"
	var decoded := Schema.decode(input.get_as_text())
	input.close()
	if decoded.error != "": return decoded.error
	_adopt(decoded.book,file,decoded.upgraded)
	return ""

func save(file := "", replace := false) -> String:
	if file == "": file = path
	if file.is_empty(): return "请选择另存位置"
	if file.get_extension().to_lower() != "json": return "请使用 .json 剧本文件"
	var dest := ProjectSettings.globalize_path(file).simplify_path()
	if source != "" and dest.nocasecmp_to(ProjectSettings.globalize_path(source).simplify_path()) == 0:
		return "请保留旧稿，另存为新版剧本"
	var candidate := book.duplicate(true)
	candidate.revision = int(candidate.revision)+1
	var text := JSON.stringify(candidate,"  ",false,true)
	var decoded := Schema.decode(text)
	if decoded.error != "": return decoded.error
	var temp := dest+"."+Schema.uid("saving")
	var output := FileAccess.open(temp,FileAccess.WRITE)
	if not output: return "无法写入："+error_string(FileAccess.get_open_error())
	output.store_string(text)
	output.flush()
	var result := output.get_error()
	output.close()
	if result!=OK or FileAccess.get_sha256(temp)!=text.sha256_text():
		DirAccess.remove_absolute(temp)
		return "保存失败："+error_string(result if result!=OK else ERR_FILE_CORRUPT)
	# Acquire only after the temp file is complete. The revision check and
	# replacement must be one operation with respect to other workbenches.
	var guard:=preload("res://workshop/core/write_guard.gd").new()
	var busy:=guard.acquire(dest)
	var issue:=""
	if busy==OK:
		issue=_publish(temp,dest,file,replace)
		guard.release()
	else:
		issue="另一个窗口正在保存，请稍后再试或另存副本" if busy==ERR_BUSY else "保存失败："+error_string(busy)
	if not issue.is_empty():
		DirAccess.remove_absolute(temp)
		return issue
	book = candidate
	path = file
	_origin = text.sha256_text()
	_clean = _digest(book)
	dirty = false
	_token = ""
	changed.emit()
	return ""

func _publish(temp:String,dest:String,file:String,replace:bool) -> String:
	if FileAccess.file_exists(dest) and not replace:
		if file != path: return "目标已存在，请确认覆盖或更换名称"
		if FileAccess.get_sha256(dest) != _origin: return "磁盘上的剧本已修改，请另存或重新打开"
	elif not replace and file==path and not _origin.is_empty() and not FileAccess.file_exists(dest):
		return "原稿已被移动或删除，请另存副本"
	var result:=DirAccess.rename_absolute(temp,dest)
	return "" if result==OK else "保存失败："+error_string(result)

func can_undo() -> bool: return not _past.is_empty()
func can_redo() -> bool: return not _future.is_empty()

func _push() -> void:
	var size := JSON.stringify(book).to_utf8_buffer().size()
	_past.append({"value":book,"size":size})
	_bytes += size
	while _past.size()>1 and (_past.size()>MAX_HISTORY or _bytes>MAX_HISTORY_BYTES):
		_bytes -= int(_past.pop_front().size)

func _swap(next: Dictionary, token := "") -> void:
	next.revision = book.revision
	book = next
	_token = token
	dirty = _digest(book) != _clean
	changed.emit()

# Pass a non-empty token only while editing a single field or dragging one object.
func commit(next: Dictionary, token := "") -> bool:
	if next == book: return false
	Fragments.refresh(next)
	if token == "" or token != _token: _push()
	_future.clear()
	_swap(next.duplicate(true),token)
	return true

func finish_edit() -> void:
	_token = ""

func undo() -> void:
	if not can_undo(): return
	_future.append(book)
	var last: Dictionary = _past.pop_back()
	_bytes -= int(last.size)
	_swap(last.value)

func redo() -> void:
	if not can_redo(): return
	_push()
	_swap(_future.pop_back())

func copy_events(act_id: String, ids: Array) -> int:
	var part := Schema.find(book.acts,act_id)
	clipboard.clear()
	if not part.is_empty():
		for cue in part.events:
			if ids.has(cue.id): clipboard.append(cue.duplicate(true))
	return clipboard.size()

func paste_events(act_id: String, scene_id: String, shift := Vector2(48,64)) -> Array:
	var next := book.duplicate(true)
	var part := Schema.find(next.acts,act_id)
	if part.is_empty() or Schema.find(part.scenes,scene_id).is_empty() or clipboard.is_empty(): return []
	var keys := {}
	for cue in clipboard: keys[cue.id] = Schema.uid("cue")
	for original in clipboard:
		var cue: Dictionary = original.duplicate(true)
		cue.erase("link")
		cue.erase("source")
		cue.id = keys[cue.id]
		cue.scene = scene_id
		cue.pos = [cue.pos[0]+shift.x,cue.pos[1]+shift.y]
		for branch in cue.routes:
			branch.id = Schema.uid("branch")
			branch.to = keys.get(branch.to,branch.to)
		part.events.append(cue)
	commit(next)
	return keys.values()
