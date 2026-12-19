extends RefCounted
## 邀请只含公开层。开演后单独核验客机席位的台词，禁止更换场次或覆盖其他素材。
const Package=preload("res://workshop/core/package.gd")
const Prompts=preload("res://workshop/core/prompts.gd")

# Global lines follow their role. Scoped lines only travel during an act
# containing one of their events, including acts reached by a jump.
static func rows(book:Dictionary,role:String,act_id:String="") -> Array:
	if role=="": return []
	var current:=act_id if act_id!="" else str(book.entry)
	var events:={}
	var found:=false
	for part in book.acts:
		if part.id!=current: continue
		found=true
		for cue in part.events: events[cue.id]=true
		break
	if not found: return []
	var selected:=[]
	for asset in book.assets:
		if asset.kind!="line" or asset.data.get("role","")!=role: continue
		var scope:Array=asset.data.get("events",[])
		if scope.is_empty() or scope.any(func(id):return events.has(id)):
			selected.append(asset)
	return selected

static func encode(book:Dictionary,role:String,act_id:String="") -> PackedByteArray:
	var selected:=rows(book,role,act_id)
	if selected.is_empty(): return PackedByteArray()
	return JSON.stringify(selected,"",true,true).to_utf8_buffer()

static func restore(public_book:Dictionary,role:String,bytes:PackedByteArray,public_digest:String,act_id:String="") -> Dictionary:
	if bytes.is_empty() or bytes.size()>Package.MAX_BYTES or not Package._bounded(bytes): return {}
	var parsed:=JSON.new()
	if parsed.parse(bytes.get_string_from_utf8())!=OK or not parsed.data is Array: return {}
	var result:=Prompts.public_copy(public_book)
	var selected:=rows(result,role,act_id)
	if parsed.data.size()!=selected.size() or selected.is_empty(): return {}
	for i in selected.size():
		var row=parsed.data[i]
		if not row is Dictionary or row.get("id")!=selected[i].id or row.get("kind")!="line" or not row.get("data") is Dictionary or row.data.get("role")!=role: return {}
		selected[i].clear()
		selected[i].merge(row)
	var check:=Package.pack_book(result)
	if check.error!="": return {}
	var visible:=Package.pack_book(Prompts.public_copy(result))
	if visible.error!="" or visible.manifest.sha256!=public_digest: return {}
	return result
