extends RefCounted
## 单机共用一条戏单；联机只允许房主选择能同台的本子。
const STORIES=[preload("res://plays/letter.tres"),preload("res://plays/proposal.tres")]
const Book=preload("res://plays/ballroom.gd")
const STRIP:=Rect2(352,143,500,78)
const STEP:=135.0
const VISIBLE:=3
var first:=0
var current:=-1
var workshop_command:=""
var linked:=false
var drag:=0.0
var offset:=0.0
# 旧指令和联机槽位固定；展示位置不作为作品身份。工坊与原作分属不同命名空间。
var _by_id:Dictionary={}
var _by_command:Dictionary={}
var _shelf:Array[String]=[]
var _order:Array[String]=[]
var local_books: Array[Dictionary] = []
var count:int:
	get: return _shelf.size()

func _init() -> void:
	_rebuild()

func set_library(books:Array) -> void:
	local_books.assign(books)
	_rebuild()

func arrange(ids:Array) -> void:
	_order.assign(ids)
	_rebuild()

func _register(id:String,title:String,label:String,command:String) -> void:
	if _by_id.has(id): return
	_by_id[id]=[title,label,command]
	_by_command[command]=id

func _rebuild() -> void:
	_by_id.clear()
	_by_command.clear()
	_shelf.clear()
	if not linked:
		for i in STORIES.size():
			var story=STORIES[i]
			_register("story:"+story.resource_path.get_file().get_basename(),story.title,"单人剧情","story_"+str(i))
	for i in Book.PROGRAMS.size():
		var item:Dictionary=Book.PROGRAMS[i]
		_register("play:"+item.id,item.title,"竞速对抗" if item.get("race",false) else "双人合作","script_"+str(i))
	if not linked:
		for local in local_books:
			var id:="workshop:"+str(local.id)
			_register(id,str(local.title).trim_suffix(" · 工坊版").left(6).strip_edges().trim_suffix("·"),local.type,id)
	var placed:={}
	for id in _order:
		if _by_id.has(id) and not placed.has(id):
			_shelf.append(id)
			placed[id]=true
	for id in _by_id:
		if not placed.has(id): _shelf.append(id)
	current=-1
	first=clampi(first,0,maxi(0,count-VISIBLE))

func sync(story,duet) -> void:
	var online:bool=duet!=null and not duet.solo
	if online!=linked:
		linked=online
		_rebuild()
	var command:String="script_"+str(duet.edition) if duet else "story_"+str(maxi(0,STORIES.find(story)))
	if not duet and _by_command.has(workshop_command): command=workshop_command
	var selected:String=_by_command.get(command,"")
	if current>=0 and current<count and _shelf[current]==selected: return
	current=_shelf.find(selected)
	first=clampi(current-1,0,maxi(0,count-VISIBLE))
	if not linked and duet and duet.edition==0: first=mini(maxi(0,current),maxi(0,count-VISIBLE))
	offset=0
	drag=0

func entry(i:int) -> Array:
	return _by_id[_shelf[i]]

func work_id(i:int) -> String:
	return _shelf[i] if i>=0 and i<count else ""

func shift(n:int) -> void:
	var before:=first
	first=clampi(first+n,0,maxi(0,count-VISIBLE))
	offset=clampf(offset+drag+(first-before)*STEP,-STEP,STEP)
	drag=0.0

func slot(i:int) -> Rect2:
	return Rect2(400+(i-first)*STEP+offset+drag,145,130,72)

func buttons(out:Dictionary,story,duet) -> void:
	sync(story,duet)
	if first>0: out.shelf_left=Rect2(352,145,46,72)
	if first+VISIBLE<count: out.shelf_right=Rect2(807,145,45,72)
	for i in range(first,mini(count,first+VISIBLE)):
		if i!=current: out[entry(i)[2]]=slot(i).intersection(Rect2(400,145,400,72))
