@tool
extends RefCounted
const Schema = preload("res://workshop/core/schema.gd")
const LIMIT := Schema.MAX_BYTES + 4096

static func write_file(path: String, data: Dictionary) -> Error:
	var bytes := JSON.stringify(data,"",false,true).to_utf8_buffer()
	if bytes.size()>LIMIT: return ERR_OUT_OF_MEMORY
	var out := FileAccess.open(path,FileAccess.WRITE)
	if not out: return FileAccess.get_open_error()
	out.store_buffer(bytes)
	out.flush()
	var result := out.get_error()
	out.close()
	if result!=OK: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return result

static func read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>LIMIT: return {}
	var json := JSON.new()
	if json.parse(file.get_as_text())!=OK or not json.data is Dictionary: return {}
	return json.data
