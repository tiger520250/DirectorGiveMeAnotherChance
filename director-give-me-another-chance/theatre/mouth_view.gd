extends Node2D
const DetailInk = preload("res://actors/ink.gd")
const Speech = preload("res://actors/speech.gd")
const Lips = preload("res://theatre/lips.gd")
const INK := Color("161a21")
const GOLD := Color("ffbf39")
const PAPER := Color("fff0bf")
const BLUE := Color("12353d")
const ANCHOR := Vector2(0,19)
const SLOTS := [Vector2(-300,-147),Vector2(300,-147),Vector2(-412,38),Vector2(412,38),Vector2(-284,209),Vector2(284,209)]
const BACKSPACE := Rect2(205,-393,96,84)
const CLEAR := Rect2(306,-393,92,84)
const NOISE := ["呜","哇","啊","唔"]
const CHAT:=Vector2(0,-200)
var chat:ConfirmationDialog
var phrase:LineEdit

func _write_short() -> void:
	if not stage.can_chat(): return
	if not is_instance_valid(chat):
		chat=ConfirmationDialog.new()
		chat.title="即兴说话 · 最多三个字"
		chat.ok_button_text="说出来"
		chat.cancel_button_text="取消"
		chat.theme=preload("res://workshop/ui/workshop_skin.gd").theme_for(true)
		add_child(chat)
		phrase=LineEdit.new()
		phrase.max_length=3
		phrase.placeholder_text="例如：等一下"
		phrase.custom_minimum_size=Vector2(340,62)
		chat.add_child(phrase)
		phrase.text_changed.connect(func(t): chat.get_ok_button().disabled=not stage.speech_cards.valid(t.strip_edges()))
		phrase.text_submitted.connect(func(_t): _send_short())
		chat.confirmed.connect(_send_short)
	chat.get_ok_button().disabled=phrase.text.strip_edges().is_empty()
	chat.popup_centered(Vector2i(410,170))
	phrase.grab_focus.call_deferred()

func _send_short() -> void:
	var text:=phrase.text.strip_edges()
	if closing or not stage.can_chat() or not stage.speech_cards.valid(text): return
	chat.hide()
	stage.sound.cue("actor")
	stage.finish_line(text,true)
	closing=true
	close_in=0.12

var motion := preload("res://props/closeup_motion.gd").new()
var line := Speech.new()
var stage
var pose
var original_jaw := 0.0
var bubbles: Array = []
var pressed := -1
var lip := 0
var origin := Vector2.ZERO
var gap := 0.0
var armed := true
var returning_lip := 0
var closing := false
var close_in := 0.0

func complete() -> bool:
	return closing and close_in<=0

func required_lip() -> int:
	if line.spoken>=line.words.size(): return 0
	var word: String = line.words[line.spoken]
	if word in ["他","你","回来","嫁给","信","吗"]: return -1
	if word in ["不会","愿意","给","了","我"] and line.spoken>0: return 1
	return -1 if line.spoken%2==0 else 1

var last := ""
var pulse := 0.0
var noise_index := 0
var pending_noise_event := ""
var notice := ""
var notice_time := 0.0
var age := 0.0


func bind(rig: Node, theatre: Node) -> void:
	stage = theatre
	pose = rig.expression
	original_jaw = pose.jaw
	if stage.get("workshop_run"):
		stage.workshop_run.prepare_speech(line)
	elif stage.menu:
		line.build(["导演 再 给我 一次机会","准备 好 了 吗","随时 开始","我 来 了","待会儿 见","加油"],true)
	elif stage.room.dancing():
		var dance=stage.room.dance
		line.build(dance.race.course.lines if dance.race else [dance.line(dance.me),"等等 别 走","舞会 结束 了"],true)
	elif stage.show_run.outside() and not stage.show_run.book.doorstep.is_empty():
		var options: Array = stage.show_run.book.doorstep.keys()
		options.erase("…")
		line.build(options,true)
	elif not stage.show_run.question().is_empty():
		# 只开放本轮追问的台词。来自信里的原句仍需读过。
		var answers: Dictionary = stage.show_run.question().answers
		line.build(answers.keys())
		line.remember(stage.body.reading_memory)
		for phrase: String in answers:
			if not answers[phrase].get("read",false): line.add_phrase(phrase)
		var held_letter = stage.props.get_node("Letter")
		if not stage.show_run.proposal() and held_letter.lifted() and held_letter.grips[0]<2:
			line.add_phrase("信 给 你")
	elif stage.show_run.live() and not stage.show_run.book.paths.is_empty(): line.build(stage.show_run.book.paths,true)
	else:
		line.remember(stage.body.reading_memory)
		var letter = stage.props.get_node("Letter")
		if letter.lifted() and letter.grips[0]<2:
			line.add_phrase("信 给 你")
	bubbles = line.choices()


func _speak() -> void:
	motion.burst(ANCHOR+Vector2(0,returning_lip*97),true)
	if line.spoken < line.words.size():
		last = line.words[line.spoken]
		line.spoken += 1
		bubbles = line.choices()
		var text := "".join(line.words.slice(0,line.spoken))
		closing = line.ends_here()
		stage.say(text,3.0,true,closing)
		if closing:
			stage.finish_line(text)
			close_in = 0.27
	else:
		last = NOISE[noise_index%NOISE.size()]
		noise_index += 1
		stage.say(last+"……",2.0,true)
		if stage.get("workshop_run") and line.words.is_empty():
			pending_noise_event = stage.workshop_run.runner.event_id
			stage.workshop_run.accept_noise(stage.workshop_run.input_role())
	pulse = 1.0
	notice_time = 0.0


func center(i: int) -> Vector2:
	if bubbles.size()>6 and i==6: return Vector2(0,244+sin(stage.time*2)*6)
	var slot := i
	if bubbles.size()<=2: slot += 2
	return SLOTS[slot]+Vector2(sin(stage.time*1.5+i)*5,cos(stage.time*2+i*2)*7)


func _hit(p: Vector2) -> int:
	if stage.can_chat() and p.distance_to(CHAT)<72: return 12
	if BACKSPACE.has_point(p): return 10
	if CLEAR.has_point(p): return 11
	for i in bubbles.size():
		if (p-center(i)).length()<=86: return i
	return -1


func press(p: Vector2) -> void:
	if closing: return
	pressed = _hit(p)
	if pressed>=0: return
	var d := p-ANCHOR
	if absf(d.x)<207 and absf(d.y)<102-0.27*absf(d.x):
		origin = p
		returning_lip = 0
		gap = 0.0
		lip = -1 if d.y<0 else 1


func move(p: Vector2) -> void:
	if not lip or not armed: return
	gap = clampf((p.y-origin.y)*lip/78.0,0,1)
	pose.jaw = lerpf(original_jaw,1.0,gap)
	pose.changed.emit()
	if gap<0.48: return
	armed = false
	returning_lip = lip
	gap = 0.84
	lip = 0
	if required_lip()!=0 and required_lip()!=returning_lip:
		notice = "向上拉上唇" if required_lip()<0 else "向下拉下唇"
		notice_time = 0.72
		stage.sound.cue("tap",0.82,-5)
		return
	_speak()


func finish(p: Vector2) -> void:
	if closing or pressed<0 or _hit(p)!=pressed: return
	if pressed==12:
		_write_short()
		return
	if pressed==10: line.undo()
	elif pressed==11: line.clear()
	elif not line.choose(bubbles[pressed]):
		notice = "这个词还没读到。"
		notice_time = 2.0
		return
	if pressed<bubbles.size(): motion.burst(center(pressed))
	bubbles = line.choices()
	stage.sound.cue("pop",1.0+0.06*line.words.size())
	notice_time = 0.0
	age = 0
	pulse = 0


func cancel() -> void:
	if lip or returning_lip:
		pose.jaw = original_jaw
		pose.changed.emit()
	if not returning_lip: gap = 0
	armed = true
	lip = 0
	pressed = -1


func _process(dt: float) -> void:
	motion.advance(dt)
	if pending_noise_event!="" and stage.get("workshop_run"):
		var run=stage.workshop_run.runner
		if run.finished or run.event_id!=pending_noise_event:
			pending_noise_event=""
			closing=true
			close_in=0.12
	if closing: close_in -= dt
	if returning_lip:
		gap = move_toward(gap,0,dt*6.0)
		pose.jaw = lerpf(original_jaw,1.0,gap)
		pose.changed.emit()
		if gap<=0: returning_lip = 0
	pulse = maxf(0,pulse-dt*1.55)
	notice_time -= dt
	age += dt


func _text(word: String, at: Vector2, size: int, color: Color) -> void:
	var font: Font = stage.hud.heavy
	var offset := Vector2(-font.get_string_size(word,0,-1,size).x,font.get_ascent(size)-font.get_descent(size))*0.5
	draw_string(font,(at+offset).round(),word,0,-1,size,color)


func _bubble(i: int) -> void:
	var pos := center(i)
	var word: String = bubbles[i]
	var clear_word := line.known.has(word)
	var hot := pressed==i or (not DisplayServer.is_touchscreen_available() and pos.distance_to(get_local_mouse_position())<82)
	var r := (79.0 if i%3 else 84.0)*lerpf(0.79,1.0,smoothstep(0,0.16,age))+6*sin(PI*clampf((age-0.015*i)/0.27,0,1))
	var accent := GOLD if clear_word else Color("729b98")
	var fill := PAPER if clear_word else Color("c9d6be")
	if hot and clear_word: fill = GOLD
	if pressed==i: r -= 4
	var to_lips := pos.direction_to(ANCHOR)
	for j in 2:
		var dot := pos+to_lips*(r+15+j*22+4*sin(motion.clock*5-i-j))
		DetailInk.circle(self, dot,13-j*5,INK,true,-1,true)
		DetailInk.circle(self, dot,9-j*5,accent,true,-1,true)
	DetailInk.circle(self, pos+Vector2(4,7),r+4,INK,true,-1,true)
	DetailInk.circle(self, pos,r+4,INK,true,-1,true)
	DetailInk.circle(self, pos,r,fill,true,-1,true)
	DetailInk.arc(self, pos,r-8,0.4,4.75,48,Color("d79d4d") if clear_word else accent,2,true)
	DetailInk.arc(self, pos,r-16,3.78,4.35,16,Color.WHITE if clear_word else Color("9abcb2"),6,true)
	DetailInk.circle(self, pos+Vector2(0.58,-0.58)*r,5,PAPER,true,-1,true)
	motion.glint(self,pos+Vector2(0.58,-0.58)*r,i*0.47)
	if clear_word:
		_text(word,pos,mini(53 if word.length()==1 else 44,int(116.0/word.length())),INK)
	else:
		# 遮住整个未知词，不把原文字形画在底下。
		var count := word.length()
		var edge := minf(32.0,(r*1.42)/count-5)
		for k in count:
			var at := pos+Vector2((k-(count-1)*0.5)*(edge+5),0)
			draw_rect(Rect2((at-Vector2.ONE*edge/2).round(),Vector2.ONE*edge),Color("0d1014"),true,-1,true)


func _cue_card() -> void:
	var run = stage.show_run
	if not run.live(): return
	var goal: String = run.sheet.intention(run)
	var hint: String = run.sheet.spoken_hint(run)
	# 右侧与读信、表情切换签共用一列，给选词区域留足空间。
	var at := Vector2(672,-253)
	var card := Rect2(at-Vector2(111,60),Vector2(222,120))
	draw_rect(Rect2(card.position+Vector2(4,6),card.size),INK,true,-1,true)
	draw_rect(card.grow(3),INK,true,-1,true)
	draw_rect(card,PAPER,true,-1,true)
	draw_rect(Rect2(card.position+Vector2(5,5),Vector2(212,54)),GOLD,true,-1,true)
	_text(goal,at-Vector2(0,28),mini(24,int(202.0/goal.length())),INK)
	_text(hint,at+Vector2(0,28),mini(22,int(208.0/hint.length())),BLUE)


func _ribbon() -> void:
	draw_rect(Rect2(-513,-390,920,90),INK,true,-1,true)
	draw_rect(Rect2(-515,-395,915,88),PAPER,true,-1,true)
	draw_rect(Rect2(-515,-395,915,88),INK,false,6,true)
	for x in [-490,380]: DetailInk.circle(self, Vector2(x,-351),6,INK,true,-1,true)
	if line.words.is_empty():
		_text(last+"……" if pulse>0 else "……",Vector2(-72,-351),46,INK)
	else:
		var total := 0.0
		var widths := []
		var px := mini(44,int((624.0-10*line.words.size())/maxi(1,"".join(line.words).length()))) if not line.sources.is_empty() else 44
		for w in line.words:
			var width: float = stage.hud.heavy.get_string_size(w,0,-1,px).x+(10 if not line.sources.is_empty() else 18)
			widths.append(width)
			total += width
		var x := -136-total/2
		for i in line.words.size():
			var center_x: float = x+widths[i]*0.5
			var color := INK if i<line.spoken else Color("827352")
			if i==line.spoken-1 and pulse>0:
				draw_rect(Rect2(x+2,-382,widths[i]-4,62),GOLD,true,-1,true)
			_text(line.words[i],Vector2(center_x,-351),px,color)
			if i==line.spoken: draw_line(Vector2(x+6,-320),Vector2(x+widths[i]-6,-320),Color("ee4829"),5,true)
			x += widths[i]
	if line.words.is_empty(): return
	var c := BACKSPACE.get_center()
	var col := INK if line.spoken<line.words.size() else Color("b4a581")
	DetailInk.stroke(self, [c+Vector2(-8,-16),c+Vector2(-26,0),c+Vector2(-8,16),c+Vector2(22,16),c+Vector2(22,-16),c+Vector2(-8,-16)],col,4,true)
	for s in [-1,1]:
		draw_line(c+Vector2(-4,s*8),c+Vector2(12,-s*8),col,4,true)
	c = CLEAR.get_center()-Vector2(15,0)
	DetailInk.arc(self, c,18,-1.57,3.9,32,INK,5,true)
	DetailInk.fill(self, [c+Vector2(6,-29),c+Vector2(-9,-18),c+Vector2(6,-7)],INK)


func _draw() -> void:
	var rect := Rect2(-558,-285,1116,628)
	draw_rect(Rect2(rect.position+Vector2(8,10),rect.size),INK,true,-1,true)
	draw_rect(rect,BLUE,true,-1,true)
	draw_rect(rect,INK,false,7,true)
	draw_rect(rect.grow(-11),GOLD,false,3,true)
	motion.rays(self,ANCHOR,Vector2(281,270),44,Color("28565a"))
	for i in bubbles.size(): _bubble(i)
	if stage.can_chat() and not closing:
		draw_circle(CHAT+Vector2(3,6),73,INK,true,-1,true)
		draw_circle(CHAT,70,GOLD,true,-1,true)
		draw_circle(CHAT,62,INK,false,2,true)
		_text("自由说",CHAT-Vector2(0,12),31,INK)
		_text("最多三字",CHAT+Vector2(0,22),19,BLUE)
	draw_set_transform(ANCHOR)
	var active := lip if lip else returning_lip
	Lips.draw(self,gap if active<0 else 0.0,gap if active>0 else 0.0,active)
	draw_set_transform(Vector2.ZERO)
	if pulse>0 and not required_lip():
		var at := ANCHOR+Vector2(0,-205-(1.0-pulse)*22)
		_text(last,at+Vector2(4,6),55,INK)
		_text(last,at,55,GOLD)
	else:
		for s in [-1,1]:
			if required_lip()!=0 and s!=required_lip(): continue
			var at := ANCHOR+Vector2(0,s*(132+7*sin(stage.time*4)))
			DetailInk.stroke(self, [at+Vector2(-20,s*-15),at,at+Vector2(20,s*-15)],GOLD,7,true)
	motion.sparks(self)
	_ribbon()
	_cue_card()
	if notice_time > 0:
		draw_rect(Rect2(-300,363,600,56),INK,true,-1,true)
		_text(notice,Vector2(0,391),27,PAPER)
