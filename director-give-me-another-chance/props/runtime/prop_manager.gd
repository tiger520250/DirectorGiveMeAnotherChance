extends RefCounted
## 工坊本幕的实例归这里所有。按定义复用空闲的常驻节点，保留排练场按钮和镜头引用。
const Registry = preload("res://props/core/prop_registry.gd")
const Prop = preload("res://props/prop.gd")
var physical := {}
var decorations := {}
var personal := {}
var _spawned: Array[Node2D] = []

func clear(room: Node) -> void:
	room.drop_all()
	room.items.clear()
	physical.clear()
	decorations.clear()
	personal.clear()
	for node in _spawned:
		room.remove_child(node)
		node.queue_free()
	_spawned.clear()
	for item in room.get_children():
		if item is Prop:
			item.reset()
			item.placement_id = ""
			item.hide()
	room._last_points.clear()

func _spawn(room: Node, entry: Dictionary) -> Node2D:
	var item := Registry.create(entry)
	item.name = "WorkshopProp%d" % _spawned.size()
	room.add_child(item)
	_spawned.append(item)
	return item

func populate(room: Node, placements: Array) -> void:
	var available := {}
	for child in room.get_children():
		if child is Prop and child.definition:
			available[child.definition.kind] = child
	for entry in placements:
		var item: Node2D = available.get(entry.kind)
		if item:
			available.erase(entry.kind)
			item.placement_id = entry.id
			item.position = Vector2(entry.x,entry.y)
			item.show()
		else:
			item = _spawn(room, entry)
		if item is Prop:
			physical[entry.id] = item
			room.items.append(item)
			if entry.get("personal",false): personal[entry.id] = true
		else:
			room.move_child(item, decorations.size())
			decorations[entry.id] = item

func private_copy(room: Node, entry: Dictionary) -> Prop:
	# 替演私有副本只接受替演控制，不加入本地玩家的拾取列表。
	var copy := _spawn(room,entry) as Prop
	copy.hide()
	return copy
