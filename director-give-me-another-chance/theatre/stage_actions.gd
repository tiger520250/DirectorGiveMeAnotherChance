extends RefCounted
## 只有点选后才给出邻近动作。拖动、调整关节、停留选部位均保留原来的输入路径。
const Body = preload("res://theatre/body.gd")
const LABELS := {"face":"表情", "talk":"说话", "exchange":"递信", "take":"握住"}

static func layout(stage, targets: Dictionary, directed:Variant=null, can_take:=false) -> void:
	var reserved:=Rect2()
	if stage.workshop_run:
		var card=stage.workshop_run.pose_card
		card.layout_tools(targets)
		if not card.points.is_empty(): reserved=card.CLEARANCE
	var input = stage.pointer
	var take:bool=can_take if directed!=null else stage.props.candidate!=null and stage.props.hand>=0
	var hands:Dictionary=stage.props.bindings if directed==null else directed
	var part:int=stage.props.hand if take and directed==null else input.focused
	if part<0 or input.selected>=0 or (not take and not input.context_open): return
	var keys := []
	if take:
		keys=["take"]
		if directed==null and stage.props.candidate.net_taken and part in [0,1] and stage.room.coop and not stage.room.coop.held: keys.append("assist")
	elif part==Body.HEAD: keys = ["face","talk"]
	elif part in hands:
		var item = hands[part]
		keys = ["inspect_"+str(item.name),"exchange","turn_"+str(item.name),"drop_"+str(item.name)]
	var origin: Vector2 = input.body.controls[part]+stage.body.position
	for key in keys:
		if not take and not targets.has(key): continue
		var best := INF
		var chosen := Rect2()
		for j in 16:
			var delta := Vector2.RIGHT.rotated((j+1)*PI/8)* (154 if part==Body.HEAD else 124)
			var rect := Rect2((origin+delta).round()-Vector2(54,31),Vector2(108,62))
			if not Rect2(194,128,1212,554).encloses(rect) or reserved.intersects(rect): continue
			if input.has_adjuster() and rect.grow(35).has_point(input.adjuster()+stage.body.position): continue
			var blocked := false
			for joint in input.body.controls:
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
		if take:
			if best==INF:
				chosen=Rect2((origin-Vector2(54,121)).clamp(Vector2(180,125),Vector2(1310,620)),Vector2(108,62))
				if reserved.intersects(chosen): chosen.position.y=reserved.end.y
			if key=="assist" and chosen.intersects(targets.take):
				chosen.position.y+=-75 if chosen.position.y>215 else 75
			targets[key]=chosen
		elif best<INF: targets["near:"+key] = chosen

static func label(key: String,stage) -> String:
	if key=="assist": return "合抬"
	if key=="take" and stage.props.candidate and stage.props.candidate.net_taken: return "接过"
	if key=="exchange": return stage.partner.activities.button_text()
	if key.begins_with("inspect_"):
		var prop = stage.props.get_node_or_null(key.trim_prefix("inspect_"))
		return prop.action_label() if prop else "特写"
	if key.begins_with("turn_"): return "翻转"
	return LABELS.get(key,"松手")
