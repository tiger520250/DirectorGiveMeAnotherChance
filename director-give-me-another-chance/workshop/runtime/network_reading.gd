extends RefCounted
## 同一封信只在持有人打开的会话内共享。每人的已读词由舞台分别保存。
const Letter = preload("res://props/letter.gd")
var session: Node
var play: Node
var local := ""
var partner := ""
var serial := 0
var received := 0
var ticket := 0
var invitation := 0
var joining := false
var personal := false
var previous := []
var remote_page := []
var private_id:=""
var private_ticket:=0

func reset(show: Node) -> void:
	session=show
	play=show.play
	local=""
	partner=""
	serial=0
	received=0
	ticket=0
	invitation=0
	joining=false
	personal=false
	previous=[]
	remote_page=[]
	private_id=""
	private_ticket=0

func joined(page) -> bool:
	return joining and invitation==ticket and local==partner and play.items.get(local)==page and play.ensemble.owner(page)==play.remote_role

func offered():
	if not is_instance_valid(session) or partner=="" or invitation==0 or play.stage.detail.visible or session.run.finished: return null
	var page=play.items.get(partner)
	if not page or play.personal.has(partner) or play.ensemble.owner(page)!=play.remote_role: return null
	return page

func local_event(id: String, status: String) -> void:
	if not is_instance_valid(session) or session.stopped or session.epoch!=session.run.act_epoch: return
	if status=="opened":
		local=id
		personal=play.personal.has(id)
		reported.clear()
		joining=not personal and not play.items[id].lifted()
		ticket=invitation if joining else serial+1
		previous=[]
		if joining and not remote_page.is_empty(): _merge(remote_page)
	if local!=id: return
	_publish(status)
	if status!="opened":
		local=""
		joining=false
		previous=[]

func tick() -> void:
	if partner!="" and not play.personal.has(partner) and play.ensemble.owner(play.items[partner])!=(play.remote_role if invitation!=0 else play.role): _dismiss()
	if local=="": return
	if joining and (partner!=local or invitation!=ticket):
		play.stage.detail.close()
		return
	_publish("moving")

func _publish(status: String) -> void:
	var view=play.stage.detail.view
	if not view or view.letter!=play.items.get(local): return
	var page=view.letter
	if personal:
		if play.replica: _publish_personal(page,view.seen,status)
		return
	var state:=[Vector3(page.tear,page.pull,page.unfold),view.glove,view.gaze,view.gesture,view.seen]
	if status=="moving" and previous==state and session.seq%12!=0: return
	# 拆封、抽出、展开和释放是持久状态，不能只靠下一次光标广播恢复。
	var reliable:bool=status!="moving" or previous.is_empty() or previous[4]!=state[4] or previous[3]!=state[3]
	if not reliable:
		for axis in 3:
			if previous[0][axis]<1.0 and state[0][axis]>=1.0:
				reliable=true
				break
	previous=state.duplicate(true)
	serial+=1
	session._send("page",[local,serial,ticket,joining,status]+state,reliable)

# 个人信件只向房主报告剧情结果，不传手势、逐字遮罩或未解锁的词库。
func _publish_personal(page,seen:Array,status:String) -> void:
	if status=="moving" and previous==seen: return
	previous=seen.duplicate(true)
	if status=="opened": _receipt("opened")
	for clue in play._clue_index.get(local,{}):
		if play.Lines.exposed(page,seen,clue) and not reported.has(clue):
			reported[clue]=true
			_receipt("revealed",clue)
	if status in ["completed","cancelled"]: _receipt(status)

var reported:={}
func _receipt(status:String,clue:="") -> void:
	serial+=1
	session._send("reading_result",[local,serial,ticket,status,clue])

func receive_result(msg:Array) -> void:
	if play.replica or msg.size()!=9 or not msg[4] is String or not msg[5] is int or not msg[6] is int or not msg[7] is String or not msg[8] is String: return
	var id:String=msg[4]
	var status:String=msg[7]
	var clue:String=msg[8]
	if msg[5]<=received or msg[6]<1 or not play.personal.has(id) or not play.items.get(id) is Letter: return
	if status!="revealed" and clue!="": return
	if status=="opened":
		if msg[6]!=msg[5] or play.copies.samples.get(id,{}).get("grips",[]).size()!=1: return
		private_id=id
		private_ticket=msg[6]
	elif private_id!=id or msg[6]!=private_ticket: return
	elif status=="revealed":
		if not play._clue_index.get(id,{}).has(clue) or not Array(play.items[id].lines).any(func(line):return line.contains(clue)): return
		if play.copies.samples.get(id,{}).get("grips",[]).size()!=1: return
		if not play.partner_clues.has(id): play.partner_clues[id]={}
		if play.partner_clues[id].has(clue): return
		play.partner_clues[id][clue]=true
	elif status in ["completed","cancelled"]:
		if status=="completed" and play.copies.samples.get(id,{}).get("grips",[]).size()!=1: return
		private_id=""
		private_ticket=0
	else: return
	received=msg[5]
	var moment:={"kind":"detail","role":play.remote_role,"ref":id,"status":status,"act_epoch":session.epoch}
	if status=="revealed":
		moment.kind="read"
		moment.value=clue
	play.moments.append(moment)
	if status=="completed": play.moments.append(moment.merged({"kind":"read"},true))

func _dismiss() -> void:
	var close_joined:=joining and local==partner and partner!=""
	partner=""
	invitation=0
	remote_page=[]
	if close_joined: play.stage.detail.close()
	elif local!="" and play.stage.detail.view: play.stage.detail.view.partner_tool=-1
	play.stage.hud.queue_redraw()

func _merge(packet: Array) -> void:
	var view=play.stage.detail.view
	if view and local==packet[4]: view.partner_read(packet[10],packet[11],packet[12],packet[13])

func _valid(page, msg: Array) -> bool:
	if not msg[9] is Vector3 or not msg[9].is_finite() or msg[9]!=msg[9].clamp(Vector3.ZERO,Vector3.ONE): return false
	if msg[9].x<1 and msg[9].y>0 or msg[9].y<1 and msg[9].z>0: return false
	for i in [10,11]:
		if not msg[i] is Vector2 or not msg[i].is_finite() or msg[i].length()>900: return false
	if not msg[12] is int or msg[12] not in [-1,0,3] or not msg[13] is Array: return false
	var lines:=PackedStringArray(["致亲爱的你"])
	lines.append_array(page.lines)
	if msg[13].size()!=lines.size(): return false
	for i in lines.size():
		var flags=msg[13][i]
		if not flags is PackedByteArray or flags.size()!=lines[i].length(): return false
		for value in flags:
			if value>1 or value==1 and msg[9].y<1: return false
		if msg[8]=="completed" and (msg[9].z<1 or flags.has(0)): return false
	return true

func receive(msg: Array) -> void:
	if msg.size()!=14 or not msg[4] is String or not msg[5] is int or msg[5]<=received: return
	if not msg[6] is int or msg[6]<1 or not msg[7] is bool or not msg[8] is String or msg[8] not in ["opened","moving","completed","cancelled"]: return
	var id:String=msg[4]
	var page=play.items.get(id)
	if not page is Letter or not _valid(page,msg): return
	if play.personal.has(id): return
	if msg[7]:
		if local!=id or joining or msg[6]!=ticket or play.ensemble.owner(page)!=play.role: return
	elif play.ensemble.owner(page)!=play.remote_role: return
	var opening:bool=msg[8]=="opened"
	if opening and not msg[7] and msg[6]!=msg[5]: return
	if not opening and (partner!=id or remote_page.is_empty() or remote_page[6]!=msg[6] or remote_page[7]!=msg[7]): return
	received=msg[5]
	partner=id
	invitation=0 if msg[7] else msg[6]
	remote_page=msg
	var before:int=page.step()
	page.tear=maxf(page.tear,msg[9].x)
	page.pull=maxf(page.pull,msg[9].y)
	page.unfold=maxf(page.unfold,msg[9].z)
	if before!=page.step(): page.queue_redraw()
	if local==id: _merge(msg)
	if not play.replica:
		var moment:={"kind":"detail","role":play.remote_role,"ref":id,"status":msg[8],"act_epoch":session.epoch}
		if msg[8]!="moving": play.moments.append(moment)
		play.observe_letter(page,msg[13],true)
		if msg[8]=="completed": play.moments.append(moment.merged({"kind":"read"},true))
	if msg[8] in ["completed","cancelled"]: _dismiss()
	elif opening: play.stage.hud.queue_redraw()
