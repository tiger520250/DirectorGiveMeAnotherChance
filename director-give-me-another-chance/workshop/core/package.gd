@tool
extends RefCounted
## A package is one canonical UTF-8 JSON document. No filesystem or transport state.
const Schema = preload("res://workshop/core/schema.gd")
const Validation = preload("res://workshop/core/package_validation.gd")
const FORMAT := "workshop.book"
const VERSION := 1
const MAX_BYTES := Schema.MAX_BYTES

const Trials=preload("res://workshop/core/trial_history.gd")
const TRIAL_VERSION:=2

static func pack_book(book: Dictionary, local_report:Dictionary={}) -> Dictionary:
	var validation := Validation.new()
	var clean: Dictionary = validation.copy_book(book, true)
	if validation.error != "": return _pack_error(validation.error)
	var problem := validation.check(clean)
	if problem != "": return _pack_error(problem)
	var manifest := _manifest(clean, validation.dependencies)
	if not local_report.is_empty(): _attach_summary(manifest,Trials.tally(clean,local_report))
	var bytes := _encode(clean, manifest)
	if bytes.size() > MAX_BYTES: return _pack_error("作品包超过 8 MiB")
	return {"error":"", "bytes":bytes, "manifest":manifest}

static func unpack_book(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_BYTES: return _reject("作品包为空或超过 8 MiB")
	if not _bounded(bytes): return _reject("作品包不是有效的 UTF-8、结构无效或超出嵌套与项目限制")
	var text := bytes.get_string_from_utf8()
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary: return _reject("作品包 JSON 无效")
	var envelope: Dictionary = json.data
	if envelope.size() != 2 or not envelope.get("manifest") is Dictionary or not envelope.get("book") is Dictionary:
		return _reject("需要作品清单和内嵌剧本")
	var header: Dictionary = envelope.manifest
	if header.get("format") not in [FORMAT] or not Schema.numeric(header.get("package_version")) or (header.package_version != VERSION and header.package_version != TRIAL_VERSION):
		return _reject("不支持的作品包格式或版本")
	if not Schema.numeric(header.get("schema_version")) or header.schema_version != Schema.VERSION: return _reject("不支持的剧本格式版本")
	var validation := Validation.new()
	var book := validation.copy_book(envelope.book, false)
	if validation.error != "": return _reject(validation.error)
	var problem := validation.check(book)
	if problem != "": return _reject(problem)
	var expected := _manifest(book, validation.dependencies)
	if header.package_version==TRIAL_VERSION:
		var counts=header.get("trials")
		if not Trials.valid_summary(book,counts,true): return _reject("试演记录与作品分支数不符")
		_attach_summary(expected,{"natural":int(counts.natural),"assisted":int(counts.assisted),"total":int(counts.total)})
	# Compare the complete envelope, not just selected fields. This also rejects duplicate
	# keys, trailing commas, and alternate spellings accepted by Godot's JSON parser.
	if _encode(book, expected) != bytes: return _reject("摘要、版本、依赖清单或作品包编码不一致")
	return {"error":"", "book":book, "manifest":expected}

# 统计是分享者的说明，不视为收件人的通关证据。保持作品摘要不受试演影响。
static func _attach_summary(manifest:Dictionary,summary:Dictionary) -> void:
	manifest.package_version=TRIAL_VERSION
	manifest.trials=summary
	manifest.trials_sha256=JSON.stringify([manifest.sha256,summary],"",true,true).sha256_text()

static func _manifest(book: Dictionary, dependencies: Array) -> Dictionary:
	var payload := JSON.stringify(book, "", true, true)
	return {"format":FORMAT, "package_version":VERSION, "schema_version":book.version,
		"id":book.id, "title":book.title, "revision":book.revision,
		"size":payload.to_utf8_buffer().size(), "sha256":payload.sha256_text(),
		"dependencies":dependencies}

static func _encode(book: Dictionary, manifest: Dictionary) -> PackedByteArray:
	return JSON.stringify({"manifest":manifest, "book":book}, "", true, true).to_utf8_buffer()

# Bound parser work BEFORE allocating arrays/dictionaries. A quote following an
# escaped backslash closes a string; brackets in dialogue never count as nesting.
static func _bounded(bytes: PackedByteArray) -> bool:
	var depth := 0
	var tokens := 0
	var quoted := false
	var escape := false
	# Validate multibyte sequences here so malformed input never reaches Godot's
	# lossy UTF-8 decoder (which logs one error per bad byte).
	var continuation := 0
	var low := 0x80
	var high := 0xbf
	for byte in bytes:
		if continuation > 0:
			if byte < low or byte > high: return false
			continuation -= 1
			low = 0x80
			high = 0xbf
			continue
		if byte >= 0x80:
			if not quoted or escape or byte < 0xc2 or byte > 0xf4: return false
			continuation = 1 if byte < 0xe0 else (2 if byte < 0xf0 else 3)
			if byte == 0xe0: low = 0xa0
			if byte == 0xed: high = 0x9f
			if byte == 0xf0: low = 0x90
			if byte == 0xf4: high = 0x8f
			continue
		if byte < 32: return false
		if escape:
			escape = false
		elif byte == 34: quoted = not quoted
		elif quoted: escape = byte == 92
		elif byte == 91 or byte == 123:
			depth += 1
			if depth > Validation.MAX_DEPTH + 1: return false
		elif byte == 93 or byte == 125:
			depth -= 1
			if depth < 0: return false
		elif byte == 44 or byte == 58:
			tokens += 1
			if tokens > 2 * Validation.MAX_NODES + 16384: return false
	return depth == 0 and not quoted

static func _pack_error(reason: String) -> Dictionary:
	return {"error":reason, "bytes":PackedByteArray(), "manifest":{}}

static func _reject(reason: String) -> Dictionary:
	return {"error":reason, "book":{}, "manifest":{}}
