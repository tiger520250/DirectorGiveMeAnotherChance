@tool
extends RefCounted
const InkStamp = preload("res://actors/ink.gd")
## 从同一张剧场版画拆出的活动景片。前排位于幕布前方。
const NIGHT = preload("res://theatre/art/proscenium/night.png")
const POOL = preload("res://theatre/art/pool.png")
const MOON = preload("res://theatre/art/proscenium/moon.png")
const WHEEL = preload("res://theatre/art/proscenium/wheel.png")
const CLOUD = preload("res://theatre/art/proscenium/cloud.png")
const BOARDS = preload("res://theatre/art/proscenium/boards.png")
const RAIL = preload("res://theatre/art/proscenium/rail.png")
const HEAD = preload("res://theatre/art/proscenium/head.png")
const COAT = preload("res://theatre/art/proscenium/coat.png")
const NOTES = preload("res://theatre/art/proscenium/notes.png")
const VIEWER = preload("res://theatre/art/proscenium/viewer.png")
# 前两片为云，第三片为月亮。挂点和绳长也用于点击判定。
const HANG := [Vector2(427,147),Vector2(876,220),Vector2(660,161),Vector2(543,139),Vector2(799,179),Vector2(962,127),Vector2(588,114)]
const STAGE_HANG := [Vector2(291,337),Vector2(1115,139),Vector2(372,219),Vector2(504,151),Vector2(620,109),Vector2(992,148),Vector2(447,242)]
var anchors := HANG
const DIRECTOR := ["台下那位，掌声留到谢幕！", "我没睡。我在听你的停顿。", "这一遍，试试把我也骗过去。", "再给一次机会？好，最后第八次。"]
const CROWD := ["他刚才，是不是冲我挥手了？", "嘘……导演在偷听。", "票钱值了。月亮都是真吊的！", "再来一次！这回我不眨眼。"]
const OFFSET := Vector2(-224,-142)
const INK := Color("161a21")
var pieces: Array[Vector2] = []
var swings := {}
var hovered := ""
var nod_at := -10.0
var cheer_at := -10.0
var fan := -1
const NOTES_BY_PIECE := [0,12,7,2,9,14,4]
var phrase := {}
var last_note := -10.0
var response=preload("res://theatre/house_response.gd").new()
var remarks := 0
var cheers := 0
var program := false
var clock := 0.0

func advance(c, cursor: Vector2) -> void:
	update_hangers(c.stage.time,c.stage.menu,c.stage.menu and not c.title.visible)
	hovered = hit(cursor) if c.stage.pointer.selected<0 else ""

func update_hangers(t:float,menu:bool,program_visible:=false) -> void:
	clock=t
	program=program_visible
	anchors=HANG if menu else STAGE_HANG
	pieces.resize(HANG.size())
	for i in HANG.size():
		var rest: Vector2 = anchors[i]
		if program and i==2: rest = Vector2(897,127)
		var age: float = maxf(0.0,t-swings.get(i,-20.0))
		var angle := 0.053*sin(t*(1.15+i*0.074)+i*2.3)
		angle += 0.32*sin(age*7.9)*exp(-age*1.55)
		pieces[i] = Vector2(rest.x,0)+Vector2(0,rest.y).rotated(angle)

func _seat(id: int, t: float) -> Vector2:
	var i := id%15
	var row := int(id>=15)
	var x := -45+112*i if not row else -101+165*i
	var y := 764+(i%3)*13 if not row else 818-(i%2)*20
	var phase := 1.91*i+row*0.73
	var delay := absf(x+67*(1.59 if row else 1.05)-_wave_x())*0.0013
	var beat := clampf((t-cheer_at-delay)/0.58,0,1)
	var bounce := (46 if id==fan else 23)*sin(beat*PI)*(1.0-beat*0.38)
	return Vector2(x,y+5*sin(t*(1.8+i%3*0.32)+phase)-bounce)

func _wave_x() -> float:
	return 6+165*(fan-15) if fan>=15 else 25+112*fan

func hit(p: Vector2) -> String:
	if Rect2(1300,665,200,194).has_point(p) or Rect2(1210,775,342,125).has_point(p): return "house:director"
	if p.y>751:
		for id in range(25,-1,-1):
			var k := 1.59 if id>=15 else 1.05
			var delta := (p-_seat(id,clock))/k-Vector2(67,37)
			if delta.length()<41 or (absf(delta.x)<54 and delta.y>28): return "house:fan:"+str(id)
	if p.y>385: return ""
	for i in pieces.size():
		if program and i not in [2,5]: continue
		var r := Vector2(84,26) if i<2 else Vector2.ONE*(49 if i==2 else 28)
		if ((p-pieces[i])/r).length()<1: return "house:piece:"+str(i)
	return ""

func tap(stage, key: String) -> void:
	var id := key.get_slice(":",2).to_int() if key.count(":")==2 else -1
	match key.get_slice(":",1):
		"piece":
			swings[id] = stage.time
			stage.sound.cue("chime",pow(2.0,NOTES_BY_PIECE[id]/12.0))
			if stage.time-last_note>1.45: phrase.clear()
			last_note = stage.time
			phrase[id] = true
			if phrase.size()>=4 and (stage.menu or not stage.show_run.live()):
				phrase.clear()
				fan = 16
				cheer_at = stage.time
				stage.sound.cue("clap")
				stage.say("再弹一遍！这次我跟得上。",3.4)
				stage.audience_speaking = true
		"director":
			nod_at = stage.time
			stage.sound.cue("director",1.0+0.05*(remarks%3))
			var line: String = DIRECTOR[remarks%DIRECTOR.size()]
			if stage.audience_speaking and stage.time-cheer_at<3.8: line = "第三排那位，要不您上来演？"
			elif program: line = "戒指别弄丢了。上次找了半宿。" if stage.show_run.proposal() else "那封信，先念给自己听。"
			elif stage.body.fallen: line = "好，先别起来。这一幕就叫落幕。"
			stage.say(line,3.8)
			remarks += 1
		"fan":
			fan = id
			stage.sound.cue("laugh" if stage.body.fallen or cheers%2==0 else "clap",1.04,-3.0)
			cheer_at = stage.time
			var line: String = CROWD[cheers%CROWD.size()]
			if not stage.audience_speaking and stage.time-nod_at<3.8: line = "导演，您挡着我看戏啦！"
			elif stage.body.fallen: line = "哎哟！这一下是剧本里写的吗？"
			stage.say(line,3.8)
			stage.audience_speaking = true
			cheers += 1

static func star(c: CanvasItem, at: Vector2, size: float, color: Color, angle := 0.0) -> void:
	var points := PackedVector2Array()
	for i in 8:
		points.append(at+Vector2.UP.rotated(angle+i*PI/4)*(size if i%2==0 else 0.26*size))
	InkStamp.fill(c, points,color)

func decorations(c, t: float, fly_out := 0.0) -> void:
	for i in pieces.size():
		if program and i not in [2,5]: continue
		var top := Vector2(897 if program and i==2 else anchors[i].x,0)
		var point := pieces[i]
		var age: float = t-swings.get(i,-20.0)
		var hot := hovered=="house:piece:"+str(i)
		var radius := 17.0 if i<2 else (46.0 if i==2 else 15.0+3*(i%3))
		var angle := Vector2.DOWN.angle_to(point-top)
		if fly_out>0:
			var lift := smoothstep(0.12*i,0.96+0.12*i,fly_out)
			point.y -= lift*(anchors[i].y+120)
			if point.y < -100: continue
		var hook := point+Vector2.UP.rotated(angle)*radius
		if hook.y>0:
			c.draw_line(top,hook,INK,5,true)
			c.draw_line(top,hook,c.CREAM if hot else c.SUN,2,true)
		InkStamp.disc(c, hook,5,INK)
		InkStamp.ring(c, hook,4,c.SUN, 2)
		var scale := 1.0+0.12*sin(age*14)*exp(-age*4)
		if i<2:
			c.draw_set_transform(point,angle*0.68,Vector2.ONE*0.51*scale)
			c.draw_texture(CLOUD,Vector2(-217,-161),Color(1.35,1.32,1.26))
		elif i==2:
			c.draw_set_transform(point,-0.22+angle+0.1*sin(t*0.91),Vector2.ONE*0.45*scale)
			c.draw_texture(MOON,Vector2(-144,-144))
		else:
			star(c,point,radius*scale+1,c.CREAM if i%2 else c.SUN,angle)
			InkStamp.disc(c, point,3,c.SUN if i%2 else c.CREAM)
		c.draw_set_transform(Vector2.ZERO)
		if hot or age<0.48:
			var u := minf(age/0.48,1.0)
			for j in 5:
				var v := Vector2.RIGHT.rotated(j*TAU/5+0.36)
				var d := Vector2(69,23) if i<2 else Vector2.ONE*radius
				var a := point+v*(d+Vector2.ONE*(5+u*11))
				c.draw_line(a,a+v*(4+15*sin(PI*u)),c.CREAM,2.8,true)

# 幕内灯轮、台板、地灯和浮尘共用同一绘制顺序。预览不依赖菜单按钮或角色输入。
func scenery(c,t:float,center:Vector2,age:float,sun_scale:Vector2,sun_color:Color,pool_at:Vector2,pool_scale:Vector2) -> void:
	decorations(c,t)
	stage_lights(c,t,center,age,sun_scale,sun_color,pool_at,pool_scale)

func stage_lights(c,t:float,center:Vector2,age:float,sun_scale:Vector2,sun_color:Color,pool_at:Vector2,pool_scale:Vector2,view:=Transform2D.IDENTITY) -> void:
	c.draw_set_transform_matrix(view*Transform2D(t*0.087,sun_scale,0,center))
	c.draw_texture(WHEEL,Vector2(-344,-344),sun_color)
	c.draw_set_transform_matrix(view)
	# 在编辑视角露出的台板两端接续原木纹，台板下方是台基，不是另一块可摆放的地面。
	var inverse:=view.affine_inverse()
	var left:=floori(inverse.origin.x/1600.0)
	var right:=ceili((inverse*Vector2(1600,0)).x/1600.0)
	var lip:=616+BOARDS.get_height()
	var bottom:float=(inverse*Vector2(1600,724)).y
	for page in range(left,right):
		var x:=page*1600
		c.draw_texture(BOARDS,Vector2(x,616))
		if bottom>lip:
			# 镜头仰移时露出木质台基，用台板原有的版画纹理和金线收边。
			var depth:=bottom-lip+2
			for i in 10:
				var post:=x+i*160
				c.draw_texture_rect_region(BOARDS,Rect2(post,lip,160,depth),Rect2(30,54,68,28),Color("aa7379"))
				c.draw_rect(Rect2(post+5,lip+7,150,292),Color("c38044"),false,2)
				c.draw_line(Vector2(post,lip),Vector2(post,bottom),INK,5)
				star(c,Vector2(post+80,lip+49),19,Color("e7ad61"))
			c.draw_line(Vector2(x,lip),Vector2(x+1600,lip),INK,6)

	var pool_size:=POOL.get_size()*pool_scale
	c.draw_texture_rect(POOL,Rect2(pool_at-pool_size*0.5,pool_size),false)
	for i in 42:
		var h := fposmod(73*i+age*(12+3*(i%7)),470.0)
		var p := center + Vector2((i*113)%597-298+sin(age+i)*16,226-h)
		var fade := sin(PI*h/470.0)*smoothstep(260,340,p.distance_to(center))
		if fade>0.02: InkStamp.disc(c, p,1.8+i%3,Color(c.CREAM,fade*0.85))

	c.draw_set_transform(Vector2.ZERO)

func seats(c,t:float,reaction:float,watching:bool,reception=null,speaking:=false) -> void:
	var mode: String = reception.director if reception else "watch"
	var crowd: String = reception.crowd if reception else "watch"
	var beat: float = reception.age if reception else 0.0
	var mood:=response.mood(t)
	if not mood.is_empty() and (mode=="watch" or crowd=="watch" or response.TRICKS.has(response.key) or response.key in ["small","fall","cheer","pass","beat","miss","tense"]):
		mode=mood[0]
		crowd=mood[1]
		beat=t-response.at
	c.draw_texture(RAIL,Vector2(0,719))
	for row in 2:
		for i in (11 if row else 15):
			var offset := 1.91*i+row*0.73
			var id := i+row*15
			var gaze:=clampf((response.focus-(_seat(id,t).x+(106 if row else 70)))/450.0,-1,1)
			var turn := 0.75*sin(1.25*t+offset)+1.35*gaze
			var point := _seat(id,t)-Vector2(0,15*reaction*absf(sin(t*9+offset)))
			var delay := beat-0.08*((id*5)%7)
			var act := crowd if delay>=0.0 else "watch"
			if act in ["hush","wave","lean","laugh","gasp"] and (id*7+response.serial)%10>=({"wave":3,"lean":6,"hush":4,"laugh":6,"gasp":8}[act]): act="watch"
			if act=="wave":
				point.y-=15*absf(sin(delay*6))
				turn+=1.6*sin(delay*8)
			elif act=="lean":
				var tilt:=sin(PI*clampf(delay/1.8,0,1))
				turn+=2.8*gaze*tilt
				point+=Vector2(12*gaze,-20)*tilt
			if act=="mirror":
				if (id*3+response.serial)%7>1: act="watch"
				else: point.y-=17*sin(PI*clampf(delay/1.8,0,1))
			if crowd=="sparse" or (response.key in ["sky_split","star_pose"] and crowd=="mirror" and response.clap_delay(id)>=0):
				var start:=response.clap_delay(id)
				delay=beat-start
				act="polite" if start>=0 and delay>=0 and beat<1.34 else "watch"
				if act=="polite": point.y-=12*absf(sin(delay*7))
			if act=="gasp":
				point.y-=26*sin(PI*minf(delay*2.3,1.0))
				turn+=1.4*cos(i)*exp(-delay*2)
			elif act=="hush": turn+=1.6*sin(delay*2.5+row)
			elif act=="laugh":
				turn += 1.55*sin(delay*15+offset)
				point.y -= 14*absf(sin(delay*9+offset))
			elif act=="clap": point.y -= 18*absf(sin(delay*8+offset))
			elif act=="yawn": point.y += 7*(1.0-cos(delay*2.7))
			var local := t-cheer_at if id==fan else 10.0
			if hovered=="house:fan:"+str(id): point.y -= 6
			c.draw_set_transform(point,0.065*turn+0.12*sin(local*15)*exp(-local*4),Vector2.ONE*(1.59 if row else 1.05))
			if local<0.72 or hovered=="house:fan:"+str(id):
				for j in 3:
					var v := Vector2.UP.rotated((j-1)*0.52)
					var a := Vector2(70,36)+v*39
					c.draw_line(a,a+v*(6+13*sin(PI*minf(1,local/0.72))),c.GOLD,3,true)
			c.draw_texture(VIEWER,Vector2.ZERO,Color.WHITE if row else Color("c6cdd6"))
			if fposmod(t+offset,4.2)<0.16 or act in ["laugh","yawn"]:
				c.draw_rect(Rect2(62,24,31,16),INK if row else Color("11151c"),true,-1,true)
				if act in ["laugh","yawn"]:
					for x in [67,82]: c.draw_line(Vector2(x,35),Vector2(x+7,33),c.PAPER,2,true)
			if act=="wave":
				var sway:=sin(delay*12+offset)
				var palm:=Vector2(30+sway*12,14+6*absf(sway))
				c.draw_line(Vector2(44,72),palm,INK,12,true)
				InkStamp.disc(c, palm,6,c.GOLD)
				for digit in 3:
					c.draw_line(palm,palm+Vector2.UP.rotated(sway*0.45+(digit-1)*0.52)*12,c.GOLD,3,true)
			elif act=="lean":
				for x in [68,84]: InkStamp.disc(c, Vector2(x,32),4.5,c.PAPER)
			elif act=="gasp":
				InkStamp.ring(c, Vector2(77,46),5,c.PAPER, 2)
				if i%3==0:
					c.draw_line(Vector2(74,12),Vector2(72,-2),c.GOLD,4,true)
					InkStamp.disc(c, Vector2(75,17),2,c.GOLD)
			elif act=="hush" and i%3==1:
				c.draw_line(Vector2(80,56),Vector2(79,43),c.PAPER,3,true)
			elif act=="laugh": InkStamp.arc(c, Vector2(76,39),9,0.2,2.9,12,c.PAPER,2,true)
			if act=="tear": InkStamp.disc(c, Vector2(83,42+6*sin(5*delay)),2.8,Color("82d9df"))
			if act=="mirror":
				var lift:=smoothstep(0,0.38,delay)*(1-smoothstep(1.25,1.84,delay))
				for side in [-1,1]:
					var palm:=Vector2(76+side*(39+12*lift),69-68*lift)
					c.draw_line(Vector2(76+side*22,70),palm,INK,10,true)
					InkStamp.disc(c, palm,6,c.GOLD)
					for finger in [-1,0,1]: c.draw_line(palm,palm+Vector2.UP.rotated(0.42*(side+finger))*11,c.GOLD,3,true)
			if act=="polite" or (act=="clap" and (i+row)%2==0):
				var opening := 3.0+10.0*smoothstep(0.025,0.155,absf(fposmod(delay+0.19,0.455)-0.2275)) if act=="polite" else 6.0+7.0*absf(sin(12*delay+offset))
				for side in [-1,1]:
					var hand := Vector2(82+side*opening,59)
					c.draw_line(hand+Vector2(4*side,13),hand,c.GOLD,7,true)
	c.draw_set_transform(Vector2.ZERO)
	var age := t-nod_at
	var pop := sin(minf(1,age/0.52)*PI)
	watching = watching or age<1.8 or hovered=="house:director" or speaking or mode in ["prompt","despair","applaud","frown"]
	var read := smoothstep(0.28,0.82,sin(1.24*t)) if not watching else 0.0
	var origin := Vector2(1417,780+3*sin(2.5*t))
	var nod := reaction*0.11*sin(t*15)+pop*0.19+0.16*exp(-age*2.3)*sin(age*16)
	if mode in ["nod","applaud"]: origin.y += 8*sin(12*beat)
	if mode=="tilt":
		var lean:=smoothstep(0,0.31,beat)*(1-smoothstep(1.68,2.35,beat))
		origin+=Vector2(-25,-13)*lean
		nod-=lean*(0.51+0.055*sin(beat*9))
		read=0.0
		watching=true
	if mode=="despair": nod += 0.16*sin(15*beat)
	if mode=="prompt": nod -= 0.13
	if mode=="shock":
		origin.y-=25*sin(PI*minf(1,beat*2.1))
		nod-=0.19
	if mode=="listen": nod+=0.14*sin(beat*2.6)
	c.draw_set_transform(origin,-0.14)
	c.draw_texture(COAT,OFFSET)
	c.draw_set_transform(origin+Vector2(0,read*6-pop*17),-0.12-read*0.17+0.044*sin(t*2)+nod)
	c.draw_texture(HEAD,OFFSET)
	var blink := 1.0-smoothstep(0,0.11,absf(fposmod(t,3.1)-1.4))
	for i in 2:
		var eye := Vector2(-25,-24) if i else Vector2(-80,-29)
		var shift := Vector2(clampf((response.focus-1330)/80.0,-10,9),-7+15*read)
		if mode=="applaud": InkStamp.arc(c, eye,10,PI+0.25,TAU-0.25,14,INK,4,true)
		elif mode in ["shock","tilt"]:
			InkStamp.disc(c, eye+shift*0.5,6,INK)
			c.draw_line(eye-Vector2(11,27),eye+Vector2(11,-30),INK,4,true)
		elif blink>0.6: c.draw_line(eye-Vector2(13,0),eye+Vector2(13,0),INK,5,true)
		else: InkStamp.disc(c, eye+shift,11 if i else 9,INK)
	if mode in ["despair","frown"]:
		for x in [-80,-25]: c.draw_line(Vector2(x-12,-53),Vector2(x+12,-47),INK,5,true)
	if mode=="shock":
		InkStamp.disc(c, Vector2(-37,32),10,INK)
		InkStamp.disc(c, Vector2(37,-20+18*fposmod(beat,1)),6,Color("84daeb"))
	elif mode in ["applaud","tilt"]: InkStamp.arc(c, Vector2(-37,21),15,0.2,2.9,12,INK,5,true)
	elif speaking or mode=="prompt":
		c.draw_rect(Rect2(-49,27,23,6+9*absf(sin(t*19))),INK,true,-1,true)
	if watching or reaction>0.1:
		for i in 3:
			var v := Vector2.LEFT.rotated(-0.1+0.41*i)
			var p := Vector2(-116,-34)+v*9
			c.draw_line(p,p+v*(23+8*sin(9*t)),c.GOLD,5,true)
	if mode=="prompt": pop -= 1.25+0.3*sin(17*beat)
	c.draw_set_transform(origin+Vector2(0,-17*read+3*sin(3*t)+pop*16),-0.14+read*0.07+pop*0.15)
	c.draw_texture(NOTES,OFFSET)
	c.draw_set_transform(Vector2.ZERO)
	response.draw(c,t)
