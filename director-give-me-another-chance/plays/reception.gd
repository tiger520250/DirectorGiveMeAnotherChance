extends RefCounted
## 一轮只记录一次同类笑点；导演按剧本看，观众按现场反应看。
var director := "watch"
var crowd := "watch"
var age := 0.0
var quiet := 0.0
var last := ""
var events := {}
var scores := {}
var title := ""
var verdict := ""
var reason := ""
var quote := ""
var audience := ""
var flubs := 0
var recovered := false
var elapsed := 0.0
var inverted := 0.0
var previous := Vector2.ZERO
var _sound
var cue_age := 0.0
var cue_id := ""
var urged := false
var recoveries := 0
var best_entry := 0
var best_page := 0

# 每个事件累计自己的用时，关掉特写、重开或反复回弹不会刷新时限。
const BEATS := {
	"door":[12.0,"还没敲门呢。"], "handle":[12.0,"这门环有这么沉吗？"],
	"push":[9.0,"别让它弹回去！"], "walking":[24.0,"就差这几步了。"],
	"bag":[15.0,"东西放在哪儿了？"], "clasp":[10.0,"扣子卡住了？"],
	"flap":[9.0,"再掀高一点！"], "fetch":[12.0,"快拿出来呀。"],
	"tear":[13.0,"信里写了什么？"], "pull":[10.0,"还有一张纸呢。"],
	"unfold":[10.0,"快翻开看看。"], "read":[15.0,"她还在等回信。"],
	"pose":[25.0,"快把戒指举起来！"], "speak":[20.0,"他怎么不说话了？"],
	"retry":[17.0,"这话还能圆回来吗？"], "receive":[10.0,"把手伸近一点。"]
}
var patience := 100.0
var limit := 12.0
var times := {}
var expired := {}
var remark := ""
var remark_left := 0.0
var late_reply := ""
var reply_left := 0.0

func comment(text: String) -> void:
	remark = text
	remark_left = 3.4

func _beat(run) -> String:
	var detail = run.stage.detail
	if run.mate.activities.task=="receive": return "receive"
	if detail.visible and detail.item and not run.read_letter:
		return ["tear","pull","unfold","read"][best_page]
	if detail.visible and detail.view.get("kind")=="bag":
		return ["clasp","flap","fetch"][clampi(best_entry-2,0,2)]
	if run.state=="door": return "door"
	if run.state=="invited": return "push" if run.door_track.step>0 else "handle"
	if run.state=="walking": return "walking"
	if not run.question().is_empty(): return "ask:"+run.suggested
	if run.bag_track.step<5: return "bag"
	if run.proposal() and not run.presented: return "pose"
	if not run.proposal() and not run.read_letter: return ["tear","pull","unfold","read"][best_page]
	return "retry" if run.suggested!="" else "speak"

func stage_beat(run, dt: float) -> void:
	var host = run.stage
	remark_left = maxf(0,remark_left-dt)
	reply_left = maxf(0,reply_left-dt)
	if not run.live() or run.state in ["finale","swoon"]: return
	if host.detail.visible and (host.detail.asking or host.detail.hint_left>0): return
	best_entry = maxi(best_entry,run.bag_track.step)
	best_page = maxi(best_page,run.letter.step())
	var part := _beat(run)
	if part!=cue_id:
		if urged and not times.has(part):
			recoveries += 1
			host.sound.cue("bow",1.08,-5.0)
			if crowd in ["watch","yawn"]: event("beat")
		cue_id = part
		cue_age = times.get(part,0.0)
		limit = run.question().get("seconds",22.0) if part.begins_with("ask:") else BEATS[part][0]
		urged = expired.has(part)
		reply_left = 0
	var old := cue_age
	cue_age += dt
	times[part] = cue_age
	if old<limit-3.0 and cue_age>=limit-3.0: host.sound.cue("knock",1.12,-5.0)
	if cue_age<limit: return
	if not urged:
		urged = true
		expired[part] = true
		patience -= 12.0
		event("idle")
		comment("她还在等你回答。" if part.begins_with("ask:") else BEATS[part][1])
		late_reply = run.timeout_beat(part)
		if run.state=="finale": return
		reply_left = 4.0
	patience = maxf(0,patience-4.0*(cue_age-maxf(limit,old)))
	if patience<=0:
		host.pointer.cancel()
		host.detail.close()
		run.pending_line = false
		run.finish("cut")
		host.say("停！今天就演到这儿。",3.0)
		comment("还没演完就落幕了？")
	elif old<limit+5 and cue_age>=limit+5:
		crowd = "laugh"
		director = "despair"
		age = 0.0
		host.sound.cue("laugh",1.09,-3.0)
		comment("导演要喊停了……")

func event(key: String) -> void:
	age = 0
	quiet = 0
	events[key] = true
	match key:
		"fall", "wrong", "smile":
			flubs += 1
			director = "despair" if flubs>1 or key=="smile" else "frown"
			crowd = "laugh"
		"prompt", "idle":
			director = "prompt"
			crowd = "yawn" if key=="idle" else "watch"
		"acrobat":
			director = "nod"
			crowd = "watch"
		"curtain":
			director = "applaud"
			crowd = "clap"
		"success", "rescue":
			recovered = recovered or flubs>0
			director = "applaud"
			crowd = "clap"
		"moved":
			director = "nod"
			crowd = "tear"
		_:
			director = "nod"
			crowd = "watch"
	if _sound:
		if crowd in ["clap","laugh"]: _sound.cue(crowd)
		if director in ["despair","prompt"]: _sound.cue("director")

func tick(run, dt: float) -> void:
	var host = run.stage
	_sound = host.sound
	if run.live(): stage_beat(run,dt/maxf(0.01,host.stage_rate))
	elapsed += dt
	age += dt
	if age>3.0:
		director = "watch"
		crowd = "watch"
	if host.detail.visible: return
	var where: Vector2 = host.body.rig.position
	if run.state!=last or previous.distance_to(where)>2 or host.body.held>=0:
		last = run.state
		previous = where
		quiet = 0
	if run.state in ["","scene","door","walking","invited"]:
		var b = host.body
		var balanced: bool = b.pinned.has(true) and b.controls[b.HIP].y+55<b.controls[b.HEAD].y and b.controls[b.FOOT].y<b.controls[b.HIP].y and b.controls[b.FOOT+1].y<b.controls[b.HIP].y
		inverted = inverted+dt if balanced else 0.0
		if inverted>=0.55 and inverted-dt<0.55:
			event("acrobat")
			var front=host.get_node("House").motion.response
			if not host.training and not host.room.guest and not (front.TRICKS.has(front.key) and host.time-front.at<2.4):
				front.play(host,"small",false)
		quiet += dt
		if quiet>17 and not run.live():
			event("idle")

func evaluate(run) -> void:
	var faithful: bool = run.successful()
	var matched: bool = run.expression in run.book.moods
	var script := 20+15*int(run.had_letter)+15*int(run.read_letter or run.presented)+25*int(run.spoken==run.book.line or (run.proposal() and faithful))+25*int(faithful)
	var feeling := 25+45*int(matched)+15*int(run.spoken!="")+15*int(faithful)
	var laughs := events.has("fall") or events.has("wrong") or events.has("smile")
	var public_score := 38+33*int(laughs)+24*int(faithful)+15*int(events.has("moved"))+20*int(recovered)+10*int(events.has("acrobat"))-14*int(events.has("idle"))
	var improv: int = 45+25*int(run.handed or run.caught or run.presented)+30*int(recovered)+mini(12,4*recoveries)+15*int(laughs)-5*run.prompts
	scores = {"剧本还原":clampi(script-run.prompts*3,0,100),"表演感染":feeling,"观众满意":clampi(public_score,0,100),"临场发挥":clampi(improv,0,100)}
	title = "救场高手" if recovered else ("天生喜剧人" if laughs else ("台柱子" if faithful else "即兴派"))
	quote = "这次救场漂亮。" if recovered else ("下次照本子来！" if not faithful else ("表情也到位了。" if matched else "再琢磨一下神态。"))
	audience = "笑得椅子都在抖！" if laughs else ("刚才我也屏住了呼吸。" if faithful else "还想看另一种结局。")

	# 戏落幕时拍板。谢幕后自由摆姿不再回写评价。
	verdict = "分支结局"
	reason = run.book.headlines.get(run.ending, "故事走向了另一个结局")
	if faithful:
		verdict = "完美演出" if matched and run.prompts==0 and run.falls==0 else "剧本达成"
	elif run.ending=="missed": verdict = "救场未成"
	if run.ending=="cut":
		verdict = "导演喊停"
		reason = "导演耐心耗尽，演出提前结束"
		title = "导演喊停"
		quote = "下一场，记得接戏。"
		audience = "故事还没讲完呢！"
		director = "despair"
