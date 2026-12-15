extends RefCounted
## 只有点选后才给出邻近动作。拖动、调整关节、停留选部位均保留原来的输入路径。
const Body = preload("res://theatre/body.gd")
const LABELS := {"face":"表情", "talk":"说话", "exchange":"递信", "take":"握住"}

static func layout(stage, targets: Dictionary) -> void:
	var input = stage.pointer
	var part: int = input.focused
	if not input.context_open or part<0 or input.selected>=0: return
	var keys := []
	if part==Body.HEAD: keys = ["face","talk"]
	elif part in stage.props.bindings:
		var item = stage.props.bindings[part]
		keys = ["inspect_"+str(item.name),"exchange","turn_"+str(item.name),"drop_"+str(item.name)]
	elif stage.props.hand==part: keys = ["take"]
	var origin: Vector2 = stage.body.controls[part]+stage.body.position
	for key in keys:
		if not targets.has(key): continue
		var best := INF
		var chosen := Rect2()
		for j in 16:
			var delta := Vector2.RIGHT.rotated((j+1)*PI/8)* (154 if part==Body.HEAD else 124)
			var rect := Rect2((origin+delta).round()-Vector2(54,31),Vector2(108,62))
			if not Rect2(194,128,1212,554).encloses(rect): continue
			if input.has_adjuster() and rect.grow(35).has_point(input.adjuster()+stage.body.position): continue
			var blocked := false
			for joint in stage.body.controls:
				if rect.grow(36).has_point(joint+stage.body.position):
					blocked = true
					break
			if blocked: continue
			if stage.partner.visible:
				var face: Vector2 = stage.partner.body.controls[Body.HEAD]+stage.partner.position
				if rect.grow(69).has_point(face): continue
			for other in targets.values():
				if rect.grow(8).intersects(other):
					blocked = true
					break
			if blocked: continue
			var cost := absf(delta.y)+(0 if delta.x>0 else 10)
			if cost<best:
				best = cost
				chosen = rect
		if best<INF: targets["near:"+key] = chosen

static func label(key: String,stage) -> String:
	if key=="exchange": return stage.partner.activities.button_text()
	if key.begins_with("inspect_"): return "读信"
	if key.begins_with("turn_"): return "翻转"
	return LABELS.get(key,"松手")
