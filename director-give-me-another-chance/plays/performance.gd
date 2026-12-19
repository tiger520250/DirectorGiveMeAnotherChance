extends RefCounted
## 单场演出的临时状态。剧目只读；演前与谢幕后不接收舞台输入。
const Book = preload("res://plays/scene_book.gd")
const Body = preload("res://theatre/body.gd")
const FIRST = preload("res://plays/letter.tres")
const SECOND = preload("res://plays/proposal.tres")
const Ring = preload("res://props/ring.gd")
var sheet = preload("res://theatre/cue_sheet.gd").new()
var reception = preload("res://plays/reception.gd").new()
var book: Book = FIRST
var catalog=preload("res://plays/program_index.gd").new()
var ring
var presented := false
var page := 0
var missed_direction := ""

func proposal() -> bool:
	return book.token=="Ring"

func offering() -> bool:
	if not proposal() or not ring or not ring.lifted() or ring.grips[0]>=2: return false
	return stage.body.kneeling>=0 and not stage.body.fallen and stage.body.controls[ring.grips[0]].y<stage.body.rig.position.y-65 and absf(stage.body.rig.position.x-mate.body.rig.position.x)<410

var state := ""
class Track:
	var step: int
	var progress := 0.0
	func _init(start: int) -> void:
		step = start

var door_track := Track.new(0)
var bag_track := Track.new(2)
var entry_step: int:
	get: return door_track.step if door_track.step<2 else bag_track.step
var entry_progress: float:
	get: return door_track.progress if door_track.step<2 else bag_track.progress
const INSIDE := 1235.0
var left := 0.0
var prompts := 0
var falls := 0
var ending := ""
var spoken := ""
var pending_line := false
var expression := ""
var had_letter := false
var read_letter := false
var handed := false
var caught := false
var doorstep_line := ""
var reply_delay := 0.0
var suggested := ""
var delivery := {}

# 只读本场演员的真实姿势；拿戒指的手决定另一只手的动作。
func direction() -> String:
	if not proposal() or state!="scene": return ""
	var beat := question()
	if not beat.is_empty(): return beat.get("require", "")
	return "offer" if bag_track.step>=5 else ""

func missing_action(for_line := "") -> String:
	var need := "offer" if proposal() and for_line==book.line else direction()
	if need=="": return ""
	var body: Body = stage.body
	var face = body.rig.expression
	# 发音会拉开下颌；结算用进嘴部特写前的表情。
	var view = stage.detail.view
	var jaw: float = view.original_jaw if view and view.get("original_jaw")!=null else -1.0
	var mood: String = face.expression_name(jaw)
	if body.fallen: return "撑地抬胯，先稳住"
	if need=="shock": return "" if face.matches_expression("惊讶",jaw) else "把表情变为惊讶"
	if need=="wink": return "" if mood=="俏皮眨眼" else "把表情变为俏皮眨眼"
	if not ring.lifted() or ring.grips[0] not in [0,1]: return "用手掌拿起戒指"
	if need=="offer":
		if absf(body.rig.position.x-mate.body.rig.position.x)>=410: return "先走近她"
		if body.kneeling<0: return "单膝跪地"
		if not offering(): return "把戒指举到胸前"
		if mood not in book.moods and not face.matches_expression("微笑",jaw): return "把表情变为微笑"
	else:
		var free: int = 1-ring.grips[0]
		if body.carrying[free]: return "腾出另一只手"
		var palm := body.controls[free]
		if need=="heart" and palm.distance_to(body.controls[Body.CHEST])>54: return "把空手放在胸口"
		if need=="raise" and palm.y>body.controls[Body.HEAD].y+38: return "空手举到脸旁"
	return ""

func successful() -> bool:
	return ending==book.signature or (proposal() and ending=="station")

func question() -> Dictionary:
	if state!="scene" or mate.activities.task=="receive": return {}
	return book.followups.get(suggested,{})

func answer_for(text: String) -> Dictionary:
	var options: Dictionary = question().get("answers",{})
	for phrase: String in options:
		if phrase.replace(" ","")==text: return options[phrase]
	return {}

func play_reply(reply: Dictionary) -> void:
	mate._start(reply.get("action","listen"),3.8,reply.say)
	if reply.has("finish"):
		reception.event("beat")
		finish(reply.finish)
	else:
		suggested = reply.next
		reception.event("beat")

var prompt_time := 0.0
var stage
var mate
var letter


func _init(host) -> void:
	stage = host
	mate = stage.partner
	letter = stage.props.get_node("Letter")


func outside() -> bool:
	return state in ["door","invited","walking"]

func live() -> bool:
	return state not in ["", "bill", "review"]


func begin() -> void:
	state = "door"
	stage.tasks.enabled = false
	stage.body.extension_left = 0
	stage.get_node("Training").hide()
	stage.props.set_cast_props(book.scenery)
	if proposal():
		ring = Ring.new()
		stage.props.add_child(ring)
		ring.hide()
	stage.sound.music("score_b" if proposal() else "score")
	mate.body.reset_pose(book.partner_mark)
	mate.cast_in(book, {book.lead: stage.body, book.partner: mate.body})
	mate.hide()
	mate.body.set_physics_process(false)


# 只测量掌心到道具的距离，不修改姿势。场景坐标随舞台卷动。
func contact_hand(key: String) -> int:
	var actor=stage.pointer.body
	if actor.fallen: return -1
	var door = stage.get_node("Door")
	var target: Vector2 = stage.hud.bag_clasp() if key=="bag" else door.KNOCKER+door.position
	var reach := 44.0 if key=="bag" else 55.0
	var hand := -1
	for i in 2:
		if actor.pinned[i] or actor.carrying[i] or (actor==stage.body and i in stage.props.bindings): continue
		var distance: float = (actor.controls[i]+stage.body.position).distance_to(target)
		if distance <= reach:
			reach = distance
			hand = i
	return hand


const PROGRAM_BACK := Rect2(267,591,199,74)
const PROGRAM_CONFIRM := Rect2(504,585,322,84)

func buttons() -> Dictionary:
	if state=="review":
		return {"leave_bill":Rect2(48,45,184,64),"restart":Rect2(1325,43,217,67),"perform":Rect2(1325,121,217,69)}
	if state=="bill":
		var tabs := {"leave_bill":PROGRAM_BACK,"perform":PROGRAM_CONFIRM}
		catalog.buttons(tabs,book,null)
		if book.notes.size()>6: tabs["turn_page"] = Rect2(688,234,146,62)
		return tabs
	var keys := {"pause_show":Rect2(48,45,156,68), "prompt":Rect2(1286,670,251,219)}
	if outside():
		if letter.lifted(): keys["inspect_Letter"] = Rect2(34,216,156,138)
		if stage.body.rig.skin.face: keys["face"] = Rect2(34,376,156,145)
		keys["talk"] = Rect2(34,535,156,129)
	if state=="invited" and contact_hand("enter") >= 0:
		var door = stage.get_node("Door")
		var radius: Vector2 = Vector2.ONE*door.RADIUS
		keys["enter"] = Rect2(door.KNOCKER+door.position-radius,2*radius)
	if (state=="scene" or outside()) and bag_track.step<5 and contact_hand("bag") >= 0:
		keys["bag"] = Rect2(stage.hud.bag_clasp()-Vector2(45,45),Vector2(90,90))
	if state=="scene":
		if (prompt_time>0 or suggested!="") and not question().has("require"): keys["finish"] = Rect2(1360,45,180,68)
	return keys


func cue(event: String, value := "") -> Dictionary:
	return mate._react(event,value,"listen")


func hint() -> String:
	if missing_action()!="": return missing_action()+"。"
	if not question().is_empty(): return question().goal+"："+question().hint
	if state=="door": return "把手放到门环上。"
	if stage.body.fallen: return "先撑地起身，也可以点重演。"
	if state=="invited": return "手搭上门环再点，压下铜环向右推。"
	if state=="walking": return "交替向右拖动两侧膝盖，走过门槛。"
	if state=="swoon": return "快伸出空手，扶住她的肩膀！"
	if state=="finale": return "停一拍……落幕。"
	if mate.activities.task=="receive": return "把信递到她手边。"
	if proposal():
		if entry_step<5: return "把手搭在包扣上再点，取出戒指。"
		if not ring.lifted(): return "把戒指拿回手里。"
		if not offering(): return "向下拖一侧膝盖，再把戒指举到胸前。"
		return "微笑着说：你愿意嫁给我吗？"
	if suggested!="": return "可以接着说，也可以就此谢幕。"
	if entry_step<5: return "把手搭在包扣上再点，解扣、掀盖、抽信。"
	if not letter.lifted(): return "信掉了，拖手去捡起来。"
	if not read_letter: return "点信封，拆信后把眼睛移到最后一行。"
	return "调好表情，选「他／不会／回来／了」，拉动嘴唇。"


func act(key: String) -> void:
	match key:
		"knock":
			if state!="door": return
			doorstep_line = ""
			stage.sound.cue("knock")
			state = "invited"
			var reply := cue("knock")
			mate.reply = ""
			stage.say(reply.say,2.0)
			stage.offstage = true
		"enter":
			if state=="invited" and contact_hand("enter")>=0:
				stage.say("",0)
				stage.detail.open_entry(stage.get_node("Door"))
		"bag":
			if (state=="scene" or outside()) and bag_track.step<5 and contact_hand("bag")>=0: stage.detail.open_entry(stage.body)
		"prompt":
			prompts += 1
			reception.event("prompt")
			prompt_time = 6
			stage.say(hint(),6)
		"finish": finish(suggested if suggested!="" else "silent")


func free_hand() -> int:
	return contact_hand("bag")


func advance_entry(track: Track) -> bool:
	if track.step==4:
		var hand := free_hand()
		if hand<0: return false
		if proposal():
			stage.props.items.append(ring)
			ring.position = stage.body.controls[hand]+Vector2(0,-20)
			ring.show()
			stage.props._attach(ring,hand)
		else: stage.props.unpack_letter(hand)
		had_letter = true
	stage.sound.cue(["latch","slide","latch","paper","chime" if proposal() else "paper"][track.step])
	track.step += 1
	track.progress = 0
	if track==door_track and track.step==2:
		state = "walking"
		mate.show()
	return true


func voice(words: String) -> void:
	if outside():
		stage.sound.cue("actor")
		doorstep_line = words
		reply_delay = 0.48
	elif state=="scene":
		spoken = words
		pending_line = true
		missed_direction = missing_action(words)
		stage.sound.cue("actor")


func finish(result: String) -> void:
	ending = result
	state = "finale"
	left = 3.2
	if expression.is_empty(): expression = stage.body.rig.expression.expression_name()
	if successful(): reception.event("rescue" if caught else "success")
	elif result=="missed": reception.event("fall")
	elif result=="handed": reception.event("beat")
	if successful(): reception.comment("她答应了！")
	elif result=="handed": reception.comment("她要自己看信了。")
	elif result=="caught": reception.comment("还好扶住了。")
	reception.evaluate(self)


func _respond() -> void:
	var response: Dictionary
	if spoken=="信给你" and not proposal():
		if letter.lifted() and letter.grips[0]<2 and mate.activities.task!="receive":
			delivery = question().get("handoff",{})
			var reply := cue("offer")
			mate.activities.exchange()
			if mate.activities.task=="receive": mate._start("walk",4.0,reply.get("say",""))
			suggested = ""
		return
	var answer := answer_for(spoken)
	if question().has("require"):
		if answer.is_empty() or (missed_direction!="" and (suggested!="wait" or spoken==book.line)):
			var retry: String = question().get("retry",question().hint) if missed_direction!="" else "再说一遍，我没听清。"
			mate._start("listen",3.0,retry)
			reception.event("wrong")
			return
	if answer.has("finish") or answer.has("next"):
		expression = stage.body.rig.expression.expression_name()
		play_reply(answer)
		return
	if answer.has("ending"):
		response = answer
		mate._start(answer.action,3.8,answer.say)
	elif proposal() and spoken==book.line and (not ring.lifted() or missed_direction!=""):
		if offering():
			mate._start("look",3.6,"别这么紧张，笑一笑，再问我一次。")
			reception.event("wrong")
			return
		response = cue("pose" if ring.lifted() else "empty")
	else: response = cue("heard",spoken)
	if response.is_empty(): response = cue("noise" if spoken.ends_with("……") else "aside")
	expression = stage.body.rig.expression.expression_name()
	suggested = response.get("ending","aside")
	if suggested=="train":
		presented = true
		reception.event("moved")
		reception.comment("她手里怎么有张车票？")
		return
	if not question().is_empty() and not (proposal() and spoken==book.line):
		reception.event("beat")
		return
	if suggested=="swoon":
		reception.comment("快扶住她！")
		reception.event("smile" if expression in ["微笑","大笑","俏皮眨眼"] else "moved")
		state = "swoon"
		left = 4.5
	else:
		reception.event("wrong")


func timeout_beat(beat: String) -> String:
	var answer: String = book.late_lines.get(beat,"")
	if beat.begins_with("ask:") and not question().is_empty():
		var question_data := question()
		stage.pointer.cancel()
		stage.detail.close()
		pending_line = false
		answer = question_data.late
		mate._start("listen",3.2,answer)
		finish(question_data.get("timeout",suggested))
		return answer
	if beat=="door":
		# 屋内听到了动静，可以直接去开门。
		state = "invited"
	elif beat=="retry" and suggested!="":
		stage.pointer.cancel()
		stage.detail.close()
		finish(suggested)
	elif beat=="receive":
		mate.activities.stop()
	elif beat=="speak" or beat=="pose":
		if suggested=="": suggested = "wait" if proposal() else "silent"
	if answer!="" and not stage.detail.visible:
		stage.say(answer,3.8)
		stage.offstage = outside()
	return answer

func tick(dt: float) -> void:
	if not read_letter and not proposal() and stage.body.reading_memory.has(letter):
		var seen: Array = stage.body.reading_memory[letter]
		read_letter = not seen.back().slice(0,book.line.length()).has(0)
	reception.tick(self,dt)
	sheet.update(self,dt)
	prompt_time = maxf(0,prompt_time-dt)
	if outside():
		if stage.detail.visible: return
		if not doorstep_line.is_empty():
			reply_delay -= dt
			if reply_delay<=0:
				var answer: String = book.doorstep.get("…","谁在外面？")
				for option: String in book.doorstep:
					if option.replace(" ","")==doorstep_line: answer = book.doorstep[option]
				doorstep_line = ""
				stage.say(answer,2.8)
				stage.offstage = true
				stage.sound.cue("actor",1.33,-5.0)
				reception.event("beat")
	if state=="door" and not stage.detail.visible and contact_hand("enter")>=0:
		act("knock")
	elif state=="walking" and not stage.detail.visible and stage.body.rig.position.x>=INSIDE:
		stage.props.clear_offer()
		state = "scene"
		if stage.offstage or stage.actor_speaking: stage.say("",0)
		doorstep_line = ""
		cue("entrance")
		reception.event("beat")
	elif state=="scene":
		if proposal() and offering() and not presented:
			presented = true
			reception.event("beat")
		had_letter = had_letter or letter.lifted()
		
		if stage.detail.visible: return
		if letter.guest_hand>=0:
			handed = true
			if delivery.is_empty(): finish(cue("handed").ending)
			else: play_reply(delivery)
		elif pending_line:
			pending_line = false
			_respond()
	elif state=="swoon":
		left -= dt
		var near_side := 0 if stage.body.rig.position.x < mate.body.rig.position.x else 1
		var shoulder: Vector2 = mate.body.to_local(mate.body.arms[near_side].global_position)
		for i in 2:
			# 先前敲门留下的姿势不应自动接住搭档。
			if stage.body.held==i and not stage.body.fallen and not stage.body.carrying[i] and stage.body.controls[i].distance_to(shoulder)<73:
				caught = true
				cue("caught")
				finish("caught")
				return
		if left<=0:
			mate.body._collapse(1)
			finish("missed")
	elif state=="finale":
		left -= dt
		if left<=0 and stage.pointer.owner_id==stage.Pointer.NONE:
			stage.take_bow()

