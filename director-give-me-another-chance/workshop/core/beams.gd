@tool
extends RefCounted
## x 是梁中心，bottom 是从舞台顶端到外描边的距离。尺寸采用舞台坐标。
const Art=preload("res://theatre/beam_art.gd")
const MIN_WIDTH:=232.0
const MAX_WIDTH:=510.0
const MIN_BOTTOM:=336.0
const MAX_BOTTOM:=478.0
const LIMIT:=8
static func bounds(beam:Dictionary) -> Rect2:
	var half:float=beam.width*0.5+Art.BORDER
	return Rect2(beam.x-half,beam.bottom-Art.HEIGHT,half*2,Art.HEIGHT)

static func problem(rows:Variant,span:=1504.0) -> String:
	if not rows is Array or rows.size()>LIMIT: return "每幕最多布置 8 根低梁"
	var ids:={}
	for row in rows:
		if not row is Dictionary or not row.get("id") is String or row.id=="" or row.id.length()>128 or ids.has(row.id): return "低梁编号缺失或重复"
		ids[row.id]=true
		if not row.get("name") is String or row.name.length()>64: return "低梁名称无效"
		for field in ["x","width","bottom"]:
			if typeof(row.get(field)) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(row[field]): return "低梁位置或尺寸无效"
		if row.width<MIN_WIDTH or row.width>MAX_WIDTH or row.bottom<MIN_BOTTOM or row.bottom>MAX_BOTTOM: return "低梁宽度或高度超出范围"
		if not Rect2(0,0,span,688).encloses(bounds(row)): return "低梁超出舞台"
	return ""

static func conflicts(stage:Dictionary) -> Array[String]:
	var errors:Array[String]=[]
	var intervals:=[]
	for door in stage.get("doors",[]):
		if not door.get("open",false): intervals.append(Vector2(door.x+24.5,door.x+24.5))
	for gate in stage.get("gates",[]):
		for pair in intervals:
			if absf(gate.x-pair.x)<550: errors.append("「%s」太靠近另一扇门，请间隔至少 550"%gate.name)
		intervals.append(Vector2(gate.x,gate.x))
		for actor in stage.actors:
			if absf(actor.x-gate.x)<140:
				errors.append("「%s」挡住了演员的开场位置"%gate.name)
				break
	for beam in stage.get("beams",[]):
		var box:=bounds(beam)
		for pair in intervals:
			if maxf(box.position.x-pair.y,pair.x-box.end.x)<550:
				errors.append("「%s」离另一处障碍太近，请为演员留出活动空间"%beam.name)
				break
		intervals.append(Vector2(box.position.x,box.end.x))
		for actor in stage.actors:
			if actor.x>box.position.x-140 and actor.x<box.end.x+140:
				errors.append("「%s」挡住了开场演员，请把演员移到梁的两侧"%beam.name)
				break
	return errors
