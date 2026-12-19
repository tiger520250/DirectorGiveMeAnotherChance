extends RefCounted
## Reliable handoff for a single seat. The receiving stage only uses prop kinds
## already declared by the agreed book. No live nodes or previous velocities.
const Opening=preload("res://workshop/core/opening.gd")
const Package=preload("res://workshop/core/package.gd")
const Catalog=preload("res://workshop/assets/catalog.gd")
const Scorer=preload("res://workshop/assets/scorer.gd")
const CHUNK:=3072
var buffer:=PackedByteArray()

func append(offset:Variant, block:Variant) -> bool:
	if not offset is int or offset!=buffer.size() or not block is PackedByteArray: return false
	if block.is_empty() or block.size()>CHUNK or buffer.size()+block.size()>Package.MAX_BYTES: return false
	buffer.append_array(block)
	return true

static func encode(report:Dictionary,receiver:String) -> PackedByteArray:
	var payload:={"role":receiver,"props":{},"actor":{}}
	for item in report.stage.props:
		var points:=Opening.grips(item)
		if item.get("personal",false) and not points.is_empty() and points[0].role!=receiver:
			points=[]
		payload.props[item.id]=[item.kind,item.get("personal",false),points]
	var actor:Dictionary=Opening._actors(report.stage).get(receiver,{})
	for field in ["action","face","words"]:
		if actor.get(field) is Dictionary: payload.actor[field]=actor[field]
	return JSON.stringify(payload,"",true,true).to_utf8_buffer()

func take(digest:Variant,book:Dictionary,part:Dictionary,receiver:String) -> Dictionary:
	var bytes:=buffer
	buffer=PackedByteArray()
	if not digest is String or digest.length()!=64 or not Package._bounded(bytes): return {}
	var text:=bytes.get_string_from_utf8()
	if text.sha256_text()!=digest: return {}
	var data=JSON.parse_string(text)
	if not data is Dictionary or data.get("role")!=receiver or not data.get("props") is Dictionary or not data.get("actor") is Dictionary: return {}
	var stage:Dictionary=part.opening.duplicate(true)
	var actors:=Opening._actors(stage)
	var known:={}
	for act in book.acts:
		for item in act.opening.props: known[[item.id,item.kind,item.get("personal",false)]]=true
	var local:={}
	for item in stage.props:
		if not data.props.has(item.id): return {}
		local[item.id]=item
	for id in data.props:
		var record=data.props[id]
		if not record is Array or record.size()!=3 or not record[0] is String or not record[1] is bool or not record[2] is Array or record[2].size()>2: return {}
		if not known.has([id,record[0],record[1]]): return {}
		var grips:=[]
		for point in record[2]:
			if not point is Dictionary or not point.get("role") is String or not actors.has(point.role): return {}
			if record[1] and point.role!=receiver: return {}
			if typeof(point.get("hand")) not in [TYPE_INT,TYPE_FLOAT] or (point.hand!=0 and point.hand!=1): return {}
			grips.append({"role":point.role,"hand":int(point.hand)})
		if not local.has(id):
			if grips.is_empty(): return {}
			var carried:=Opening.default_item(record[0],id,actors[grips[0].role].x)
			if record[1]: carried.personal=true
			stage.props.append(carried)
			local[id]=carried
		var item:Dictionary=local[id]
		if item.kind!=record[0] or item.get("personal",false)!=record[1]: return {}
		if not grips.is_empty(): item.erase("bag")
		Opening._set_grips(item,grips)
	if not Opening.issues(stage).is_empty(): return {}
	for field in data.actor:
		if not actors.has(receiver) or not data.actor[field] is Dictionary: return {}
		if not part.inherit.any(func(rule):return rule.field==field and rule.get("role")==receiver): return {}
		var value:Dictionary=data.actor[field]
		match field:
			"action":
				if Scorer.validate("action",value)!="": return {}
			"face":
				var face:=Catalog.defaults("face")
				face.face=value
				if Scorer.validate("face",face)!="": return {}
			"words":
				for letter in value:
					if not value[letter] is Dictionary: return {}
					for clue in value[letter]:
						if not value[letter][clue] is bool or not value[letter][clue]: return {}
			_: return {}
		actors[receiver][field]=value
	return {"stage":stage,"warnings":[],"errors":[],"sources":{}}
