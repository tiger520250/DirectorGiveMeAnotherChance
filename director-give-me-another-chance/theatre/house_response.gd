@tool
extends RefCounted
## 前排只观察舞台，不写剧本进度、评分或主字幕。房主选定反应，双方按同一时钟播放。
const Improvisation=preload("res://actions/improvisation.gd")
var improv:=Improvisation.new()
const TRICKS:={
	"sky_split":["tilt","mirror"],"one_palm":["tilt","gasp"],"elbow_stand":["shock","lean"],
	"scissors":["tilt","wave"],"bridge":["tilt","lean"],"sneak":["listen","hush"],
	"high_kick":["shock","gasp"],"flamingo":["tilt","lean"],"star_pose":["applaud","mirror"],
	"victory":["nod","mirror"],"crossed":["listen","laugh"]}
const LINES:={
	"sky_split":["倒着劈了个叉！","脚尖都快碰到星星了！"],"one_palm":["只剩一只手了！","这手得多稳啊！"],
	"elbow_stand":["手肘也能撑住？"],"scissors":["倒着踩楼梯呢！"],"bridge":["搭了座小桥！"],
	"sneak":["嘘，悄悄过去……"],"high_kick":["这腿抬得真高！"],"flamingo":["像只火烈鸟！"],
	"star_pose":["台上也有颗星星！"],"victory":["我也会！","一起举手！"],"crossed":["两只手打结啦！"],
	"wave":["他看见我了！","这边，这边！"],"wobble":["当心！","稳住……"],
	"recover":["接住了！","好险！"],"flip":["倒过来了！"],"pose":["漂亮！"],
	"small":["好！","这一手漂亮！","稳！"],
	"menu":["他在跟我打招呼！","今天谁坐第一排？","还没开演就满座了。"],
	"practice":["这招得记下来！","刚才那步，再走一次？","我也跟着抬脚了。"],
	"board":["跟影子一模一样！","站稳……漂亮！","这腰是怎么弯的？"],
	"props":["小心，杯子！","那箱子可不轻。","道具也有戏份？"],
	"letter":["信封里写了什么？","轻点，别把纸撕了。","她还在等他呢……"],
	"ring":["戒指藏好了吗？","她会答应吗？","坐近点，别错过！"],
	"dance":["跟上拍子！","月亮和星星，绝配！","这段我也会跳。"],
	"race":["谁先冲线？","我押左边那位！","别眨眼，要起跑了！"],
	"fall":["哎哟！疼不疼？","椅子都吓我踢翻了！","这下算即兴吗？"],
	"cheer":["好！","再来一次！","这一下漂亮！","我就知道能行！"],
	"beat":["一、二，转！","这一步真齐！","合拍！"],
	"miss":["哎，慢了半拍。","跟住鼓点！","这一拍飞了！"],
	"pass":["又过一关！","冲啊！","快看，门开了！"],
	"hush":["嘘……听他说。","后排也听见啦！","这句有味道！"],
	"look":["这眉毛会说话！","他在看我吗？","这眼神，绝了！"],
	"tense":["快，来不及了！","就差一点了！","倒数了！"],
	"quiet":["别出声……","我有点不敢看。","给她一点时间。"],
	"director":["眼神！别丢！","好，保持住。","漂亮，记下这条！","这才叫入戏。"]}
const MOODS:={"wave":["nod","wave"],"wobble":["shock","lean"],"recover":["nod","sparse"],"flip":["shock","gasp"],"pose":["listen","lean"],"small":["nod","sparse"],"fall":["shock","gasp"],"cheer":["applaud","clap"],"pass":["nod","sparse"],"beat":["nod","sparse"],"miss":["despair","gasp"],"tense":["prompt","gasp"],"quiet":["nod","tear"],"look":["nod","laugh"],"hush":["listen","hush"],"director":["prompt","watch"]}
var key:=""
var text:=""
var at:=-20.0
var seat:=0
var serial:=0
var previous:={}
var turns:={}
var lane:=""
var idle_at:=0.0
var last_tap:=-10.0
var last_fan:=-10.0
var focus:=800.0
var gesture_until:=0.0
var danger_since:=-1.0
var peak_danger:=false
var was_raised:=false
var was_inverted:=false
var was_ready:=false

# 只在姿势发生变化时回应；拖动中的反馈不占用字幕或音效。
func _gesture(s,d) -> String:
	var b=s.body
	var hands:float=minf(b.controls[b.HAND].y,b.controls[b.HAND+1].y)
	var raised:bool=hands<b.controls[b.HEAD].y-(8 if was_raised else 38)
	var inverted:bool=b.controls[b.HIP].y+65<b.controls[b.HEAD].y and b.pinned.has(true)
	var ready:bool=d!=null and d.phase=="play" and not d.race and d.me>=0 and d.passed[d.me]
	var event:=""
	if b.danger>0.23 and not b.fallen:
		if danger_since<0: danger_since=s.time
		if not peak_danger and s.time-danger_since>0.12:
			peak_danger=true
			event="wobble"
	elif b.danger<0.08 or b.fallen:
		if peak_danger and not b.fallen: event="recover"
		peak_danger=false
		danger_since=-1.0
	if event=="" and s.time>=gesture_until:
		if inverted and not was_inverted: event="flip"
		elif ready and not was_ready: event="pose"
		elif raised and not was_raised and not inverted and not b.fallen: event="wave"
	was_raised=raised
	was_inverted=inverted
	was_ready=ready
	if event!="": gesture_until=s.time+1.5
	return event
var heard:=-1
const CUES:={"one_palm":"gasp","elbow_stand":"gasp","high_kick":"gasp","sneak":"hush","sky_split":"scattered_claps","star_pose":"scattered_claps","fall":"gasp","tense":"pencil","small":"scattered_claps","beat":"scattered_claps","miss":"slip"}

# 每个前排反应只发声一次；迟到的快照和切景不补播。
func sound_tick(s) -> void:
	if serial==heard: return
	heard=serial
	if s.detail.visible or s.time-at>0.65 or s.time-at< -0.15 or not s._pending.is_empty() or s.farewell or s.intermission: return
	if key=="beat" and serial%3==0:
		s.sound.cue("heel_pair",1.0,-4.0)
		return
	if CUES.has(key): s.sound.cue(CUES[key],1.0,-4.0 if s.detail.visible or s.actor_speaking else 0.0)

func play(s,kind:String,with_line:=true) -> void:
	var options:Array=LINES[kind]
	var i:int=turns.get(kind,0)
	turns[kind]=i+1
	serial+=1
	seat=(serial*3)%5
	key=kind
	text=options[i%options.size()] if with_line else ""
	at=s.time
	idle_at=at+7.0+float(serial%4)

func snapshot() -> Array:
	return [key,text,at,seat,serial,focus]

func receive(data) -> void:
	if not data is Array or data.size()!=6 or not data[5] is float or not is_finite(data[5]): return
	focus=clampf(data[5],0,1600)
	if not data[0] is String or not LINES.has(data[0]): return
	if not data[1] is String or not data[2] is float or not is_finite(data[2]) or not data[3] is int or not data[4] is int: return
	key=data[0]
	text=data[1].left(18)
	at=data[2]
	seat=clampi(data[3],0,4)
	serial=data[4]

func advance(s,m) -> void:
	if not s.room or s.room.guest or s.intermission or s.farewell or s.room.departing(): return
	var run=s.show_run
	var d=s.room.dance if s.room.dancing() else null
	var r=d.race if d else null
	focus=lerpf(focus,clampf(s.body.controls[s.body.HEAD].x+s.body.position.x,0,1600),0.14)
	var gesture:=_gesture(s,d)
	var scene:String="menu" if s.menu else ("board" if s.training else ("props" if s.props.room else "practice"))
	if d: scene="race" if d.competitive else "dance"
	elif run.state!="": scene="ring" if run.proposal() else "letter"
	var context:=scene+":"+str(s.menu)+":"+str(d.phase if d else run.state=="review")+":"+str(d.edition if d else 0)
	var now:={"fell":s.body.fallen,"talk":s.actor_speaking,"face":s.body.rig.expression.expression_name(),"detail":s.detail.visible,
		"pass":r.steps[0]+r.steps[1] if r else 0,"hits":d.hits if d else 0,"miss":d.missed.size() if d else 0,
		"late":(r.time_left<10 if r else (d.remaining<5 and d.phase=="play" if d else run.live() and run.reception.urged)),
		"read":run.read_letter,"given":run.handed or run.presented,"tasks":s.tasks.done.count(true),"finished":r!=null and (r.times[0]>=0 or r.times[1]>=0)}
	var old:=previous
	previous=now
	if lane!=context:
		lane=context
		improv=Improvisation.new()
		idle_at=s.time+1.3
		text=""
		at=-20.0
		if (d and d.phase=="review") or run.state=="review": play(s,"cheer" if d or run.successful() else "quiet")
		return
	if s._pending!="" or s.curtain_call or s.room.panel_open: return
	if last_tap!=m.nod_at or last_fan!=m.cheer_at:
		last_tap=m.nod_at
		last_fan=m.cheer_at
		play(s,"director" if last_tap>last_fan else "cheer",false)
		return
	var event:=""
	var trick:="" if s.detail.visible else improv.observe(s.body.controls,s.body.contacts,s.time)
	if now.finished and not old.finished: event="cheer"
	elif now["pass"]>old["pass"]: event="pass"
	elif now.hits>old.hits: event="beat"
	elif now.miss>old.miss: event="miss"
	elif now.fell and not old.fell: event="fall"
	elif now.late and not old.late: event="tense"
	elif now.given and not old.given: event="cheer" if run.proposal() else "quiet"
	elif now.read and not old.read: event="quiet"
	elif now.tasks>old.tasks: event="small"
	elif trick!="" and (s.time-at>1.1 or key in ["wave","wobble","flip","pose","practice","menu","recover"]):
		event=trick
		improv.reacted(s.time)
	elif gesture!="" and not s.detail.visible and (s.time-at>0.9 or key in ["menu","practice","dance","wave","wobble","pose"]): event=gesture
	elif s.time-at>1.8:
		if now.talk and not old.talk: event="hush"
		elif old.detail and not now.detail and now.face!="平静": event="look"
		elif s.time>=idle_at and not s.detail.visible:
			event="director" if serial%3==2 else scene
	if event!="":
		var speak:bool=TRICKS.has(event) or (event in ["fall","cheer","miss","tense"] and s.time-at>2.6)
		play(s,event,speak and run.reception.remark_left<=0 and not s.actor_speaking)

# 每次选前排两位，偶尔再加后排一位。座号由同步的事件序号决定。
func clap_delay(id:int) -> float:
	var first:=serial%7
	if id==15+first: return 0.0
	if id==15+(first+3)%7: return 0.215
	if serial%3==0 and id==1+(first+5)%10: return 0.92
	return -1.0

func mood(t:float) -> Array:
	if t<at or t-at>2.4: return []
	if TRICKS.has(key): return TRICKS[key]
	return MOODS.get(key,["listen","hush"])

func draw(c,t:float) -> void:
	var a:=t-at
	if a<0 or a>2.4: return
	var u:=smoothstep(0,0.16,a)*(1-smoothstep(2.04,2.4,a))
	var director:=key=="director"
	var center:=Vector2(1134 if director else 163+seat*20,757-13*u)
	if text!="" and not c.theatre.detail.visible:
		var font:Font=c.theatre.hud.heavy
		var n:=22
		var w:=font.get_string_size(text,0,-1,n).x
		var half:=w/2+15
		var color:=Color(c.GOLD if director else c.PAPER,u)
		var ink:=Color("161a21",u)
		for b in [4,0]:
			var r:=Rect2(center-Vector2(half,19),Vector2(half*2,38)).grow(b)
			c.draw_rect(r,ink if b else color,true,-1,true)
		var tail:=center+Vector2(half-15 if director else -half+18,18)
		c.draw_colored_polygon([tail,tail+Vector2(20,0),tail+Vector2(21 if director else 6,13)],color)
		var baseline:=center+Vector2(-w/2,(font.get_ascent(n)-font.get_descent(n))/2)
		c.draw_string(font,baseline.round(),text.left(ceili(a*24)),0,-1,n,ink)
	if key=="cheer":
		for i in 18:
			var k:=clampf((a-0.05*(i%6))/1.35,0,1)
			var p:=Vector2(34+70*i,850-136*sin(PI*k))+Vector2(23*sin(i+k*7),17*sin(i*2))
			var v:=Vector2.from_angle(i+9*k)*6
			c.draw_line(p-v,p+v,Color(c.GOLD if i%2 else Color("f15638"),sin(k*PI)),5,true)
