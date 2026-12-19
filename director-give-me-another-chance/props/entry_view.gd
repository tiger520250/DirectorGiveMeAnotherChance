extends Node2D
const DetailInk = preload("res://actors/ink.gd")
## 门和挎包共用同一只手套，操作进度属于这一场演出。
var motion := preload("res://props/closeup_motion.gd").new()
const Ink := Color("161a21")
const Gold := Color("ffbf39")
const Paper := Color("fff0bf")
const Red := Color("df432a")
const Rust := Color("932826")
const Blue := Color("193b43")
const START := [Vector2(130,-22),Vector2(130,68),Vector2(0,90),Vector2(0,50),Vector2(0,-70)]
const TRAVEL := [Vector2(0,90),Vector2(186,0),Vector2(0,-40),Vector2(0,-160),Vector2(0,-165)]
const HINTS := ["手套放上铜环，松开。再按住下压，向右推。", "趁铜环没弹起，向右推开门。", "把手套放在搭扣上松开，再按住上提", "掀起包盖，再回手抓包里的东西。", "趁盖子落下前，抓住信封向上抽。"]
var stage
var run
var glove := Vector2(-380,-45)
var offset := Vector2.ZERO
var held := false
var attached := false
var kind := ""
var idle := 0.0
var travel_time := 0.0
var slip_x := 0.0
var recoil := 0.0
var track

# 松手给一次换指机会。进度归演出所有，退出特写时不在后台偷偷回退。
func advance_prop(dt: float) -> void:
	motion.tick(dt,glove,held)
	recoil = move_toward(recoil,0,dt*4.0)
	if complete(): return
	travel_time += dt
	var i: int = track.step
	if i==4:
		if not attached and not motion.in_reach(glove,handle(),_reach()):
			var sway := 69.0*sin(idle*3.7)*smoothstep(0.2,0.8,idle)
			slip_x = move_toward(slip_x,sway,dt*248)
	if attached: return
	idle += dt
	if idle<0.44: return
	var was: float = track.progress
	if was>0.0:
		track.progress = move_toward(was,0.0,dt*[2.1,0.8,2.1,1.0,1.4][i]*lerpf(0.45,1.22,smoothstep(0.44,0.78,idle)))
		if track.progress==0.0:
			stage.sound.cue("latch" if i<3 else "paper",0.82)
			recoil = 1.0
	elif i==1 and idle>1.25:
		track.step = 0
		track.progress = 1.0
		stage.sound.cue("latch",0.77)
		recoil = 1.0
	elif i==4 and idle>2.45:
		track.step = 3
		track.progress = 1.0
		slip_x = 0.0
		stage.sound.cue("paper",0.8)
		recoil = 1.0

func _origin(i: int) -> Vector2:
	return START[i]+Vector2(slip_x if i==4 else 0.0,0)


func bind(subject: Node, host: Node) -> void:
	stage = host
	run = host.show_run
	kind = "door" if subject==host.get_node("Door") else "bag"
	if host.get("workshop_run"): run=host.workshop_run.entry if kind=="door" else host.workshop_run.satchel
	track = run.door_track if kind=="door" else run.bag_track
	if kind=="door" and host.room.dancing() and host.room.dance.race: track=host.room.dance.race.track

func hint() -> String:
	if track.step==5: return "戒指拿到了，回舞台吧。" if run.proposal() else "信取出来了。"
	if kind=="door" and track.step>=2: return "门开了，回舞台向右走。"
	if track.step==4 and run.free_hand()<0: return "先回舞台腾出一只手。"
	if run.proposal() and track.step==4: return "捏住红宝石，向上取出戒指"
	return HINTS[track.step]

func handle() -> Vector2:
	if complete(): return glove
	return _origin(track.step)+TRAVEL[track.step]*track.progress

func _reach() -> float:
	return 104.0 if track.step==4 and not run.proposal() else 40.0

func press(p: Vector2) -> void:
	if p.distance_to(glove)>72: return
	held = true
	offset = glove-p
	if complete(): return
	attached = motion.grip_at(glove,handle(),_reach())
	if attached:
		idle = 0.0
		stage.sound.cue("tap",1.25,-3)

func cancel() -> void:
	if attached: idle = 0.0
	attached = false
	held = false

func complete() -> bool:
	return track.step >= (2 if kind=="door" else 5)

func move(p: Vector2) -> void:
	if not held or complete(): return
	var old := glove
	glove = (p+offset).clamp(Vector2(-490,-287),Vector2(490,278))
	if old==glove: return
	var i: int = track.step
	var grip := handle()
	var path: Vector2 = TRAVEL[i]
	var axis := path.normalized()
	if not attached: return
	var drag := glove-motion.offset
	var lateral := absf((drag-grip).cross(axis))
	if lateral>(148 if i==4 else 78) or (drag-grip).dot(axis)<-70:
		attached = false
		idle = 0.0
		return
	if i==4: slip_x = clampf(drag.x,-108,108)
	if (glove-old).dot(axis)<=0 and track.progress<=0: return
	var travel := (drag-_origin(i)).dot(axis)
	var tolerance := minf(16,path.length()*0.14)
	track.progress = clampf(travel/(path.length()-tolerance),0,1)
	if track.progress<1: return
	if not run.advance_entry(track):
		track.progress = 0.99
		return
	idle = 0.0
	recoil = 1.0
	motion.burst(START[i]+TRAVEL[i]+Vector2(slip_x,0),true)
	attached = i==0 or i==2
	if i==0:
		# 拐弯时以手所在的横坐标为起点，允许圆弧转向。
		motion.offset = Vector2(clampf(glove.x-130,-14,14),glove.y-68)
	elif i==2:
		# 同一次提拉越过锁扣的行程，剩下的距离继续作用在包盖上。
		track.progress = clampf((50-drag.y)/160,0,1)
		if track.progress>=1:
			run.advance_entry(track)
			attached = false


static func satchel(c: Node2D, flap: float, buckle: float, envelope = null, pull := 0.0, shift := 0.0) -> void:
	var pouch := Rect2(-223,-87,446,296)
	c.draw_rect(pouch.grow(7),Ink,true,-1,true)
	c.draw_rect(pouch,Rust,true,-1,true)
	c.draw_rect(Rect2(-210,-70,420,147),Ink,true,-1,true)
	if flap>0:
		DetailInk.animated_rect(c,Rect2(-219,-85-flap*136,438,140*flap),Ink)
		DetailInk.animated_rect(c,Rect2(-208,-74-flap*136,416,128*flap),Rust)
		c.draw_dashed_line(Vector2(-195,-57-flap*136),Vector2(195,-57-flap*136),Gold,4,11)
	if flap>=0.94: _clasp(c,Vector2(0,90-flap*160-40*buckle))
	if envelope: envelope.draw_badge(c,Rect2(-144+shift,-85-pull*165,288,170))
	c.draw_rect(Rect2(-223,-14,446,222),Ink,true,-1,true)
	c.draw_rect(Rect2(-216,-6,432,207),Red,true,-1,true)
	c.draw_dashed_line(Vector2(-203,183),Vector2(203,183),Paper,4,11)
	for s in [-1,1]:
		c.draw_rect(Rect2(165*s-18,-4,36,205),Ink,true,-1,true)
		c.draw_rect(Rect2(165*s-12,-4,24,205),Rust,true,-1,true)
		DetailInk.circle(c, Vector2(165*s,163),8,Gold,true,-1,true)
	var y := 62-flap*126
	if flap<0.94:
		var shade := 12.0+16*sin(flap*PI)
		DetailInk.fill(c, [Vector2(-221,y-31),Vector2(0,y+18),Vector2(221,y-31),Vector2(221,y-31+shade),Vector2(0,y+18+shade),Vector2(-221,y-31+shade)],Color(Ink,0.46))
		var lid := PackedVector2Array([Vector2(-228,-98),Vector2(228,-98),Vector2(221,y-31),Vector2(0,y+18),Vector2(-221,y-31),Vector2(-228,-98)])
		DetailInk.fill(c, lid,Red)
		DetailInk.stroke(c, lid,Ink,8,true)
		c.draw_line(Vector2(-200,y-49),Vector2(0,y-4),Gold,5,true)
		c.draw_line(Vector2(200,y-49),Vector2(0,y-4),Gold,5,true)
	var lock := Vector2(0,y+28-40*buckle-34*flap)
	if buckle>0:
		c.draw_rect(Rect2(-23,89,46,30),Ink,true,-1,true)
		c.draw_rect(Rect2(-14,98,28,10),Gold,true,-1,true)
	if flap<0.94: _clasp(c,lock)

static func _clasp(c: Node2D, lock: Vector2) -> void:
	c.draw_rect(Rect2(lock-Vector2(35,46),Vector2(70,92)),Ink,true,-1,true)
	c.draw_rect(Rect2(lock-Vector2(27,38),Vector2(54,76)),Gold,true,-1,true)
	DetailInk.circle(c, lock,16,Ink,true,-1,true)
	DetailInk.circle(c, lock,9,Paper,true,-1,true)

func _door() -> void:
	var press_amount: float = track.progress if track.step==0 else 1.0
	var slide: float = track.progress if track.step==1 else (1.0 if complete() else 0.0)
	preload("res://props/door_art.gd").panel(self,Rect2(-273,-220,546,468),46,Ink,Ink,6)
	preload("res://props/door_art.gd").panel(self,Rect2(-260,-207,520,442),46,Blue,Ink,5)
	if slide>0: DetailInk.circle(self, Vector2(-159,-91),68,Gold,true,-1,true)
	for i in 9: draw_line(Vector2(-260,40+i*19),Vector2(-250+186*slide,40+i*19),Ink,5,true)
	var x := 186*slide
	var door := Rect2(-237+x,-211,546-50*slide,448)
	if slide>0:
		DetailInk.fill(self, [Vector2(-262,-211),Vector2(-262+x,-211),Vector2(-262+x,237),Vector2(-262,237)],Color(Gold,slide*0.22))
		for j in 13:
			var f := fposmod(j*0.38+travel_time*0.24,1.0)
			DetailInk.circle(self, Vector2(-262+x*(0.5+0.41*sin(j*23.1+f)),-188+404*f),3.5*sin(f*PI),Paper,true,-1,true)
		DetailInk.animated_rect(self,Rect2(-262+x*0.82,-211,x*0.18,448),Color(Ink,0.4))
	# 门缝的暖光随着门板横移铺到地上。
	if slide>0.01:
		var beam := Color(Gold,0.42*slide)
		DetailInk.fill(self, [Vector2(-261,234),Vector2(-262+x,234),Vector2(-289+x,273),Vector2(-418,273)],beam)
		for i in 3:
			var a := Vector2(-261,-176+i*135+8*sin(travel_time*3+i))
			DetailInk.fill(self, [a,a+Vector2(x,36),a+Vector2(x,87),a+Vector2(0,14)],Color(Paper,0.29*slide))
		draw_rect(Rect2(x-269,-208,7,442),Color(Paper,slide),true,-1,true)
	preload("res://props/door_art.gd").leaf(self,door,28,29,true)
	# 同一枚铜环沿暗槽下压开锁。环底与手套的逻辑抓点重合。
	var rail := Vector2(130+x,-111)
	var plate := Rect2(54+x,-170,152,323)
	draw_rect(plate,Color("112e39"),true,-1,true)
	draw_rect(plate,Ink,false,6,true)
	draw_rect(plate.grow(-9),Color("418482"),false,3,true)
	for side in [-1,1]: DetailInk.circle(self, Vector2(130+x+side*46,124),5,Gold,true,-1,true)
	draw_line(rail,rail+Vector2(0,90),Ink,28,true)
	draw_line(rail,rail+Vector2(0,90),Color("a26539"),8,true)
	var grip := Vector2(130+x,-22+90*press_amount)
	preload("res://props/door_art.gd").knocker(self,grip,54,recoil*0.45,0.5+0.5*sin(travel_time*3))
	motion.glint(self,grip+Vector2(-34,-16),0.8,18)
	var bolt := Vector2(x-252,-20)
	draw_rect(Rect2(bolt-Vector2(9,24),Vector2(58,48)),Ink,true,-1,true)
	draw_rect(Rect2(bolt+Vector2(23*press_amount-8,-12),Vector2(45-23*press_amount,24)),Gold,true,-1,true)
	draw_line(bolt+Vector2(23*press_amount,-6),bolt+Vector2(34,-6),Paper,4,true)

func _draw() -> void:
	draw_rect(Rect2(-511,-306,1022,603),Ink,true,-1,true)
	draw_rect(Rect2(-502,-297,1004,585),Blue,true,-1,true)
	draw_rect(Rect2(-492,-287,984,565),Gold,false,3,true)
	motion.rays(self,Vector2.ZERO,Vector2(475,264),36,Color("31545a"),231)
	if kind=="door": _door()
	else:
		var n: int = track.step
		var t: float = track.progress
		var bounce := sin(recoil*TAU*1.4)*recoil
		draw_set_transform(Vector2(0,bounce*5),0,Vector2(1.0-bounce*0.018,1.0+bounce*0.024))
		satchel(self, t if n==3 else float(n>3), t if n==2 else 1.0,run.letter if n<5 and not run.proposal() else null,t if n==4 else 0.0,slip_x)
		if run.proposal() and n>=4:
			preload("res://props/ring.gd").jewel(self,Vector2(slip_x,-39-165*(t if n==4 else 1.0)),1.5)
		elif n==5: run.letter.draw_badge(self,Rect2(-144+slip_x,-251,288,170))
		draw_set_transform(Vector2.ZERO)
		if n==4:
			var prize := Vector2(slip_x,-70-165*t)
			motion.glint(self,prize+Vector2(-13,-8) if run.proposal() else prize+Vector2(110,12),0.25,19)
		elif n<4:
			motion.glint(self,handle()+Vector2(-19,-24))
		for s in [-1,1]:
			var stitch := Vector2(s*165,154-132*fmod(motion.clock*0.55,1.0))
			draw_line(stitch,stitch+Vector2(0,9),Color(Paper,0.72),4,true)
	if not complete():
		var grip := handle()
		var i: int = track.step
		if i in [1,4] and not attached:
			var limit := 1.25 if i==1 else 2.45
			var left := clampf(1.0-idle/limit,0.0,1.0)
			DetailInk.arc(self, grip,52,-PI/2,TAU*left-PI/2,44,Ink,12,true)
			DetailInk.arc(self, grip,52,-PI/2,TAU*left-PI/2,44,Gold if left>0.35 else Red,6,true)
		if not held and motion.in_reach(glove,grip,_reach()):
			DetailInk.arc(self, glove,53,0,TAU,48,Gold,5,true)
		elif held: motion.target(self,grip,TRAVEL[i].normalized(),attached,track.progress,glove)
		if i==0 and not attached and track.progress==0:
			DetailInk.stroke(self, [grip+Vector2(46,0),grip+Vector2(46,90),grip+Vector2(104,90)],Gold,4,true)
			var follow := fmod(travel_time*110,148.0)
			DetailInk.circle(self, grip+Vector2(46+maxf(0,follow-90),minf(90,follow)),7,Paper,true,-1,true)
	motion.sparks(self)
	motion.draw_hand(self,glove,attached)
