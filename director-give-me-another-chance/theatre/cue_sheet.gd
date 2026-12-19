extends RefCounted
## 演出单只读取这一轮的舞台状态，不触发导演提词或改变剧情。
const StageBrush = preload("res://actors/ink.gd")
const INK := Color("171b24")
const PAPER := Color("fff0bf")
const RED := Color("ba2e23")
const BLUE := Color("173d43")
const GOLD := Color("ffbf39")
var step := -1
var age := 0.0
var entrance := 0.0
var fold := 0.0
var rows := ["敲门", "推门", "走进屋里", "打开挎包", "读信", "回应她"]
var instruction := ""

func _current(run) -> int:
	match run.state:
		"door": return 0
		"invited": return 1
		"walking": return 2
		"swoon": return 6
	if run.question().has("step"): return run.question().step
	if not run.question().is_empty(): return 5
	if run.entry_step<5: return 3
	if run.proposal(): return 5 if run.offering() else 4
	return 5 if run.read_letter else 4

func intention(run) -> String:
	if not run.question().is_empty(): return run.question().goal
	var cues: Dictionary = run.book.speaking_cues
	if run.outside(): return cues.get("outside","向屋里打招呼")
	if not run.proposal() and not run.read_letter: return cues.get("unread","先读信")
	if run.proposal() and run.offering() and run.suggested=="forgot": return cues.get("goal","")
	return cues.get(run.suggested,cues.get("goal","开口回应她"))

func spoken_hint(run) -> String:
	if run.missing_action()!="": return run.missing_action()
	if not run.question().is_empty(): return run.question().hint
	if run.outside(): return "隔着门说"
	if not run.proposal() and run.letter.lifted() and not run.read_letter: return "或说「信给你」"
	if not run.proposal() and not run.read_letter: return "信里有答案"
	if run.proposal() and not run.offering(): return "单膝跪地，举起戒指"
	return "「"+run.book.line+("？」" if run.proposal() else "。」")

func _guide(run) -> String:
	if run.state=="swoon": return "拖空手去扶她的肩"
	if run.stage.body.fallen: return "用手撑地，抬起胯部"
	if run.mate.activities.task=="receive": return "把信递到她手边"
	if run.missing_action()!="": return run.missing_action()
	if not run.question().is_empty(): return spoken_hint(run)
	match step:
		0: return "把手掌搭在门环上"
		1: return "按下铜环，向右推门" if run.contact_hand("enter")>=0 else "手搭门环，再点门环"
		2: return "交替向右拖动膝盖"
		3: return "点包扣，取出戒指" if run.proposal() and run.contact_hand("bag")>=0 else ("点包扣，取出信封" if run.contact_hand("bag")>=0 else "把手掌搭在包扣上")
	if run.proposal(): return spoken_hint(run)
	if run.suggested!="" and run.read_letter: return "再说一次，或点谢幕"
	if not run.letter.lifted() and not run.read_letter: return "拖动手掌捡回信封"
	if not run.read_letter: return "读末行，或说「信给你」"
	return spoken_hint(run)

func update(run, dt: float) -> void:
	var stage = run.stage
	if run.state=="finale" or stage.detail.visible or stage.intermission: return
	if step<0 and run.proposal():
		rows[3] = "取出戒指"
		rows[4] = "单膝献戒"
		rows.append_array(["惊讶地追问","做出选择","许下承诺","给她答案"])
	elif step<0: rows[3] = "取出信封"
	rows[5] = "回答妻子的追问" if not run.proposal() and not run.read_letter else run.book.speaking_cues.get("goal","回应她")
	if not run.outside() and _current(run)==5: rows[5] = intention(run)
	if run.question().has("step"):
		rows[_current(run)] = run.question().goal
	if run.state=="swoon" and rows.size()==6: rows.append("扶住她")
	var current := _current(run)
	if step!=current:
		age = 0.0
		step = current
	age += dt
	entrance = minf(1.0,entrance+dt*3.6)
	instruction = _guide(run)
	var busy := false
	var space := Rect2(1220,108,380,346)
	for actor in [stage.body,stage.partner.body]:
		if not actor.is_visible_in_tree(): continue
		for point in actor.controls:
			if space.has_point(point+stage.body.position):
				busy = true
				break
	if stage.pointer.selected>=0 and space.has_point(stage.pointer.point+stage.body.position): busy = true
	fold = move_toward(fold,1.0 if busy else 0.0,dt*6.0)

func paint(c, run) -> void:
	if step<0 or run.state=="finale" or c.theatre.intermission: return
	var compact := smoothstep(0,1,fold)
	var start := 140.0-340.0*(1.0-smoothstep(0,1,entrance))
	var at := Vector2(1284,start-13*compact)
	var h := 267.0-142*compact
	var swing := 0.009*sin(c.theatre.time*2)+0.032*sin(age*17)*exp(-age*5)
	paper(c,at,swing,h)
	c._text("演 出 单" if fold<0.5 else rows[step],Vector2(92,32),27 if fold<0.5 else mini(26,int(156.0/maxi(1,rows[step].length()))),PAPER)
	c._text("%02d / %02d"%[step+1,rows.size()],Vector2(214,32),20,PAPER)
	if compact<0.96:
		var scale_y := 1.0-compact
		var first := clampi(step-1,0,rows.size()-3)
		for i in 3:
			var idx := first+i
			var y := 82+49*i
			c.draw_set_transform(at+Vector2(0,58+(y-58)*scale_y).rotated(swing),swing,Vector2(1,scale_y))
			var active := idx==step
			if active: c._shape(Rect2(13,-21,260,42),Color("f6d788"))
			if active:
				c.draw_colored_polygon([Vector2(32,-10),Vector2(47,0),Vector2(32,10)],RED)
			else: c.draw_rect(Rect2(29,-9,18,18),BLUE,false,2.5,true)
			var size := mini(24 if active else 21, int(200.0/maxi(1,rows[idx].length())))
			var width: float = c.heavy.get_string_size(rows[idx],0,-1,size).x
			c._text(rows[idx],Vector2(67+width/2,0),size,INK if active else BLUE)
			if idx<step:
				var progress := smoothstep(0.0,0.26,age) if idx==step-1 else 1.0
				c.draw_polyline([Vector2(25,0),Vector2(36,9),Vector2(54,-14)],RED,4,true)
				c.draw_line(Vector2(61,4),Vector2(61+(width+14)*progress,4-8*progress),RED,3.5,true)
	c.draw_set_transform(at,swing)
	if not instruction.is_empty():
		c._shape(Rect2(10,h-59,266,49),RED,6)
		var size:=mini(29,int(244.0/maxi(1,instruction.length())))
		c._text(instruction,Vector2(143,h-35),size,PAPER)
	c.draw_set_transform(Vector2.ZERO)

func pressure(c: Node2D, run) -> void:
	if not run.live(): return
	var r = run.reception
	var font: Font = run.stage.hud.heavy
	if run.state!="finale":
		var at := Vector2(1270,840)
		c.draw_rect(Rect2(at,Vector2(277,45)),INK,true,-1,true)
		c.draw_string(font,at+Vector2(10,29),"耐心",0,-1,21,PAPER)
		c.draw_rect(Rect2(at+Vector2(62,13),Vector2(144,17)),BLUE,true,-1,true)
		StageBrush.animated_rect(c,Rect2(at+Vector2(62,13),Vector2(1.44*r.patience,17)),RED if r.urged else GOLD)
		var left: float = run.left if run.state=="swoon" else r.limit-r.cue_age
		c.draw_string(font,at+Vector2(214,29),"%ds"%maxi(0,ceili(left)),0,-1,21,PAPER)
	if r.remark_left>0:
		var point := Vector2(44,771+7*maxf(0,r.remark_left-3.1))
		var w := font.get_string_size(r.remark,0,-1,22).x+28
		c.draw_rect(Rect2(point-Vector2(3,3),Vector2(w+6,50)),INK,true,-1,true)
		c.draw_rect(Rect2(point,Vector2(w,44)),PAPER,true,-1,true)
		c.draw_colored_polygon([point+Vector2(41,43),point+Vector2(55,57),point+Vector2(71,43)],PAPER)
		c.draw_string(font,point+Vector2(14,30),r.remark,0,-1,22,INK)
	if run.stage.detail.visible and r.reply_left>0 and r.late_reply!="":
		var w := font.get_string_size(r.late_reply,0,-1,24).x+28
		c.draw_rect(Rect2(800-w/2,814,w,48),INK,true,-1,true)
		c.draw_string(font,Vector2(814-w/2,846),r.late_reply,0,-1,24,PAPER)

static func paper(c,at:Vector2,swing:float,h:float) -> void:
	c.draw_set_transform(at,swing)
	for x in [38,248]:
		c.draw_line(Vector2(x,-175),Vector2(x,13),INK,6,true)
		c.draw_line(Vector2(x,-175),Vector2(x,13),GOLD,2,true)
	var rect := Rect2(0,0,286,h)
	c.draw_rect(Rect2(6,8,286,h),INK,true,-1,true)
	c.draw_rect(rect.grow(4),INK,true,-1,true)
	c.draw_rect(rect,PAPER,true,-1,true)
	c.draw_rect(rect.grow(-6),BLUE,false,2,true)
	c._shape(Rect2(11,11,264,44),RED)
