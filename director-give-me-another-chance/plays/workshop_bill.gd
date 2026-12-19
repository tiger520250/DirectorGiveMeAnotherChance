extends RefCounted
## 工坊只提供戏单内容；翻页、演员和开演按钮仍由原剧场负责。
const Doc=preload("res://workshop/core/document.gd")
const Casting=preload("res://workshop/core/casting.gd")
const Diagnostics=preload("res://workshop/core/diagnostics.gd")
const Leaf=preload("res://workshop/ui/program_leaf.gd")
const CAST:=Rect2(308,228,306,58)
const TURN:=Rect2(660,228,178,58)
var id:=""
var title:=""
var pages:Array[Dictionary]=[]
var page:=0
var names:=PackedStringArray()
var choices:={}
var seat:=0
var problem:=""
var race:=false
var public_show:Node
# 从书架借用舞台时，保留正式戏单原来的选中项。
var shelf
var item:Dictionary={}

func from_shelf() -> bool:
	return shelf!=null

static func check(book:Dictionary) -> String:
	var checks:=Diagnostics.new()
	for row in checks.scan(book):
		if not row.warning: return "请在工坊修正："+row.text
	if book.min_players>1: return "此剧本需要至少 %d 名真人演员" % book.min_players
	if Casting.solo(book).is_empty(): return "有多个角色需要真人，请在局域网选角开演"
	return ""

static func summary(part:Dictionary,include_time:=true) -> String:
	var opening:=Doc.Schema.find(part.events,part.entry)
	var text:String=part.get("synopsis","")
	if text.is_empty(): text=opening.get("prompt","")
	if text.is_empty(): text=opening.get("name","尚未指定入口")
	if include_time and opening.get("seconds",0)>0: text+="    ·    %.1f 秒" % opening.seconds
	return text

func active() -> bool:
	return id!=""

func clear(stage) -> void:
	if not from_shelf(): stage.show_run.catalog.workshop_command=""
	shelf=null
	item={}
	id=""
	pages.clear()
	names.clear()
	seat=0
	page=0

func select(stage,key:String,library=null) -> String:
	var doc:=Doc.new()
	var error:String=(library if library else stage.workshop_shelf).open(key,doc)
	if error!="": return error
	clear(stage)
	var book:=doc.book
	id=key
	shelf=library
	if from_shelf(): item=shelf.entries[key]
	title=book.title
	problem=check(book)
	race=book.mode=="race"
	choices=Casting.solo(book)
	for role in book.roles: names.append(role.name)
	var font:Font=stage.get_node("StagePaper").font
	for part in book.acts:
		var rows:=PackedStringArray()
		var line:=""
		var width:=0.0
		var opening:=Doc.Schema.find(part.events,part.entry)
		if part.has("bill_action") or part.has("bill_line"):
			pages.append_array(Leaf.pages_for(part,opening,font,stage.get_node("StagePaper").heavy))
			continue
		for ch in summary(part,false):
			var dx:=font.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x
			if ch=="\n" or width+dx>514:
				rows.append(line)
				line=""
				width=0
				if ch=="\n": continue
			line+=ch
			width+=dx
		rows.append(line)
		for i in range(0,rows.size(),3):
			pages.append({"name":part.name,"seconds":opening.get("seconds",0),"lines":rows.slice(i,i+3)})
	if pages.is_empty(): pages.append({"name":"尚未分幕","lines":[]})
	if not from_shelf(): stage.show_run.catalog.workshop_command="workshop:"+id
	return ""

func caption() -> String:
	if problem!="": return problem.left(25)
	var text:="「"+"」   ×   「".join(names)+"」"
	return text if text.length()<=25 else text.left(24)+"…"

func role() -> String:
	return choices.keys()[seat] if not choices.is_empty() else ""

func buttons(out:Dictionary) -> void:
	if from_shelf():
		out.clear()
		out.leave_bill=Rect2(365,153,149,62)
		out.shelf_export=Rect2(688,153,145,62)
		if not item.builtin: out.shelf_delete=Rect2(548,153,112,62)
		out.perform=Rect2(294,589,195,74)
		out.shelf_edit=Rect2(514,585,314,84)
	out.erase("turn_page")
	if pages.size()>1: out.turn_page=TURN
	if choices.size()>1: out.workshop_cast=CAST
	if problem!="": out.erase("perform")

func advance(command:String) -> void:
	if command=="workshop_cast" and choices.size()>1: seat=(seat+1)%choices.size()
	elif command=="turn_page": page=(page+1)%pages.size()

func launch(stage) -> String:
	if problem!="" or is_instance_valid(public_show): return problem
	var doc:=Doc.new()
	var error:String=(shelf if from_shelf() else stage.workshop_shelf).open(id,doc)
	if error!="": return error
	var host=load("res://workshop/runtime/playhouse.gd").new()
	stage.get_tree().root.add_child(host)
	error=host.launch(doc.book,false,"","",{"bill_stage":stage,"role":role(),"audio_enabled":stage.sound.enabled,"preferred_skin":stage.skin_index})
	if error!="":
		host.queue_free()
		return error
	public_show=host
	stage.pointer.cancel()
	var old_mode=stage.process_mode
	var paused=stage.sound.stream_paused
	stage.sound.stream_paused=true
	stage.process_mode=Node.PROCESS_MODE_DISABLED
	host.change_scene("open")
	host.closed.connect(func():
		public_show=null
		if not is_instance_valid(stage): return
		stage.process_mode=old_mode
		stage.sound.stream_paused=paused
		stage.show())
	return ""
