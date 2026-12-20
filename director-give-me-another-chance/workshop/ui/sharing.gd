@tool
extends Node
## Reusable file exchange for the in-game shelf and editor workbench.
const Package = preload("res://workshop/core/package.gd")
const Library = preload("res://workshop/core/library.gd")
const Document = preload("res://workshop/core/document.gd")
const S = preload("res://workshop/core/schema.gd")
const Look = preload("res://workshop/ui/workshop_skin.gd")
var proof := ConfirmationDialog.new()
var picker:FileDialog
var review := ConfirmationDialog.new()
var pending := PackedByteArray()
var shelf: Library
var exporting := false
var incoming := ""
signal message(text: String, error: bool)
signal imported(id: String)

func _ready() -> void:
	add_child(proof)
	proof.title="导出作品包"
	proof.ok_button_text="选择保存位置"
	proof.cancel_button_text="继续编辑"
	proof.confirmed.connect(_pick_destination)
	proof.canceled.connect(_clear)
	add_child(review)
	var look:Theme=proof.theme if proof.theme else Look.theme_for(not Engine.is_editor_hint())
	for window in [review,proof]:
		window.theme=look
		window.dialog_autowrap=true
		window.get_label().add_theme_constant_override("line_spacing",5)
		window.get_label().add_theme_stylebox_override("normal",Look.stock(18))
		window.get_label().add_theme_color_override("font_color",Color("322223"))
		window.get_label().vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		window.get_cancel_button().custom_minimum_size=Vector2(116,46)
		window.get_ok_button().custom_minimum_size=Vector2(116,46)
		Look.button(window.get_ok_button(),true)
		Look.button(window.get_cancel_button(),false)
		slips(window)
	review.title="导入本地剧本"
	review.cancel_button_text="取消"
	for action in [review.get_ok_button(),review.get_cancel_button()]:
		action.custom_minimum_size=Vector2(112,48)
		action.add_theme_font_size_override("font_size",19)
	review.confirmed.connect(_accept)
	review.canceled.connect(_clear)

func _ensure_picker() -> void:
	if picker: return
	picker=FileDialog.new()
	add_child(picker)
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog=OS.get_name()=="Android"
	# Android 文件提供器未必认识 playbook 扩展名，文件类型由作品包校验器确认。
	if not picker.use_native_dialog: picker.filters=PackedStringArray(["*.playbook ; 剧本作品包"])
	picker.file_selected.connect(_selected)
	picker.canceled.connect(_clear)
	picker.theme=proof.theme
	for b in [picker.get_ok_button(),picker.get_cancel_button()]:
		b.custom_minimum_size=Vector2(116,46)
		Look.button(b,b==picker.get_ok_button())
	slips(picker)

func slips(window:Window) -> void:
	window.about_to_popup.connect(func():
		if not Engine.is_editor_hint():
			var sound=load("res://workshop/ui/workshop_audio.gd").find_player(self)
			if sound: sound.cue("paper",1.0,-6.0))

func busy() -> bool:
	return proof.visible or (picker!=null and picker.visible) or review.visible

func _clear() -> void:
	pending=PackedByteArray()
	incoming=""
	exporting=false

func choose() -> void:
	_ensure_picker()
	_clear()
	exporting=false
	picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	picker.title="选择作品包"
	picker.current_file=""
	picker.popup_centered_clamped(Vector2i(840,560))

func export_from(id: String) -> void:
	var doc:=Document.new()
	var error:=shelf.open(id,doc)
	if error!="": message.emit(error,true)
	else: export_book(doc.book)

func export_book(book: Dictionary, preview:=false, dirty:=false) -> void:
	_clear()
	var packed:=Package.pack_book(book,Package.Trials.read(book))
	if packed.error!="":
		message.emit(packed.error,true)
		return
	pending=packed.bytes
	exporting=true
	_ensure_picker()
	picker.title="导出作品包"
	picker.file_mode=FileDialog.FILE_MODE_SAVE_FILE
	picker.current_file=str(book.title).validate_filename().left(60)+("-草稿.playbook" if book.revision<1 else "-v%d.playbook"%book.revision)
	if preview:
		var events:=0
		for act in book.acts: events+=act.events.size()
		var version: String = "草稿" if book.revision<1 else "第 %d 版"%book.revision
		proof.dialog_text="《%s》   %s\n\n%d 幕  ·  %d 个角色  ·  %d 个事件  ·  %d 项素材\n%s\n\n%s   ·   %.1f KiB" % [book.title.left(32),version,book.acts.size(),book.roles.size(),events,book.assets.size(),Package.Trials.describe(packed.manifest.get("trials",{})),picker.current_file,pending.size()/1024.0]
		if dirty: proof.dialog_text+="\n包含尚未保存的修改。导出不会覆盖原稿。"
		proof.popup_centered_clamped(Vector2i(680,320))
	else: _pick_destination()

func _pick_destination() -> void:
	if pending.is_empty() or not exporting: return
	picker.popup_centered_clamped(Vector2i(840,560))

func _selected(path: String) -> void:
	if path.is_empty():
		_clear()
		return
	if exporting:
		if path.begins_with("content://"):
			var problem:=_write_document(path,pending)
			message.emit("作品包已保存到所选位置" if problem.is_empty() else problem,not problem.is_empty())
			_clear()
			return
		if path.get_extension().to_lower()!="playbook": path+=".playbook"
		var result:=write_new(path,pending)
		message.emit("已导出："+path if result=="" else result,result!="")
		_clear()
		return
	var file:=FileAccess.open(path,FileAccess.READ)
	var length:=file.get_length() if file else 0
	if length<=0 or length>Package.MAX_BYTES:
		_clear()
		message.emit("无法读取作品包、文件为空或超过 8 MiB",true)
		return
	pending=file.get_buffer(length)
	file.close()
	if pending.size()!=length:
		_clear()
		message.emit("未能完整读取作品包，请重新选择文件",true)
		return
	var info:=Package.unpack_book(pending)
	if info.error!="":
		_clear()
		message.emit(info.error,true)
		return
	var meta: Dictionary=info.manifest
	incoming=meta.id
	shelf.refresh()
	var duplicate:=shelf.entries.has(incoming)
	review.dialog_text="《%s》  ·  %s\n\n%d 幕    %d 个角色    %d 项依赖    %.1f KiB"%[meta.title.left(40),"草稿" if meta.revision<1 else "第 %d 版"%meta.revision,info.book.acts.size(),info.book.roles.size(),meta.dependencies.size(),pending.size()/1024.0]
	review.dialog_text+="\n"+("分享方试演 · " if meta.has("trials") else "")+Package.Trials.describe(meta.get("trials",{}))
	if duplicate: review.dialog_text+="\n\n剧库中已有这部作品。将另存副本，保留本机版本。"
	review.ok_button_text="保存副本" if duplicate else "加入剧库"
	review.popup_centered_clamped(Vector2i(620,344))

func _accept() -> void:
	var info:=Package.unpack_book(pending)
	_clear()
	if info.error!="":
		message.emit(info.error,true)
		return
	shelf.refresh()
	var book: Dictionary=info.book
	if shelf.entries.has(book.id):
		book=Library.adapt(book)
		book.title+=" · 副本"
	var err:=write_new(shelf.filename(book.id),JSON.stringify(book,"",true,true).to_utf8_buffer())
	if err!="":
		message.emit(err,true)
		return
	shelf.refresh()
	imported.emit(book.id)
	message.emit("已导入《"+book.title+"》",false)

# 系统已创建目标文档。URI 是授权句柄，不拼后缀、不全局化，也不对相邻文件命名。
static func _write_document(uri:String,bytes:PackedByteArray) -> String:
	if bytes.is_empty() or bytes.size()>Package.MAX_BYTES: return "作品包内容无效"
	var output:=FileAccess.open(uri,FileAccess.WRITE)
	if not output: return "无法写入所选文档，请换一个位置"
	var stored:=output.store_buffer(bytes)
	output.flush()
	var failure:=output.get_error()
	output.close()
	if not stored or failure!=OK: return "作品包未写完，请检查剩余空间"
	var check:=FileAccess.open(uri,FileAccess.READ)
	if not check: return "已写入，但无法重新打开核对，请检查所选文档"
	var matches:=check.get_length()==bytes.size() and check.get_buffer(bytes.size())==bytes
	check.close()
	return "" if matches else "写入后内容不一致，请重新导出到其他位置"

static func write_new(path: String, bytes: PackedByteArray) -> String:
	if bytes.is_empty(): return "文件内容为空"
	var dest:=ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(dest): return "已存在同名文件，请换一个文件名"
	var tmp:=dest+"."+S.uid("writing")
	var stream:=FileAccess.open(tmp,FileAccess.WRITE)
	if not stream: return "无法写入所选目录"
	stream.store_buffer(bytes)
	stream.close()
	if FileAccess.get_file_as_bytes(tmp)==bytes and not FileAccess.file_exists(dest) and DirAccess.rename_absolute(tmp,dest)==OK: return ""
	DirAccess.remove_absolute(tmp)
	return "保存作品包失败，原文件未改动"
