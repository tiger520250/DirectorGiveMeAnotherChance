extends RefCounted
## 舞会按角色站位排列。选本预览按玩家排列。
const Book = preload("res://plays/ballroom.gd")
const STOCK = preload("res://props/letter_stock.png")
const MINT := Color("83ebbd")

func _paper(c,r:Rect2) -> void:
	c.draw_rect(Rect2(r.position+Vector2(6,7),r.size),c.INK,true,-1,true)
	c.draw_rect(r.grow(4),c.INK,true,-1,true)
	c.draw_rect(r,c.PAPER,true,-1,true)
	c.draw_texture_rect(STOCK,r,false,Color(1,1,1,0.52))
	c.draw_rect(r.grow(-8),Color("994e33"),false,2,true)

func _review(c,d) -> void:
	var bounce:=18*sin(d.age*17)*exp(-6*d.age)
	c.draw_set_transform(Vector2(0,bounce))
	var r:=Rect2(337,119,926,576)
	for x in [411,1189]:
		c.draw_line(Vector2(x,-60),Vector2(x,140),c.INK,10,true)
		c.draw_line(Vector2(x,-60),Vector2(x,140),c.GOLD,4,true)
	_paper(c,r)
	for x in [411,1189]: c.draw_circle(Vector2(x,142),8,c.INK,true,-1,true)
	c._shape(Rect2(640,96,320,56),c.BLUE)
	c._text(("单 人 演 出" if d.solo else "双 人 剧 本")+"    /    %02d"%(d.edition+1),Vector2(800,124),26,c.GOLD)
	c._text(d.program.title,Vector2(800,206),64,c.INK)
	c.draw_dashed_line(Vector2(400,257),Vector2(1200,257),c.BLUE,2,9)
	if d.race: d.race.view.results(c,d)
	else:
		var perfect:bool=d.hits==d.book.size()
		c._text("合拍   %d / %d"%[d.hits,d.book.size()],Vector2(800,324),58,c.RED)
		var ending:String=d.program.ending
		if not perfect: ending="还差几步，再来一支舞吧。" if d.hits else "错过了彼此的节拍，再试一次吧。"
		c._text(ending,Vector2(800,411),31,c.INK)
		c._text("完美谢幕" if perfect else "漏拍    "+" · ".join(d.missed),Vector2(800,484),24,c.BLUE)
	if d.room.guest: c._text("等待房主选择下一场",Vector2(800,580),26,c.INK)
	c.draw_set_transform(Vector2.ZERO)

func _cue(c,d) -> void:
	var pulse:=sin(d.age*TAU*1.7)
	for i in 2:
		var x:=473+654*i
		var rule=d.target(i)
		var y:=66.0+6*sin(d.age*18)*exp(-7*d.age)
		var local:bool=i==d.me
		var r:=Rect2(x-157,y-56,314,112)
		_paper(c,r)
		c.draw_set_transform(Vector2(x-93,y-68),0,Vector2.ONE*0.156)
		c._silhouette(rule.points,0,c.INK)
		c.draw_set_transform(Vector2.ZERO)
		var p:=Vector2(x+44,y)
		c._text(Book.ROLES[i]+("  ·  你" if local else "  ·  舞伴"),p-Vector2(0,30),19,c.RED if local else c.BLUE)
		c._text(rule.title,p,27,c.INK)
		var status:="%d%%  /  %d%%"%[d.scores[i],rule.threshold]
		if d.passed[i]: status="定格中" if d.passed[1-i] else "等舞伴"
		elif local and d.hint!="" and d.hint==d.face(i): status=d.hint
		elif local and (d.hint.begins_with("说「") or d.scores[i]>=rule.threshold) and d.hint!="": status=d.hint
		elif d.scores[i]>=rule.threshold: status="调整中"
		var size:=clampi(int(194.0/maxi(1,status.length())),13,21)
		c._text(status,p+Vector2(0,30),size,c.BLUE)
		if d.passed[i]: c.draw_circle(Vector2(x+134,y-30),9,c.BLUE,true,-1,true)
	var center:=Vector2(800,88)
	var accent:Color=c.RED if d.remaining<6 else c.GOLD
	c.draw_circle(center,76,c.INK,true,-1,true)
	c.draw_arc(center,69,-PI/2,TAU*d.remaining/d.cue[1]-PI/2,90,accent,6,true)
	c._text("%02d / %02d"%[d.beat+1,d.book.size()],center-Vector2(0,29),20,c.PAPER)
	c._text(str(ceili(d.remaining)),center+Vector2(0,15),47+int(3*pulse) if d.remaining<6 else 47,accent)
	c.draw_rect(Rect2(690,169,220,10),c.INK)
	c.draw_rect(Rect2(692,171,216*d.together/d.hold,6),MINT)
	if d.reply_time>0:
		var at:=Vector2(800,241+5*sin(d.age*4))
		c._shape(Rect2(at-Vector2(153,24),Vector2(306,48)),c.INK)
		c._text(Book.ROLES[1-d.me]+"："+d.reply,at,24,c.PAPER)
	if not c.theatre.subtitle.is_empty() and c.theatre.actor_speaking: c._caption()

func _cast_preview(c,d) -> void:
	var cast_names:=PackedStringArray()
	for slot in 2:
		var local:bool=slot==d.player
		var role:int=d.cast[slot]
		var title:String=Book.ROLES[role] if role>=0 else "待选角"
		if d.solo and not local:
			cast_names.append("单人计时" if d.competitive else "「舞伴 · "+title+"」")
			continue
		var nick:String=d.room.nick if local else d.room.remote.label
		cast_names.append("「%s · %s」"%[d.room._short_name(nick),title])
		var mark:=Vector2(d.PREVIEW[slot],166+3*sin(d.age*2.4+slot))
		var rect:=Rect2(mark-Vector2(95,23),Vector2(190,46))
		c._shape(rect.grow(3),c.INK)
		c._shape(rect,c.GOLD if d.prepared[slot] else (c.RED if local else c.BLUE))
		var status:="已准备" if d.prepared[slot] else ("待准备" if role>=0 else "选角中")
		c._text(("你" if local else d.partner_title())+" · "+status,mark,23,c.INK if d.prepared[slot] else c.PAPER)
	if c.theatre.subtitle=="": c._text("  ×  ".join(cast_names),Vector2(752,828),30,c.PAPER)

func draw(c,d) -> void:
	if d.phase=="bill":
		if c.theatre.subtitle!="": c._caption()
		_cast_preview(c,d)
		var warmup:Dictionary=c.theatre.buttons()
		for key in ["face","talk"]:
			if warmup.has(key): c._button(key,warmup[key])
		if c.theatre.can_pose(): c._handles()
		return
	if d.phase=="play" and d.race:
		d.race.view.hud(c,d)
	elif d.phase=="play":
		_cue(c,d)
		c._handles()
	else: _review(c,d)
	var labels:={"spectate":"看终点" if d.race and d.race.watching else "观战对手","dance_home":"‹  退场","dance_bill":"再选剧本"}
	var buttons:Dictionary=c.theatre.buttons()
	for k in buttons:
		var r:Rect2=buttons[k]
		if buttons.has("near:"+k): continue
		if not labels.has(k):
			c._button(k,r)
			continue
		var hot:=r.has_point(c.get_local_mouse_position())
		r.position.y-=3 if hot else 0
		c._shape(r.grow(4),c.INK)
		c._shape(r,c.GOLD if hot else (c.RED if k=="dance_bill" else c.BLUE))
		c._text(labels[k],r.get_center(),27,c.INK if hot else c.PAPER)
