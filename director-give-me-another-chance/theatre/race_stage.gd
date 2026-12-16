extends "res://theatre/print_layer.gd"
## 幕内沿世界坐标绘制；HUD 由 Overlay 调用，不随赛道移动。
const Course=preload("res://plays/obstacle_course.gd")
const Door=preload("res://theatre/door.gd")
const Entry=preload("res://props/entry_view.gd")
const Mirror=preload("res://theatre/face_view.gd")
const Mouth=preload("res://theatre/mouth_view.gd")
const GHOST:=Color(0.46,1.0,0.97,0.38)
const AQUA:=Color("8fe9db")
const Sheet=preload("res://theatre/cue_sheet.gd")
var cue_age:=0.0
var cue_index:=-1
var race
var layers:={}
var local_copies:={}
var replica
var detail_data:=[]
var closeup:Node2D
var detail_kind:=""

class Barrier extends Node2D:
	var kind:String
	var skin
	var target_face
	var points:PackedVector2Array
	var words:PackedStringArray
	var typeface:Font
	var amount:=0.0
	var clock:=0.0
	func _draw() -> void:
		if kind in ["face","voice","pose"]:
			var anchor:=Vector2(Door.KNOCKER.x,688-595*smoothstep(0,1,amount))
			draw_set_transform(anchor)
			_marquee()
			var center:=anchor-Vector2(0,320)
			match kind:
				"face":
					draw_set_transform(center-Vector2(72,73))
					draw_texture_rect(skin.head,Rect2(0,0,144,146),false)
					skin.face.draw_face(self,target_face)
				"pose":
					var bounds:=Rect2(points[0],Vector2.ZERO)
					for pt in points: bounds=bounds.expand(pt)
					var scale_factor:=134.0/(bounds.size.length()+65.0)
					draw_set_transform(center-bounds.get_center()*scale_factor,0,Vector2.ONE*scale_factor)
					preload("res://theatre/action_icon.gd").draw(self,points,3,PAPER)
				"voice":
					var beat:=0.18+0.15*sin(clock*5)
					draw_set_transform(center,0,Vector2.ONE*0.32)
					preload("res://theatre/lips.gd").draw(self,beat,beat,0)
					draw_set_transform(center)
					_speech()
			draw_set_transform(Vector2.ZERO)
			return
		if kind=="door":
			Door.paint(self,amount,0.0,clock)
			return
		var low:=kind=="crawl"
		var width:=Course.BEAM_WIDTH if low else 92.0
		var y:=Course.BEAM_BOTTOM-6 if low else 621.0
		y=lerpf(y,254.0 if low else 228.0,smoothstep(0,1,amount))
		var x:=Door.KNOCKER.x
		for side in [-1,1]:
			var a:=Vector2(x+side*(width/2-15),y-45)
			draw_line(Vector2(a.x,-16),a,INK,10,true)
			draw_line(Vector2(a.x,-16),a,GOLD,3,true)
		var r:=Rect2(x-width/2,y-61,width,61)
		draw_rect(r.grow(6),INK,true,-1,true)
		draw_rect(r,RED,true,-1,true)
		for i in (6 if low else 2):
			var a:=r.position+Vector2(7+39*i,55)
			draw_line(a,a+Vector2(24,-49),PAPER,13,true)
		if low:
			var top:=Vector2(x,y-113)
			draw_rect(Rect2(top-Vector2(width/2+6,53),Vector2(width+12,108)),INK,true,-1,true)
			draw_rect(Rect2(top-Vector2(width/2,47),Vector2(width,96)),GOLD,true,-1,true)
			# 侧身匍匐的剪影和向下的活动箭头。
			draw_circle(top+Vector2(39,-10),15,INK,true,-1,true)
			draw_line(top-Vector2(34,8),top+Vector2(20,-8),INK,21,true)
			for path in [[-67,24,-44,5,-27,-8,-7,23,-38,24],[14,-9,37,23,67,23]]:
				var pts:=PackedVector2Array()
				for j in range(0,path.size(),2): pts.append(top+Vector2(path[j],path[j+1]))
				draw_polyline(pts,INK,10,true)
			for side in [-1,1]:
				var arrow:=top+Vector2(side*89,7+sin(clock*4)*5)
				draw_line(arrow-Vector2(0,32),arrow,RED,7,true)
				draw_polyline([arrow-Vector2(13,11),arrow+Vector2(0,3),arrow+Vector2(13,-11)],RED,7,true)
			return

	func _disc(p:Vector2,r:float,col:Color) -> void:
		draw_circle(p,r+5,INK,true,-1,true)
		draw_circle(p,r,col,true,-1,true)

	func _panel(r:Rect2,col:Color) -> void:
		draw_rect(r.grow(5),INK,true,-1,true)
		draw_rect(r,col,true,-1,true)

	# 三种目标共用同一个剧场灯框和升降动画。
	func _marquee() -> void:
		for side in [-1,1]:
			var a:=Vector2(side*32,-457)
			draw_line(a,Vector2(a.x,-770),INK,8,true)
			draw_line(a,Vector2(a.x,-770),GOLD,3,true)
		_panel(Rect2(-46,-410,92,402),Color("97262a"))
		for i in 4:
			var y:float=-43-i*56
			draw_colored_polygon([Vector2(-33,y-14),Vector2(0,y+6),Vector2(33,y-14),Vector2(0,y+21)],GOLD)
		_panel(Rect2(-59,-23,118,17),RED)
		var p:=Vector2(0,-320)
		_disc(p,99,RED)
		_disc(p,77,BLUE)
		for i in 16:
			draw_circle(p+Vector2.from_angle(i*TAU/16)*89,5,PAPER if sin(clock*5+i)>0 else GOLD,true,-1,true)

	func _speech() -> void:
		var total:=0.0
		var widths:=PackedFloat32Array()
		for w in words:
			var width:=maxf(49,typeface.get_string_size(w,0,-1,26).x+24)
			widths.append(width)
			total+=width+5
		var cursor:=-total/2
		for i in 3:
			var t:=fposmod(clock*0.85+i/3.0,1.0)
			draw_circle(Vector2(10*sin(t*6),-52-74*t),3+5*t,GOLD,true,-1,true)
		for i in words.size():
			var w:=widths[i]
			var pos:=Vector2(cursor+w/2,-147+4*sin(clock*2.9-i*0.75))
			var accent:=int(clock*1.7)%words.size()==i
			for border in [4,0]:
				var col:=INK if border else (GOLD if accent else PAPER)
				var half:=(w-46)*0.5
				draw_line(pos-Vector2(half,0),pos+Vector2(half,0),col,46+border*2,true)
				for side in [-1,1]: draw_circle(pos+Vector2(side*half,0),23+border,col,true,-1,true)
			draw_string(typeface,(pos+Vector2(-w/2,10)).round(),words[i],HORIZONTAL_ALIGNMENT_CENTER,w,26,INK)
			cursor+=w+5

func build(match_state) -> void:
	race=match_state
	name="Course"
	for g in Course.CHECKS:
		var pair:=[]
		for j in 2:
			var gate:=Barrier.new()
			gate.kind=g.kind
			match g.kind:
				"face":
					gate.skin=race.stage.body.rig.skin
					gate.target_face=g.rule.target()
				"pose": gate.points=race.room.dance.rules[g.goal].points
				"voice":
					gate.words=g.goal.split(" ",false)
					gate.typeface=heavy
			gate.position.x=g.x-Door.KNOCKER.x
			add_child(gate)
			pair.append(gate)
		layers[g.id]=pair
	for id in race.worlds.props:
		var item=race.worlds.props[id]
		var shadow:=Sprite2D.new()
		shadow.texture=item.artwork
		shadow.scale=item.size/item.artwork.get_size()
		shadow.z_index=1
		add_child(shadow)
		layers[id]=shadow
		var copy:=shadow.duplicate()
		add_child(copy)
		local_copies[id]=copy
	refresh()

func dispose() -> void:
	close_detail()
	theatre.props.show()
	hide()
	race=null

func refresh() -> void:
	position.x=-theatre.scroll
	var world=race.worlds
	var watch:bool=race.watching
	for id in world.gates:
		var pair:Array=layers[id]
		for i in 2:
			var gate=pair[i]
			gate.amount=world.remote_gates[id] if i else world.gates[id]
			gate.clock=theatre.time
			# 已经打开的一侧不再叠一扇关闭的门；另一侧保留实体，直到自己的动画追上。
			var own:float=world.remote_gates[id] if watch else world.gates[id]
			gate.visible=i==int(watch) or gate.amount>own
			gate.show_behind_parent=i!=int(watch)
			gate.modulate=Color.WHITE if i==int(watch) else GHOST
			gate.queue_redraw()
	theatre.props.visible=not watch
	for id in world.props:
		var ghost=layers[id]
		var state:Array=world.shadows[id]
		ghost.visible=watch or world.differs(id)
		ghost.position=state[0]
		ghost.rotation=state[1]
		ghost.modulate=Color.WHITE if watch else GHOST
		var copy=local_copies[id]
		copy.visible=watch and world.differs(id)
		copy.position=world.props[id].position
		copy.rotation=world.props[id].rotation
		copy.modulate=GHOST
	theatre.body.visible=not watch
	var remote=race.room.remote
	if remote and not race.room.exit_cue:
		if watch: remote.rig.modulate.a=1
		else:
			var gap:float=remote.origin.distance_to(theatre.body.rig.position)
			for i in 2:
				for pair in [[remote.rig.arms[i],theatre.body.arms[i]],[remote.rig.legs[i],theatre.body.legs[i]]]:
					gap=maxf(gap,pair[0].tip.global_position.distance_to(pair[1].tip.global_position))
			remote.rig.modulate.a=0.0 if race.countdown>0 else smoothstep(8,55,gap)*lerpf(0.46,1.0,smoothstep(40,195,remote.origin.distance_to(theatre.body.rig.position)))
	var active:int=race.steps[race.me] if race.playing() and race.near() else -1
	if active!=cue_index:
		cue_age=0
		cue_index=active
	if active>=0: cue_age+=get_process_delta_time()
	_sync_detail()
	queue_redraw()

func _draw() -> void:
	if not race: return
	for i in range(350,int(Course.FINISH)+220,95):
		var p:=Vector2(i,705)
		if absf(i-theatre.scroll-800)>825: continue
		draw_polyline([p+Vector2(-8,-9),p+Vector2(5,0),p+Vector2(-8,9)],Color(PAPER,0.7),5,true)
	for x in [Course.START,Course.FINISH]:
		var goal:bool=x==Course.FINISH
		var pole:=Vector2(x if goal else x+75,164)
		draw_line(pole-Vector2(0,9),Vector2(x,692),INK,8,true)
		draw_line(pole-Vector2(0,9),Vector2(x,692),PAPER,3,true)
		draw_circle(pole-Vector2(0,11),10,GOLD,true,-1,true)
		for j in 6:
			for k in 3:
				var pt:=pole+Vector2(j*16,k*16+sin(theatre.time*4+j*0.78)*j*0.9)
				draw_rect(Rect2(pt,Vector2(17,17)),(INK if goal else RED) if (j+k)%2 else PAPER)
		_shape(Rect2(pole+Vector2(3,52),Vector2(92,35)),INK)
		_text("终点" if goal else "起点",pole+Vector2(49,70),24,PAPER)
		draw_line(Vector2(x,678),Vector2(x-7,717),PAPER,8,true)

# 观战只构造只读特写，绑定远端骨架，不占用本机 Detail，也不调用演出判定。
func detail_state() -> Array:
	var v=theatre.detail.view
	if v is Mirror: return ["face",v.selected]
	if v is Mouth: return ["voice",v.line.words.duplicate(),v.line.spoken,v.gap,v.lip,v.returning_lip]
	if v is Entry: return ["door",v.glove,v.held,v.attached,v.track.step,v.track.progress]
	return []

func receive_detail(data:Variant) -> void:
	if not data is Array or data.is_empty():
		detail_data=[]
		return
	match data[0]:
		"face":
			if data.size()!=2 or not data[1] is int or data[1] not in range(-1,12): return
		"door":
			if data.size()!=6 or not data[1] is Vector2 or not data[1].is_finite() or not data[2] is bool or not data[3] is bool: return
			if not data[4] is int or data[4] not in [0,1,2] or not data[5] is float or not is_finite(data[5]): return
		"voice":
			if data.size()!=6 or not data[1] is Array or data[1].size()>6 or not data[2] is int or data[2]<0 or data[2]>data[1].size(): return
			for w in data[1]:
				if not w is String or w.is_empty() or w.length()>6: return
			if not data[3] is float or not is_finite(data[3]) or data[4] not in [-1,0,1] or data[5] not in [-1,0,1]: return
		_: return
	detail_data=data

func close_detail() -> void:
	if is_instance_valid(closeup):
		closeup.hide()
		closeup.queue_free()
	closeup=null
	replica=null
	detail_kind=""

func _sync_detail() -> void:
	var a:=detail_data
	var k:String=a[0] if race.watching and not a.is_empty() else ""
	if k!=detail_kind:
		close_detail()
		if k=="": return
		detail_kind=k
		closeup=Node2D.new()
		closeup.position=Vector2(800,479)
		closeup.scale=Vector2.ONE*0.84
		closeup.z_index=4
		theatre.add_child(closeup)
		var rig=race.room.remote.rig
		match k:
			"face":
				replica=Mirror.new()
				replica.bind(rig,theatre)
				replica._cursor.mouse_filter=Control.MOUSE_FILTER_IGNORE
			"door":
				replica=Entry.new()
				replica.bind(theatre.get_node("Door"),theatre)
				replica.track=theatre.Run.Track.new(0)
			"voice":
				replica=Mouth.new()
				replica.bind(rig,theatre)
		closeup.add_child(replica)
	if k=="": return
	match k:
		"face": replica.selected=a[1]
		"door":
			replica.glove=a[1].clamp(Vector2(-490,-287),Vector2(490,278))
			replica.held=a[2]; replica.attached=a[3]
			replica.track.step=a[4]; replica.track.progress=clampf(a[5],0,1)
			replica.motion.tick(get_process_delta_time(),replica.glove,replica.held)
		"voice":
			replica.line.words.assign(a[1]); replica.line.spoken=a[2]
			replica.bubbles=replica.line.choices()
			replica.gap=clampf(a[3],0,1); replica.lip=a[4]; replica.returning_lip=a[5]
	replica.queue_redraw()

func _instruction(c,d,g:Dictionary) -> void:
	if cue_index<0 or g.is_empty() or race.watching: return
	var t:=smoothstep(0,0.35,cue_age)
	var at:=Vector2(1284,lerpf(-260,144,t))
	var swing:=0.009*sin(theatre.time*2)+0.065*sin(cue_age*16)*exp(-cue_age*4)
	var pose:bool=g.kind in ["pose","face"]
	Sheet.paper(c,at,swing,239 if pose else 148)
	c._text("闯 关 单",Vector2(87,32),26,PAPER)
	c._text("%02d / %02d"%[cue_index+1,Course.CHECKS.size()],Vector2(212,32),21,PAPER)
	c._text(g.title,Vector2(143,82),29,INK)
	var msg:String=race.hint if race.hint!="" else g.hint
	c._text(msg,Vector2(143,119),mini(22,245/maxi(1,msg.length())),BLUE)
	if pose:
		var rule=g.rule if g.kind=="face" else d.rules[g.goal]
		c._text("%d%% / %d%%"%[race.score,rule.threshold],Vector2(197,183),23,RED)
		if g.kind=="pose":
			c.draw_set_transform(at+Vector2(77,99).rotated(swing),swing,Vector2.ONE*0.18)
			c._silhouette(rule.points,0,INK)
		else:
			var gate=layers[g.id][0]
			c.draw_set_transform(at+Vector2(28,133).rotated(swing),swing,Vector2.ONE*0.66)
			c.draw_texture_rect(gate.skin.head,Rect2(0,0,144,146),false)
			gate.skin.face.draw_face(c,gate.target_face)
	c.draw_set_transform(Vector2.ZERO)

func hud(c,d) -> void:
	var r=race
	var role:int=r.perspective
	var g:Dictionary=r.gate(role)
	_instruction(c,d,g)
	var clock:=Vector2(800,66)
	c._shape(Rect2(694,21,212,86),INK)
	c._shape(Rect2(701,28,198,72),GOLD if d.remaining>15 else RED)
	c._text(Course.time_text(d.remaining),clock,44,INK if d.remaining>15 else PAPER)
	for i in 2:
		if d.solo and i!=d.me: continue
		var p:=Vector2(480 if d.solo else 480+640*i,64)
		var q:=Rect2(p-Vector2(177,42),Vector2(354,84))
		var mine:bool=i==d.me
		var col:=RED if mine else BLUE
		c._shape(q.grow(4),INK)
		c._shape(q,PAPER)
		var what:String="完赛" if r.times[i]>=0 else "%d / %d"%[r.steps[i],Course.CHECKS.size()]
		c._text(d.Book.ROLES[i]+(" · 你" if mine else " · 对手"),p+Vector2(-66,-13),25,col)
		c._text(what,p+Vector2(104,-13),23,INK)
		c.draw_line(p+Vector2(-142,19),p+Vector2(142,19),INK,6,true)
		var fraction:=clampf((r.positions[i]-Course.START)/(Course.FINISH-Course.START),0,1)
		c.draw_line(p+Vector2(-142,19),p+Vector2(-142+284*fraction,19),col,6,true)
		for x in Course.CHECKS:
			c.draw_circle(p+Vector2(-142+284*(x.x-Course.START)/(Course.FINISH-Course.START),19),5,INK,true,-1,true)
		c.draw_circle(p+Vector2(-142+284*fraction,19),10,col,true,-1,true)
	if r.near() and g.get("kind")=="door" and not r.watching: c._shine(r.door_point(),42,r.ready_hand())
	var label:=""
	if r.watching: label="观战  ·  "+d.Book.ROLES[role]+"    /    "+g.get("title","冲向终点")
	elif r.finished: label="已冲线  ·  等待对手"
	elif r.notice_left>0: label=r.last_notice
	elif g.is_empty(): label="冲过终点线！"
	if r.chatter_time[1-d.me]>0: label="对手：「"+r.chatter[1-d.me]+"」"
	c._text(label,Vector2(752,790),28,GOLD)
	if r.chatter_time[d.me]>0: c._text("你：「"+r.chatter[d.me]+"」",Vector2(752,846),32,PAPER)
	if r.countdown>0:
		c.draw_circle(Vector2(800,333),88,INK,true,-1,true)
		c.draw_arc(Vector2(800,333),79,-PI/2,TAU*fposmod(r.countdown,1)-PI/2,64,GOLD,6,true)
		c._text(str(ceili(r.countdown)),Vector2(800,333),93,PAPER)
	elif r.playing():
		c.draw_set_transform(theatre.body.position)
		c._grab_hint()
		c._handles()
		c.draw_set_transform(Vector2.ZERO)

func results(c,d) -> void:
	var winner:int=race.winner
	var title:String="平局" if winner<0 else ("你赢了！" if winner==d.me else "对手获胜")
	if d.solo: title="挑战成功！" if race.finished else "时间到"
	c._text(title,Vector2(800,320),52,RED)
	for i in 2:
		if d.solo and i!=d.me: continue
		var text:String="%.2f 秒"%race.times[i] if race.times[i]>=0 else "未完赛  ·  %d 关  ·  %d%%"%[race.steps[i],int(100*clampf((race.best[i]-Course.START)/(Course.FINISH-Course.START),0,1))]
		c._text(d.Book.ROLES[i]+("（你）" if i==d.me else "（对手）")+"    "+text,Vector2(800,395 if d.solo else 395+48*i),27,INK)
	if d.solo: return
	c._text("时间到 · 先比过关数，再比最远距离" if race.time_left<=0 else "全员冲线",Vector2(800,503),23,BLUE)
