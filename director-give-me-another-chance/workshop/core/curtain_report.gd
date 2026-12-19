@tool
extends RefCounted
## 创作者只选择公开的数值与开关，局域网只发送排版好的谢幕单。
const MAX_MARKS:=24

static func validate(config:Variant,variables:Dictionary) -> String:
	if not config is Dictionary: return "谢幕单的格式不正确"
	if config.is_empty(): return ""
	for key in config:
		if key not in ["score","label","total","marks","mark_label"]: return "谢幕单包含未知字段"
	for key in ["label","mark_label"]:
		var label=config.get(key,"")
		if not label is String or label.length()>6 or label.contains("\n") or label.contains("\r"): return "谢幕单标题最多六个字"
	var score=config.get("score","")
	if not score is String: return "谢幕单分数引用无效"
	if score!="" and typeof(variables.get(score)) not in [TYPE_FLOAT,TYPE_INT]: return "谢幕单缺少数值变量："+score
	var total=config.get("total",0)
	if typeof(total) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(total) or total<0 or total>99999 or total!=int(total): return "谢幕单满分应为 0 至 99999 的整数"
	var marks=config.get("marks",[])
	if not marks is Array or marks.size()>MAX_MARKS: return "谢幕单最多选择 24 个开关"
	for id in marks:
		if not id is String or not variables.get(id) is bool or marks.count(id)!=1: return "谢幕单开关重复、缺失或类型不符"
	return ""

static func format_lines(config:Dictionary,variables:Dictionary) -> Array:
	var lines:=[]
	if config.is_empty() or validate(config,variables)!="": return lines
	var score:String=config.get("score","")
	if score!="":
		var total:=int(config.get("total",0))
		var label:String=config.get("label","").strip_edges()
		var value:=str(snappedf(variables[score],0.01))
		if value.ends_with(".0"): value=value.trim_suffix(".0")
		lines.append((label if label!="" else "得分")+" "+value.left(10)+(" / "+str(total) if total else ""))
	var marks:Array=config.get("marks",[])
	if marks.is_empty(): return lines
	var label:String=config.get("mark_label","").strip_edges()
	var row:=(label if label!="" else "标记")+" "
	var found:=false
	for i in marks.size():
		if not variables[marks[i]]: continue
		var next:=str(i+1)
		if row.length()+next.length()>16:
			lines.append(row.rstrip("、"))
			row=""
		row+=next+"、"
		found=true
	lines.append(row.rstrip("、") if found else row+"无")
	return lines
