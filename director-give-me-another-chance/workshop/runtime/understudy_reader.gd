extends RefCounted
## A co-reader sees only the shared sheet while it is open. The owner's eye remains independent.
var readers:={}
var waiting:={}

func reset() -> void:
	readers.clear()
	waiting.clear()

func leave(key:String) -> void:
	var state:Dictionary=readers.get(key,{})
	if not state.is_empty() and is_instance_valid(state.view):
		state.view.partner_tool=-1
		state.view.partner_tools.queue_redraw()
	readers.erase(key)
	waiting.erase(key)

func advance(play,key:String,cue:Dictionary,dt:float) -> void:
	var detail=play.stage.detail
	if cue.is_empty() or not detail.visible or detail.item==null or detail.item!=play.items.get(cue.get("id")) or play.personal.has(cue.get("id")) or play.ensemble.owner(detail.item)!=play.role:
		leave(key)
		if not cue.is_empty(): waiting[key]="等待持信人打开共用信件"
		return
	var view=detail.view
	if not view or not view.has_method("lit_cell"): return
	if detail.item.step()<3:
		leave(key)
		waiting[key]="等待持信人展开信纸"
		return
	if readers.get(key,{}).get("view")!=view:
		leave(key)
		readers[key]={"view":view,"eye":view.DOCK,"row":0,"end":false,"done":false}
	var state:Dictionary=readers[key]
	if state.done: return
	if view.finished():
		play.observe_for(key,detail.item,view.seen)
		if view.lit.is_empty():
			state.done=true
			play.moments.append({"kind":"read","role":key,"ref":cue.id,"status":"completed","act_epoch":play.runner.act_epoch})
		return
	var row:int=state.row
	var last:int=maxi(0,view.rows[row].length()-1)
	var dest:Vector2=view.cell(row,last if state.end else 0)
	var before:Vector2=state.eye
	state.eye=before.move_toward(dest,dt*520.0)
	var marks:Array=view.seen.duplicate(true)
	var a:Vector2=before/view.LIGHT
	var b:Vector2=state.eye/view.LIGHT
	for i in marks.size():
		if not view.exposed(i): continue
		for j in marks[i].size():
			if not marks[i][j] and view.lit_cell(i,j,a,b): marks[i][j]=1
	view.partner_read(view.HAND_DOCK,state.eye,view.EYE,marks)
	play.observe_for(key,detail.item,view.seen)
	waiting[key]="共读第 %d / %d 行"%[row+1,marks.size()]
	if state.eye==dest:
		if state.end: state.row=(row+1)%marks.size()
		state.end=not state.end
