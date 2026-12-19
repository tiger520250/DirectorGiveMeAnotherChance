@tool
extends RefCounted
## The title is display text only. Neither the title nor incoming IDs are paths.
const Schema = preload("res://workshop/core/schema.gd")
const Document = preload("res://workshop/core/document.gd")
const ROOT := "user://workshop/plays"
const MODES := {"story":"剧情","coop":"合作","race":"竞技"}
var root: String
var entries := {}
var issues := PackedStringArray()

func _init(folder := ROOT) -> void:
	root = folder

func ensure() -> Error:
	return DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))

func filename(id: String) -> String:
	return root.path_join(id.sha256_text()+".json")

func _files() -> PackedStringArray:
	var files:=PackedStringArray()
	if ensure()!=OK:
		issues.append("无法访问本机剧本目录")
		return files
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path(root)):
		if file.get_extension().to_lower()=="json": files.append(ProjectSettings.globalize_path(root.path_join(file)))
	return files

func refresh() -> void:
	entries.clear()
	issues.clear()
	for path in _files(): _add(path,path.begins_with("res://"))

# 在落幕时分帧读取；完整目录准备好之前不暴露半份结果。
func prepare(owner:Node) -> void:
	var next=get_script().new(root)
	var start:=Time.get_ticks_usec()
	for path in next._files():
		next._add(path,path.begins_with("res://"))
		if Time.get_ticks_usec()-start>3600:
			await owner.get_tree().process_frame
			if not is_instance_valid(owner) or not owner.is_inside_tree(): return
			start=Time.get_ticks_usec()
	entries=next.entries
	issues=next.issues

func _add(path: String, builtin: bool) -> void:
	var doc := Document.new()
	var error := doc.open(path)
	if not error.is_empty():
		issues.append(path.get_file()+"："+error)
		return
	var book := doc.book
	if entries.has(book.id):
		issues.append(path.get_file()+"：作品编号重复，请另存为新作品")
		return
	var label: String = MODES.get(book.mode,"未知")
	entries[book.id] = {"id":book.id,"path":path,"builtin":builtin,"title":book.title,"cover":book.get("cover","moon"),"mode":label,
		"type":("示范" if builtin else "自制")+" · "+label,"revision":book.revision,"acts":book.acts.size(),
		"modified":0 if builtin else FileAccess.get_modified_time(path),
		"min":book.min_players,"max":book.max_players,"digest":FileAccess.get_sha256(path)}

func open(id: String, doc: Document) -> String:
	if not entries.has(id): return "作品已移除，请刷新目录"
	var item: Dictionary = entries[id]
	if FileAccess.get_sha256(item.path)!=item.digest: return "作品已在其他窗口修改，请刷新目录"
	var candidate := Document.new()
	var error := candidate.open(item.path)
	if not error.is_empty(): return error
	if candidate.book.id!=id: return "剧本编号与目录不一致，请刷新"
	if item.builtin:
		# A read-only example starts clean. Only saving a copy creates an identity.
		doc._adopt(candidate.book,"",false)
		doc.source = item.path
	else:
		doc._adopt(candidate.book,item.path,candidate.source!="")
	return ""

func delete_local(id: String, digest: String) -> String:
	var item: Dictionary = entries.get(id,{})
	if item.is_empty(): return "作品已移除，请刷新目录"
	if item.builtin: return "示范剧本不能删除"
	var path: String = item.path
	var folder := ProjectSettings.globalize_path(root).simplify_path()
	if path.get_base_dir().simplify_path()!=folder or path.get_extension().to_lower()!="json":
		return "只能删除本机剧库中的剧本"
	# Another workbench may have saved a revision while the dialog was open.
	var guard := preload("res://workshop/core/write_guard.gd").new()
	if guard.acquire(path)!=OK: return "无法锁定剧本，请稍后再试"
	var problem := ""
	if digest.is_empty() or item.digest!=digest or not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=digest:
		problem = "剧本已更改或移除，请刷新后重试"
	else:
		var result := DirAccess.remove_absolute(path)
		if result==OK: entries.erase(id)
		else: problem = "删除失败："+error_string(result)
	guard.release()
	return problem

func save(doc: Document, as_copy := false) -> String:
	if ensure()!=OK: return "无法访问本机剧本目录"
	if doc.book.title.strip_edges().is_empty(): return "请先填写剧名"
	if not as_copy and ProjectSettings.globalize_path(doc.path.get_base_dir())==ProjectSettings.globalize_path(root):
		var result := doc.save()
		if result=="":
			entries.erase(doc.book.id)
			_add(ProjectSettings.globalize_path(doc.path),false)
		return result
	if as_copy or doc.source!="" or not doc.path.is_empty() or entries.has(doc.book.id):
		var copy := Document.new()
		copy.book = adapt(doc.book)
		if as_copy: copy.book.title = _copy_title(doc.book.title)
		var problem := copy.save(filename(copy.book.id))
		if problem!="": return problem
		_add(ProjectSettings.globalize_path(copy.path),false)
		doc._adopt(copy.book,copy.path,false)
		return ""
	return doc.save(filename(doc.book.id))

func _copy_title(title: String) -> String:
	var used := {}
	for item in entries.values(): used[item.title] = true
	if not used.has(title): return title
	var suffix := RegEx.create_from_string("（副本( [0-9]+)?）$")
	var base := suffix.sub(title,"")
	var label := base+"（副本）"
	var n := 2
	while used.has(label):
		label = base+"（副本 %d）" % n
		n += 1
	return label

static func adapt(book: Dictionary) -> Dictionary:
	var other: Dictionary = _without_credit(book)
	other.id = Schema.uid("play")
	other.revision = 0
	return other

const Portable = preload("res://workshop/core/package_validation.gd")

# Preserve the editable references of linked fragments. User keys (including
# words, role IDs and variable names) are data, never attribution fields.
static func _without_credit(data: Variant, container := "") -> Variant:
	if data is Array:
		var items := []
		for value in data: items.append(_without_credit(value,"row"))
		return items
	if data is Dictionary:
		var result := {}
		for key in data:
			var k := str(key).to_snake_case()
			if container=="pieces":
				result[key]=_without_credit(data[key],"piece_record")
				continue
			if container=="map":
				result[key]=_without_credit(data[key],"row")
				continue
			var internal: bool = k=="source" and (container=="piece_record" or (data.has("link") and data.has("routes")))
			if k in Portable.CREDITS and not internal: continue
			var child := "row"
			if container=="" and key=="pieces": child="pieces"
			elif key in Portable.DATA_MAPS or (container=="piece_record" and key=="bind"): child="map"
			elif container=="piece_record" and key=="ids": child="piece_ids"
			elif container=="piece_ids" and key in ["events","assets","routes"]: child="map"
			result[key]=_without_credit(data[key],child)
		return result
	return data
