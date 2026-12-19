@tool
extends RefCounted
## Actor notes are local authoring data. Invitations carry only the public script.
const LIMIT:=30

static func issue(cue:Dictionary) -> String:
	var notes=cue.get("role_prompts",{})
	if not notes is Dictionary or notes.size()>64: return "分角色提示格式无效"
	for key in notes:
		if not key is String or key.is_empty() or not notes[key] is String: return "分角色提示缺少角色或文字"
		if notes[key].length()>LIMIT or notes[key].contains("\n"): return "每条角色提示限 30 字且不能换行"
	return ""

static func personal(cue:Dictionary,role:String) -> String:
	return str(cue.get("role_prompts",{}).get(role,"")).strip_edges()

static func caption(cue:Dictionary,role:String) -> String:
	var own:=personal(cue,role)
	if not own.is_empty(): return own
	return cue.prompt if cue.prompt!="" else cue.name

static func public_copy(book:Dictionary) -> Dictionary:
	var result:=book.duplicate(true)
	for part in result.acts:
		for cue in part.events: cue.erase("role_prompts")
	# A fragment can contain the same text even when it is not used on stage.
	for asset in result.assets:
		if asset.kind=="line" and asset.data.get("role","")!="":
			# 只留下剧情图需要的引用和适用范围；专属内容等锁定选角后再发。
			asset.name="角色专属台词"
			asset.data={"role":asset.data.role,"words":["…"],"events":asset.data.get("events",[])}
		if asset.kind=="fragment":
			for cue in asset.data.get("events",[]): cue.erase("role_prompts")
	return result
