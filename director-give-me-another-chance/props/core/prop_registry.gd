@tool
extends RefCounted
## 显式引用保证导出时包含资源。作品包只能使用目录中的稳定编号。
const Definition = preload("res://props/core/prop_definition.gd")
const Base = preload("res://props/core/prop_base.gd")
const Physical = preload("res://props/prop.gd")
const BUILTINS = [
	preload("res://props/functional/cup.tres"),
	preload("res://props/functional/crate.tres"),
	preload("res://props/functional/chair.tres"),
	preload("res://props/functional/desk.tres"),
	preload("res://props/interactive/letter.tres"),
	preload("res://props/functional/ring.tres"),
	preload("res://props/decoration/poster.tres"),
	preload("res://props/functional/bouquet.tres"),
	preload("res://props/interactive/slate.tres"),
	preload("res://props/interactive/moon_winch.tres"),
	preload("res://props/interactive/moon_cup.tres"),
	preload("res://props/interactive/pour_cup.tres"),
	preload("res://props/interactive/fly_bell.tres"),
	preload("res://props/interactive/fly_brake.tres"),
	preload("res://props/interactive/fly_governor.tres"),
	preload("res://props/interactive/beat_slate.tres"),
]
static var _entries := {}

static func lookup(kind: String) -> Definition:
	if _entries.is_empty():
		for entry: Definition in BUILTINS:
			assert(not _entries.has(entry.kind) and not entry.kind.is_empty())
			_entries[entry.kind] = entry
	return _entries.get(kind)

static func create(placement: Dictionary) -> Base:
	var data := lookup(placement.kind)
	if not data: return null
	var item: Base
	if data.decorative():
		item = Base.new()
	elif data.instance_script:
		item = data.instance_script.new()
	else:
		item = Physical.new()
	item.definition = data
	item.placement_id = placement.id
	item.position = Vector2(placement.x, placement.y)
	return item
