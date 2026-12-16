extends RefCounted
## 单机共用一条戏单；联机只允许房主选择能同台的本子。
const STORIES=[preload("res://plays/letter.tres"),preload("res://plays/proposal.tres")]
const Book=preload("res://plays/ballroom.gd")
const STRIP:=Rect2(352,143,500,78)
const STEP:=135.0
const VISIBLE:=3
var first:=0
var current:=-1
var linked:=false
var drag:=0.0
var offset:=0.0
var count:int:
	get: return Book.PROGRAMS.size()+(0 if linked else STORIES.size())

func sync(story,duet) -> void:
	var online:bool=duet!=null and not duet.solo
	var index:int=duet.edition+(0 if online else STORIES.size()) if duet else maxi(0,STORIES.find(story))
	if index==current and online==linked: return
	linked=online
	current=index
	first=clampi(index-1,0,maxi(0,count-VISIBLE))
	if not linked and index==STORIES.size(): first=mini(index,maxi(0,count-VISIBLE))
	offset=0
	drag=0

func entry(i:int) -> Array:
	var n:=i if linked else i-STORIES.size()
	if n<0: return [STORIES[i].title,"单人剧情","story_"+str(i)]
	var item:Dictionary=Book.PROGRAMS[n]
	return [item.title,"竞速对抗" if item.get("race",false) else "双人合作","script_"+str(n)]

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
