@tool
extends RefCounted
## 舞台坐标，不使用镜头或演员皮肤的像素位置。
const PARTS:={"hips":"身体中心","head":"头部","hand":"任一手掌","foot":"任一脚掌"}
const BODY=preload("res://theatre/body.gd")
const LIMIT:=64
static func rect(area:Dictionary) -> Rect2:
	return Rect2(Vector2(area.x,area.y)-Vector2(area.w,area.h)*0.5,Vector2(area.w,area.h))

static func valid(areas:Variant,span:=1504.0) -> bool:
	if not areas is Array or areas.size()>LIMIT: return false
	var ids:={}
	var goal:=false
	for a in areas:
		if not a is Dictionary or not a.get("id") is String or a.id.is_empty() or a.id.length()>128 or ids.has(a.id): return false
		ids[a.id]=true
		if not a.get("finish",false) is bool: return false
		if a.has("count_in"):
			var duration=a.count_in
			if not a.get("finish",false) or typeof(duration) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(duration) or duration<0 or duration>10 or duration!=int(duration): return false
		if a.get("finish",false):
			if goal or a.get("part")!="hips": return false
			goal=true
		if not a.get("name") is String or a.name.length()>64 or not PARTS.has(a.get("part")): return false
		for field in ["x","y","w","h"]:
			if typeof(a.get(field)) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(a[field]): return false
		if a.w<40 or a.h<40 or not Rect2(0,0,span,688).encloses(rect(a)): return false
	return true

static func contains(area:Dictionary,body) -> bool:
	var bounds:=rect(area)
	match area.part:
		"hand": return bounds.has_point(body.controls[0]) or bounds.has_point(body.controls[1])
		"foot": return bounds.has_point(body.controls[BODY.FOOT]) or bounds.has_point(body.controls[BODY.FOOT+1])
		"head": return bounds.has_point(body.controls[BODY.HEAD])
	return bounds.has_point(body.controls[BODY.HIP])
