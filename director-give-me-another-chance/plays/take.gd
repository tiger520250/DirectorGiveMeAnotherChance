extends RefCounted
const Book = preload("res://plays/scene_book.gd")
var book: Book
var cast := {}
var progress := {}


func begin(scene: Book, assignments: Dictionary) -> bool:
	if not scene or assignments.size()!=scene.roles.size(): return false
	var actors := {}
	for role in scene.roles:
		var actor = assignments.get(role)
		if not is_instance_valid(actor) or actors.has(actor): return false
		actors[actor] = role
	end()
	book = scene
	cast = actors
	for actor in cast:
		progress[actor] = book.roles[cast[actor]].get("start", "")
	return true


func end() -> void:
	book = null
	cast.clear()
	progress.clear()


func observe(actor: Node, event: String, value := "") -> Dictionary:
	if not cast.has(actor): return {}
	var role: Dictionary = book.roles[cast[actor]]
	for cue in role.get("events",[]):
		if cue.event != event or cue.get("value",value)!=value: continue
		if cue.get("from",progress[actor])!=progress[actor]: continue
		progress[actor] = cue.get("to",progress[actor])
		return cue.duplicate(true)
	return {}
