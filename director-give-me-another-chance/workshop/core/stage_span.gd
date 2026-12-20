@tool
extends RefCounted
## 舞台只保存长度，画布的滚动位置留在编辑器。未配置的旧剧本保持原镜头。
const PAGE:=1504.0
const MAX_PAGES:=8
static func width(stage:Dictionary) -> float:
	return PAGE*float(stage.get("pages",1))

static func overflow(stage:Dictionary,pages:int) -> String:
	var end:=PAGE*pages
	for actor in stage.actors:
		if actor.x>end-190: return "有演员站在舞台末端，请先移回保留的区域"
	for group in ["gates","doors","beams","areas","props"]:
		for obj in stage.get(group,[]):
			var margin:=0.0
			match group:
				"gates": margin=245
				"doors": margin=294
				"beams": margin=obj.width*0.5+6
				"areas": margin=obj.w*0.5
				"props":
					var data = preload("res://props/core/prop_registry.gd").lookup(obj.kind)
					if data: margin = data.size.x*0.5
			if obj.x+margin>end+0.001: return "请先把「%s」移回保留的区域"%obj.get("name","舞台物件")
	return ""
