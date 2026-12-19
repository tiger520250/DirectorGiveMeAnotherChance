extends RefCounted
## 演员在本机按训练室规则取样。只有房主累计两人同时合拍的时间、切拍和结算。
const Book = preload("res://plays/ballroom.gd")
const Session = preload("res://actions/session.gd")
const Cards = preload("res://theatre/dance_cards.gd")
var solo:=false
var partner
var room
var stage
var cards := Cards.new()
var phase := ""
var edition := 0
var beat := 0
var prepared := [false,false]
var passed := [false,false]
var scores := [0,0]
var hint := ""
var spoken := false
var reply := ""
var reply_time := 0.0
var remaining := 0.0
var together := 0.0
var stale := 0.0
var age := 0.0
# 选角、准备按连接顺序保存。站位、判定和台词一律按剧中角色索引。
const Race=preload("res://lan/race.gd")
var program: Dictionary:
	get: return Book.PROGRAMS[edition]
var competitive: bool:
	get: return program.get("race",false)
var race:Race
const ROLE_RECTS := [Rect2(395,225,213,60),Rect2(621,225,213,60)]
const PREVIEW := [1020.0,1250.0]
var cast := [-1,-1]
var player: int
var me: int:
	get: return cast[player]
var revision := 0
var rules := {}
var hits := 0
var missed := []
var hold: float:
	get: return program.get("hold",0.0)
var book: Array:
	get: return (race.course.gates if race else Race.Course.CHECKS) if competitive else program.beats
var cue: Array:
	get: return [] if competitive else book[beat]

func _init(session) -> void:
	room=session
	stage=session.stage
	player=int(room.guest)
	for rule in Session.BOARDS: rules[rule.id]=rule

func partner_title() -> String: return "对手" if competitive else "舞伴"
func can_pose() -> bool: return phase=="bill" or (phase=="play" and (not race or race.playing()))
func clear_play() -> void:
	if partner:
		stage.partner.body.terrain=stage.partner.activities.floor_for_actor
		stage.partner.reset(false)
		stage.partner.set_physics_process(true)
		partner=null
	if race:
		race.stop()
		race=null
	stage.body.show()

func active() -> bool: return phase!=""
func mark() -> float: return 533.0 if me==0 else 1067.0
func face(i:int) -> String:
	if phase=="bill": return ""
	if race: return race.goal("face")
	return cue[3][i] if cue.size()>3 else ""
func line(i:int) -> String:
	if phase=="bill": return ""
	if race: return race.goal("voice")
	return cue[4][i] if cue.size()>4 else ""
func target(i:int): return rules[cue[2][i]]

func _transition(key:String) -> void:
	if not room.guest:
		room.epoch+=1
		room._send(["dance",room.epoch,"scene",key,edition,cast[0],cast[1]])
	if room.world: room.world.clear()
	room.panel_open=false
	room.entrance=0
	stage.pointer.cancel()
	stage.detail.close()
	if not race: stage.body.position=Vector2.ZERO
	stage._pending=key
	stage.wipe=0
	stage._break=false
	if key=="bill":
		phase="opening"
		stage.marquee.press("bill")
		if not room.guest: stage.sound.cue("tear")

func change_scene(key:String) -> void:
	clear_play()
	age=0
	stage.opener.home_x=867.0 if room.guest else stage.opener.HOME
	if key=="dance_home":
		phase=""
		stage._show_menu()
		return
	if key in ["bill","dance_bill"]:
		if not stage.menu: stage._show_menu()
		phase="bill"
		if key=="bill": cast=[-1,-1]
		revision=0
		stage.opener.home_x=PREVIEW[player]
		stage.opener.start(stage.body)
		stage.opener.beat=player*3.3
		stage.pointer.reset_selection()
		stage.get_node("Title").hide()
		stage.marquee.torn=""
		stage.say("",0)
		_select(edition)
		if not room.guest: _ready_check()
		return
	stage._rehearse()
	stage.partner.reset(false)
	stage.tasks.enabled=false
	stage.body.extension_left=0
	stage.props.items.clear()
	stage.body.foot_barrier=_dance_edge
	for n in ["Props","Wings","Training","Risers"]: stage.get_node(n).hide()
	if competitive:
		phase="play"
		race=Race.new()
		race.begin(room)
		return
	stage.body.reset_pose(mark())
	if solo:
		partner=preload("res://plays/dance_partner.gd").new(stage.partner,1600-mark())
	hits=0
	missed=[]
	_next(0)

func _dance_edge(_from:Vector2,goal:Vector2,_depth:float) -> float:
	return clampf(goal.x,260,1340)

func notes() -> Array:
	var lines:Array=program.notes.duplicate()
	if competitive: lines[5]=lines[5]%Race.Course.SECONDS
	elif program.get("silent",false):
		lines[4]=lines[4]%hold
		lines[5]=lines[5]%book.size()
	else: lines[3]=lines[3]%[book.size(),hold]
	if solo:
		if competitive:
			lines[0]="单人计时 · 一个人闯过五关。"
			lines[1]="从左向右出发，留意右侧闯关单。"
			lines[5]="限时 %d 秒，冲线即停表。"%Race.Course.SECONDS
		else: lines[1]="选一个角色，另一位由舞伴出演。"
	return lines

func _select(index:int) -> void:
	edition=index
	prepared=[false,solo]
	if solo and me<0: cast=[0,1]
	age=0

func _ready_check() -> void:
	room._send(["dance",room.epoch,"ready",edition,revision,cast[0],cast[1],prepared[0],prepared[1]])
	if prepared[0] and prepared[1] and cast.has(0) and cast.has(1): _transition("dance_play")

func _choose(slot:int,role:int) -> void:
	# 同一角色有两个请求时，先到者保留，另一端收到最新名单。
	if role!=cast[1-slot] or role==-1:
		cast[slot]=role
		prepared[slot]=false
	_ready_check()

func _bill_command(key:String) -> void:
	if key.begins_with("script_") and not room.guest:
		var page:=key.trim_prefix("script_").to_int()
		if page==edition or page not in range(Book.PROGRAMS.size()): return
		revision+=1
		_select(page)
		_ready_check()
	elif key in ["role_0","role_1"]:
		var role:=int(key=="role_1")
		if solo:
			cast=[role,1-role]
			stage.sound.cue("tap")
			return
		if role==cast[1-player]: return
		if role==me: role=-1
		if room.guest: room._send(["dance",room.epoch,"choose",revision,role])
		else: _choose(player,role)
		stage.sound.cue("tap")
	elif key=="dance_ready" and me>=0:
		if room.guest: room._send(["dance",room.epoch,"accept",revision,me,not prepared[player]])
		else:
			prepared[player]=not prepared[player]
			_ready_check()
		stage.sound.cue("tap")

func command(key:String) -> bool:
	if not active():
		if stage._pending!="": return true
		if key!="bill" or room.guest or not stage.menu: return false
		_transition("bill")
		return true
	if stage._pending!="": return true
	if key in ["dance_home","dance_bill"]:
		if room.guest: room._send(["dance",room.epoch,"leave"])
		else: _transition(key)
		return true
	if phase=="bill":
		if key in ["face","talk"]: return false
		_bill_command(key)
		return true
	if phase=="play" and race: return race.command(key)
	return key not in ["face","talk","exit","depart"]

func buttons() -> Dictionary:
	var b:={"dance_home":Rect2(44,44,160,66)}
	if phase=="bill":
		stage.add_performer_buttons(b)
		b.dance_home=stage.show_run.PROGRAM_BACK
		if not room.guest:
			stage.show_run.catalog.buttons(b,null,self)
		for i in 2:
			if solo or cast[1-player]!=i: b["role_"+str(i)]=ROLE_RECTS[i]
		if me>=0: b.dance_ready=stage.show_run.PROGRAM_CONFIRM
	elif phase=="review":
		if not room.guest: b.dance_bill=Rect2(624,550,352,68)
	elif phase=="play":
		if race:
			race.buttons(b)
			return b
		if face(me)!="": b.face=Rect2(34,376,156,145)
		if line(me)!="" and not spoken: b.talk=Rect2(34,535,156,129)
	return b

func _next(index:int) -> void:
	stage.detail.close()
	stage.pointer.cancel()
	age=0
	together=0
	stale=1
	passed=[false,false]
	scores=[0,0]
	spoken=false
	hint=""
	if index>=book.size():
		phase="review"
		stage.sound.cue("clap" if hits==book.size() else "bow")
		if hits==book.size(): stage.get_node("House").motion.cheer_at=stage.time
		return
	phase="play"
	beat=index
	remaining=cue[1]
	if partner: partner.begin(self)
	if index==0: stage.sound.cue("chime")

func voice(text:String) -> void:
	if race:
		race.voice(text)
		return
	if phase!="play" or line(me)=="": return
	if text==line(me).replace(" ",""): spoken=true
	room._send(["dance",room.epoch,"line",beat,text.left(10)])

func _sample() -> void:
	var result:=Session.Eval.evaluate(Session.Sample.new(stage.body,&"dancer"),target(me))
	scores[me]=floori(result.score)
	hint=result.reason
	var view=stage.detail.view
	var jaw:float=view.original_jaw if view and view.get("original_jaw")!=null else -1.0
	if not stage.body.rig.expression.matches_expression(face(me),jaw): hint=face(me)
	elif line(me)!="" and not spoken: hint="说「"+line(me).replace(" ","")+"」"
	elif stage.detail.visible: hint="回到舞台定格"
	passed[me]=hint.is_empty() and result.score>=target(me).threshold

func advance(dt:float) -> void:
	if not active() or stage._pending!="": return
	age+=dt
	if phase!="play": return
	if race:
		race.advance(dt)
		return
	reply_time=maxf(0,reply_time-dt)
	_sample()
	if room.guest: return
	stale+=dt
	if partner: partner.advance(self,dt)
	elif stale>0.24: passed[1-me]=false
	remaining=maxf(0,remaining-dt)
	together=together+dt if passed[0] and passed[1] else 0.0
	if together<hold and remaining>0: return
	var success:=together>=hold
	room._send(["dance",room.epoch,"next",beat,success])
	_finish(success)

func _finish(success:bool) -> void:
	if success: hits+=1
	else: missed.append(str(beat+1))
	_next(beat+1)

func snapshot() -> void:
	if phase!="play" or stage._pending!="": return
	if race:
		race.snapshot()
		return
	room._send(["dance",room.epoch,"clock",beat,passed[me],scores[me],remaining,together],false)

func _valid_cast(a:Variant,b:Variant) -> bool:
	return a is int and b is int and a in [-1,0,1] and b in [-1,0,1] and (a==-1 or a!=b)

func receive(p:Array) -> void:
	if p.size()<3 or not p[1] is int: return
	if p[2]=="scene":
		if not room.guest or p.size()!=7 or p[1]<=room.epoch or p[3] not in ["bill","dance_home","dance_bill","dance_play"] or not p[4] is int or p[4] not in range(Book.PROGRAMS.size()): return
		if not _valid_cast(p[5],p[6]) or (p[3]=="dance_play" and -1 in [p[5],p[6]]): return
		cast=[p[5],p[6]]
		room.epoch=p[1]
		edition=p[4]
		_transition(p[3])
		return
	if p[1]!=room.epoch or not active(): return
	if race and p[2]!="leave":
		race.receive(p)
		return
	match p[2]:
		"leave":
			if not room.guest: _transition("dance_home")
		"choose":
			if room.guest or phase!="bill" or p.size()!=5 or p[3]!=revision or not p[4] is int or p[4] not in [-1,0,1]: return
			_choose(1,p[4])
		"accept":
			if room.guest or phase!="bill" or p.size()!=6 or p[3]!=revision or p[4]!=cast[1] or cast[1]<0 or not p[5] is bool: return
			prepared[1]=p[5]
			_ready_check()
		"ready":
			if not room.guest or phase!="bill" or p.size()!=9 or not p[3] is int or p[3] not in range(Book.PROGRAMS.size()) or not p[4] is int or p[4]<revision: return
			if not _valid_cast(p[5],p[6]) or not p[7] is bool or not p[8] is bool: return
			revision=p[4]
			if p[3]!=edition: _select(p[3])
			cast=[p[5],p[6]]
			prepared=[p[7],p[8]]
		"next":
			if room.guest and phase=="play" and p.size()==5 and p[3]==beat and p[4] is bool: _finish(p[4])
		"line":
			if phase!="play" or p.size()!=5 or p[3]!=beat or not p[4] is String: return
			reply=p[4].left(8)
			reply_time=2.0
			stage.sound.cue("actor")
		"clock":
			if phase!="play" or p.size()!=8 or p[3]!=beat or not p[4] is bool or not p[5] is int: return
			if not p[6] is float or not p[7] is float or not is_finite(p[6]) or not is_finite(p[7]): return
			passed[1-me]=p[4]
			scores[1-me]=clampi(p[5],0,100)
			stale=0
			if room.guest:
				remaining=p[6]
				together=p[7]
