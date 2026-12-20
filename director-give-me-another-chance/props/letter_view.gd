extends "res://props/core/prop_interaction.gd"
const DetailInk = preload("res://actors/ink.gd")
const Letter = preload("res://props/letter.gd")
const Art = preload("res://props/closeup_art.gd")
var motion := preload("res://props/closeup_motion.gd").new()
const FOCUS = preload("res://props/letter_focus.gdshader")
const INK := Letter.INK
const PAPER := Letter.PAPER
const RED := Letter.RED
const GOLD := Letter.GOLD
const TEAL := Color("193b43")
const RUST := Color("a73025")
const HEADINGS := ["撕 开 封 口", "抽 出 信 纸", "展 开 折 页", "最 后 一 封 信"]
const DOCK := Vector2(362,-84)
const HAND_DOCK := Vector2(-362,-84)
const GRAB_RADIUS := 42.0
const HAND := 0
const LIGHT := Vector2(91,39)
const EYE := 3
var letter: Letter
var theatre
var gesture := -1
var start := Vector2.ZERO
var glove := HAND_DOCK
var glove_origin := HAND_DOCK
var grabbed_step := -1
var gaze := DOCK
# 四分之一分辨率记录各字的最后注视时间，快速扫过也能分别失焦。
var visits := Image.create(128,96,false,Image.FORMAT_RF)
var history: ImageTexture
const WIND_START := 2.0
const WIND_LENGTH := 4.5
var stamped := PackedFloat32Array()
var eye_origin := DOCK
var seen: Array
var rereading := false
var breeze := 0.0
var folds := 0
var creased := false
var tear_mark := 0
var flecks: Array[Vector3] = []
const MELT_TIME := 0.52
const MASK := Color("0d1014")
var lit: Array[Vector3] = []
var settle := 0.0
var pinning := false
const SEAL := Vector2(223,147)

# 读到一半，纸角先抖再翻。用手提前按住蜡印，或者事后拉开折角。
func advance_prop(dt: float) -> void:
	motion.tick(dt,glove,gesture==HAND)
	focus.set_shader_parameter("clock",motion.clock)
	settle = move_toward(settle,0,dt*3.7)
	while not flecks.is_empty() and motion.clock-flecks[0].z>0.42: flecks.pop_front()
	while not lit.is_empty() and motion.clock-lit[0].z>=MELT_TIME: lit.pop_front()
	var pinned := letter.step()==3 and gesture==HAND and glove.distance_to(SEAL)<66
	if pinned and not pinning: motion.burst(SEAL)
	pinning = pinned
	if not theatre.show_run.live() or rereading or finished(): return
	if letter.step()==3:
		if creased:
			creased = false
			breeze = 0.0
		if folds>=2: return
		if pinning:
			if breeze>WIND_START:
				theatre.sound.cue("tick")
				folds += 1
			breeze = 0.0
			return
		var before := breeze
		breeze += dt
		if before<WIND_START and breeze>=WIND_START: theatre.sound.cue("wind")
		if before<WIND_START+3.1 and breeze>=WIND_START+3.1: theatre.sound.cue("paper",1.16,-2)
		if breeze>=WIND_START+WIND_LENGTH:
			creased = true
			folds += 1
			letter.unfold = 0.995
			theatre.sound.cue("paper",0.84)
			_refresh_ink()
	elif creased and grabbed_step!=2 and letter.unfold>0.45:
		letter.unfold = move_toward(letter.unfold,0.45,dt*0.65)
		_refresh_ink()
		letter.queue_redraw()

var rows: PackedStringArray
const STOCK = preload("res://props/letter_stock.png")
var ink_layer := SubViewport.new()
var glyphs := Node2D.new()
var focus := ShaderMaterial.new()
var tools := Node2D.new()
var partner_tools := Node2D.new()


var reader_id:=""
func bind(item: Letter, stage: Node, actor_id:="") -> void:
	reader_id=actor_id
	letter = item
	theatre = stage
	tear_mark = int(letter.tear*5)
	rows = PackedStringArray(["致亲爱的你"])
	rows.append_array(letter.lines)
	stamped.resize(rows.size())
	stamped.fill(-1.0)
	var reader=stage.body if reader_id=="" else stage.workshop_run.ensemble.actors[reader_id]
	var memory: Dictionary = reader.reading_memory
	if not memory.has(item):
		var progress := []
		for line in rows:
			var flags := PackedByteArray()
			flags.resize(line.length())
			progress.append(flags)
		memory[item] = progress
	seen = memory[item]
	rereading = finished()
	# 只缓存已显现的墨迹。眼睛移动只更新模糊中心，不重绘整张纸。
	ink_layer.size = Vector2i(512,384)
	ink_layer.transparent_bg = true
	ink_layer.disable_3d = true
	add_child(ink_layer)
	ink_layer.add_child(glyphs)
	glyphs.position = Vector2(ink_layer.size)/2
	glyphs.draw.connect(_draw_ink)
	var print_layer := Sprite2D.new()
	print_layer.texture = ink_layer.get_texture()
	focus.shader = FOCUS
	visits.fill(Color(-6,0,0))
	history = ImageTexture.create_from_image(visits)
	focus.set_shader_parameter("last_seen",history)
	focus.set_shader_parameter("ink", INK)
	focus.set_shader_parameter("gaze", gaze)
	print_layer.material = focus
	add_child(print_layer)
	partner_tools.modulate=Color(0.45,1,0.95,0.66)
	add_child(partner_tools)
	partner_tools.draw.connect(_draw_partner)
	add_child(tools)
	tools.draw.connect(_draw_tools)
	_refresh_ink()


func _refresh_ink() -> void:
	glyphs.queue_redraw()
	ink_layer.render_target_update_mode = SubViewport.UPDATE_ONCE


func row_y(i: int) -> float:
	return -170.0 if i == 0 else -105.0 + (i-1)*71


func cell(i: int, j: int) -> Vector2:
	return Vector2(-195 + j*minf(34.0,425.0/maxi(1,rows[i].length()-1)),row_y(i))


func exposed(i: int) -> bool:
	return letter.step() == 3 or (letter.step() == 2 and row_y(i)+20 < handle().y-45)


func finished() -> bool:
	return seen.all(func(flags): return not flags.has(0))


func complete() -> bool:
	return not rereading and letter.step()==3 and finished() and lit.is_empty()


func hint() -> String:
	match letter.step():
		0: return "手套放上红纸签后松开，再按住向右撕。"
		1: return "手套放上箭头后松开，再按住向上抽。"
		2: return "手套搭上折角松开，再按住向下展开。"
	if breeze>WIND_START: return "风来了！把手套按到右下蜡印上。"
	return "读完了。该怎么告诉她呢？" if finished() else "拖动眼睛照亮黑块，移回来就能看清旧字。"


func handle() -> Vector2:
	match letter.step():
		0: return Vector2(-267 + 534*letter.tear, -133)
		1: return Vector2(0, -73-116*letter.pull)
		2: return Vector2(224, 14+188*letter.unfold)
	return gaze


func press(p: Vector2) -> void:
	start = p
	var eye_distance := p.distance_to(gaze)
	if gaze.x < 302: eye_distance = minf(eye_distance,p.distance_to(gaze+Vector2(0,60))+28)
	var near_eye := letter.step() >= 2 and eye_distance <= 64
	if p.distance_to(glove) <= 70 and (not near_eye or p.distance_to(glove) < eye_distance):
		gesture = HAND
		glove_origin = glove
		if letter.step()<3 and motion.grip_at(glove,handle(),GRAB_RADIUS):
			grabbed_step = letter.step()
			theatre.sound.cue("tap",1.27,-6)
	elif near_eye:
		gesture = EYE
		eye_origin = gaze


func move(p: Vector2) -> void:
	var delta := p - start
	if gesture == EYE:
		move_eye((eye_origin+delta).clamp(Vector2(-272,-178),Vector2(DOCK.x,139)))
	elif gesture == HAND:
		_move_glove((glove_origin+delta).clamp(Vector2(-382,-234),Vector2(382,233)))


func _move_glove(target: Vector2) -> void:
	var previous := glove
	glove = target
	var step := letter.step()
	if previous == glove or step >= EYE: return
	var grip := handle()
	var axis := Vector2.RIGHT if step == 0 else Vector2.UP if step == 1 else Vector2.DOWN
	if grabbed_step != step: return
	var delta := glove-motion.offset-grip
	var forward := delta.dot(axis)
	if absf(delta.cross(axis))>78 or forward < -70:
		grabbed_step = -1
		return
	if forward<=0 or (glove-previous).dot(axis)<=0: return
	match step:
		0:
			var old := int(letter.tear*30)
			letter.tear = minf(1,letter.tear+forward/534)
			if letter.tear>=0.968: letter.tear = 1
			for j in range(old,int(letter.tear*30)):
				flecks.append(Vector3(-267+j*17.8,j,motion.clock))
			if int(letter.tear*5)>tear_mark:
				tear_mark = int(letter.tear*5)
				theatre.sound.cue("tear",1.25+0.09*tear_mark,-7)
		1:
			letter.pull = minf(1,letter.pull+forward/116)
			if letter.pull>=0.88: letter.pull = 1
		2:
			letter.unfold = minf(1,letter.unfold+forward/188)
			if letter.unfold>=0.91: letter.unfold = 1
	letter.queue_redraw()
	if step == 2: _refresh_ink()
	if step != letter.step():
		settle = 1.0
		motion.burst(glove,true)
		grabbed_step = -1
		theatre.sound.cue("paper")


func cancel() -> void:
	gesture = -1
	grabbed_step = -1


func lit_cell(i:int,j:int,a:Vector2,b:Vector2) -> bool:
	var center:=cell(i,j)/LIGHT
	return center.distance_squared_to(Geometry2D.get_closest_point_to_segment(center,a,b))<=1.0

func move_eye(target: Vector2) -> void:
	if gaze == target: return
	# 扫过的整个椭圆轨迹都算被照亮，快速滑动或低帧率不会漏字。
	var a := gaze / LIGHT
	var b := target / LIGHT
	gaze = target
	focus.set_shader_parameter("gaze",gaze)
	var changed := false
	var completed := false
	for i in rows.size():
		if not exposed(i): continue
		var incomplete: bool = seen[i].has(0)
		for j in rows[i].length():
			if lit_cell(i,j,a,b):
				var pixel := Vector2i((cell(i,j)/4.0).round())+Vector2i(64,48)
				visits.fill_rect(Rect2i(pixel-Vector2i(4,5),Vector2i(9,11)),Color(motion.clock,0,0))
				if seen[i][j]: continue
				seen[i][j] = 1
				lit.append(Vector3(i,j,motion.clock))
				changed = true
		if incomplete and not seen[i].has(0):
			stamped[i] = motion.clock
			completed = true
	history.update(visits)
	if changed:
		if theatre.get("workshop_run"):
			if reader_id!="": theatre.workshop_run.observe_for(reader_id,letter,seen)
			else: theatre.workshop_run.observe_letter(letter,seen)
		_refresh_ink()
		if not completed: theatre.sound.cue("tick",1.2,-9.0)
	if completed: theatre.sound.cue("bow" if finished() else "tick")


func _draw_ink() -> void:
	var face: Font = theatre.hud.heavy
	for i in rows.size():
		if not exposed(i): continue
		var size := 27 if i == 0 else 30
		var offset := Vector2(-size,face.get_ascent(size)-face.get_descent(size))*0.5
		for j in rows[i].length():
			if seen[i][j]: glyphs.draw_string(face,(cell(i,j)+offset).round(),rows[i][j],0,-1,size)


# 遮罩画在文字缓存上方。扫过就记住这个字，不要求玩家停留等墨迹散完。
func _melt(center: Vector2, age: float) -> void:
	var u := clampf(age,0,1)
	var seed_value := center.x*0.41+center.y*0.13
	var corner := center-Vector2(15,15)
	var ink := Color(MASK,1.0-smoothstep(0.52,0.96,u))
	for k in 10:
		var bias := sin(k*1.5+seed_value)*0.12+cos(k*3.1+seed_value)*0.05
		var t := smoothstep(0.02+bias,0.84+bias,u)
		var h := roundf(30*t)
		if h<30:
			tools.draw_rect(Rect2(corner+Vector2(3*k,h),Vector2(3,30-h)),ink,true,-1,true)
		if k%3==1 and t>0.18:
			DetailInk.circle(tools, corner+Vector2(3*k+1.5,30+t*7),2.2*sin(t*PI),ink,true,-1,true)
	var shine := sin(PI*u)
	tools.draw_line(corner+Vector2(0,32),corner+Vector2(30*shine,32),Color(RUST,shine),2,true)


var partner_tool := -1
var partner_point := Vector2.ZERO
var partner_step := -1

func partner_read(hand:Vector2, eye:Vector2, mode:int, marks:Array) -> void:
	partner_tool=mode
	partner_point=eye if mode==EYE else hand
	if marks.size()!=seen.size(): return
	var dirty:=partner_step!=letter.step()
	partner_step=letter.step()
	for i in seen.size():
		if not marks[i] is PackedByteArray or marks[i].size()!=seen[i].size() or not exposed(i): continue
		for j in seen[i].size():
			if not marks[i][j] or seen[i][j]: continue
			seen[i][j]=1
			lit.append(Vector3(i,j,motion.clock))
			var pixel:=Vector2i((cell(i,j)/4.0).round())+Vector2i(64,48)
			visits.fill_rect(Rect2i(pixel-Vector2i(4,5),Vector2i(9,11)),Color(motion.clock,0,0))
			dirty=true
	if dirty:
		history.update(visits)
		_refresh_ink()
		if theatre.get("workshop_run"):
			if reader_id!="": theatre.workshop_run.observe_for(reader_id,letter,seen)
			else: theatre.workshop_run.observe_letter(letter,seen)

func _draw_partner() -> void:
	if partner_tool==HAND: Art.glove(partner_tools,partner_point,1,0,Vector2.ONE)
	elif partner_tool==EYE: Art.eye(partner_tools,partner_point,true,true,motion.clock)

func _draw_tools() -> void:
	for chip in flecks:
		var age := (motion.clock-chip.z)/0.42
		var p := Vector2(chip.x-age*(38+35*sin(chip.y*4)),-133-age*(234+66*cos(chip.y))+age*age*300)
		var v := Vector2.RIGHT.rotated(age*8+chip.y)*5
		tools.draw_line(p-v,p+v,Color(GOLD if int(chip.y)%3==0 else PAPER,1-age*age),5,true)
	for mark in lit:
		if exposed(int(mark.x)):
			_melt(cell(int(mark.x),int(mark.y)),(motion.clock-mark.z)/MELT_TIME)
	if gesture != HAND and letter.step()<3 and motion.in_reach(glove,handle(),GRAB_RADIUS):
		DetailInk.arc(tools, glove,53,0,TAU,48,GOLD,5,true)
	if gesture != HAND: motion.draw_hand(tools,glove,false)
	if letter.step() >= 2: Art.eye(tools,gaze,gaze.x < 302,gesture == EYE,motion.clock)
	if gesture == HAND and letter.step()<3:
		var step := letter.step()
		motion.target(tools,handle(),[Vector2.RIGHT,Vector2.UP,Vector2.DOWN][step],grabbed_step==step,[letter.tear,letter.pull,letter.unfold][step],glove)
	if pinning: DetailInk.arc(tools, SEAL,50,0,TAU,44,GOLD,5,true)
	motion.sparks(tools)
	if gesture == HAND: motion.draw_hand(tools,glove,grabbed_step>=0 or pinning)


func text(words: String, center: Vector2, size: int, color: Color) -> void:
	var face: Font = theatre.hud.heavy
	var offset := Vector2(-face.get_string_size(words,0,-1,size).x,face.get_ascent(size)-face.get_descent(size))*0.5
	draw_string(face, (center+offset).round(),words,0,-1,size,color)


func sheet(r: Rect2, pigment: Color) -> void:
	draw_rect(Rect2(r.position+Vector2(9,11),r.size),INK,true,-1,true)
	draw_rect(r,pigment,true,-1,true)
	var stock_area := Rect2(Vector2.ZERO,r.size.min(STOCK.get_size()))
	draw_texture_rect_region(STOCK,r,stock_area,Color(1,1,1,1.0 if pigment==PAPER else 0.32))
	draw_rect(r,INK,false,6,true)
	draw_rect(r.grow(-12),Color(INK,0.46),false,2,true)


func arrow(at: Vector2, angle: float) -> void:
	draw_set_transform(at,angle)
	DetailInk.circle(self, Vector2.ZERO,33,INK,true,-1,true)
	DetailInk.circle(self, Vector2.ZERO,28,GOLD,true,-1,true)
	var pulse := 3.0*sin(theatre.time*11)
	var tip := Vector2(14+pulse,0)
	draw_line(Vector2(-16+pulse,0),tip,INK,6,true)
	DetailInk.stroke(self, [tip+Vector2(-13,-13),tip,tip+Vector2(-13,13)],INK,6,true)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if not letter: return
	var step := letter.step()
	tools.queue_redraw()
	partner_tools.queue_redraw()
	var back := Rect2(-442,-299,884,598)
	draw_rect(Rect2(back.position+Vector2(12,14),back.size),INK,true,-1,true)
	draw_rect(back,TEAL,true,-1,true)
	draw_rect(back,INK,false,8,true)
	draw_rect(back.grow(-10),GOLD,false,3,true)
	for side in [-1,1]:
		for j in 39:
			var y := -271 + j*14
			draw_line(Vector2(427*side,y),Vector2(405*side,y+10),Color("356363"),3,true)
		var x: int = 233*side
		draw_line(Vector2(x-57,-282),Vector2(x+57,-282),GOLD,2,true)
		DetailInk.fill(self, [Vector2(x,-297),Vector2(x+9,-282),Vector2(x,-267),Vector2(x-9,-282)],GOLD)
	DetailInk.fill(self, [Vector2(-181,-318),Vector2(186,-318),Vector2(170,-248),Vector2(-195,-248)],INK)
	DetailInk.fill(self, [Vector2(-183,-322),Vector2(179,-322),Vector2(165,-255),Vector2(-197,-255)],RED)
	text(HEADINGS[step],Vector2(-7,-290),34,PAPER)
	if step < 2: envelope()
	else: page()
	motion.glint(self,Vector2(232,-282),0.1)


func envelope() -> void:
	var opened := letter.tear == 1
	var top := -25.0-115*settle*settle if opened else -165.0
	var r := Rect2(-293,top,586,182-top)
	sheet(r,Color("f0c979"))
	if opened:
		var h := handle().y+12*settle*sin(2*PI*settle)
		var flutter := 0.026*sin(letter.pull*PI)*sin(12*motion.clock)
		draw_set_transform(Vector2.ZERO,flutter)
		sheet(Rect2(-254,h-31,508,170-h),PAPER)
		for i in 4: draw_line(Vector2(-190,h+25+38*i),Vector2(153-i*15,h+25+38*i),Color("c99563"),3,true)
		text("亲  启",Vector2(-119,h+1),29,RUST)
		draw_set_transform(Vector2.ZERO)
		draw_rect(r,Color("f0c979"),true,-1,true)
		draw_texture_rect(STOCK,r,false,Color(1,1,1,0.35))
		draw_rect(r,INK,false,6,true)
	else:
		for j in 19:
			for k in 8:
				DetailInk.circle(self, Vector2(-260+j*28,-98+k*27),2,Color(INK,0.21),true,-1,true)
	var bottom := PackedVector2Array([Vector2(-289,178),Vector2(0,top+52),Vector2(289,178)])
	DetailInk.fill(self, bottom,Color("ffdfa0"))
	DetailInk.stroke(self, bottom,INK,5,true)
	if opened:
		arrow(handle(),-PI/2)
	else:
		var flap := PackedVector2Array([Vector2(-290,-160),Vector2(0,47),Vector2(290,-160)])
		DetailInk.fill(self, flap,PAPER)
		DetailInk.stroke(self, flap,INK,7,true)
		DetailInk.stroke(self, [Vector2(-212,-123),Vector2(0,24),Vector2(212,-123)],RUST,3,true)
		var h := handle()
		draw_dashed_line(h,Vector2(278,h.y),INK,4,12)
		draw_line(Vector2(-284,h.y),h,RUST,8,true)
		var curl := 14+sin(PI*letter.tear)*24+sin(motion.clock*9+letter.tear*25)*6
		DetailInk.fill(self, [h+Vector2(-45,-3),h+Vector2(-92,-curl),h+Vector2(-62,-curl-11),h+Vector2(3,-4)],RED)
		for j in int(letter.tear*44):
			var x := -281 + j*12
			DetailInk.fill(self, [Vector2(x,-136),Vector2(x+6,-144-j%4),Vector2(x+12,-136)],RUST)
		draw_rect(Rect2(h-Vector2(46,30),Vector2(85,60)),RED,true,-1,true)
		arrow(h,0)
	Letter.seal(self,Vector2(0,92 if opened else 46),53)
	for i in 3:
		var y := 103+i*13
		DetailInk.stroke(self, [Vector2(132,y),Vector2(155,y-5),Vector2(182,y),Vector2(204,y-5),Vector2(222,y)],RUST,3,true)
	DetailInk.circle(self, Vector2(236,115),37,RUST,false,3,true)
	text("夜",Vector2(236,112),27,RUST)


func page() -> void:
	var end := 14.0+188.0*letter.unfold
	_living_page(end)
	for j in 3:
		draw_line(Vector2(144,-181+j*10),Vector2(248,-181+j*10),RUST,3,true)
	if gaze.x < 302:
		draw_set_transform(gaze,0,Vector2(1,0.49))
		for j in 12: DetailInk.circle(self, Vector2.ZERO,114-j*6+4*sin(motion.clock*4),Color(GOLD,0.075),true,-1,true)
		draw_set_transform(Vector2.ZERO)
	for i in rows.size():
		if not exposed(i): continue
		var y := row_y(i)
		draw_line(Vector2(-251,y+27),Vector2(250,y+27),Color("c99f6c"),2,true)
		for j in rows[i].length():
			if not seen[i][j]: draw_rect(Rect2(cell(i,j)-Vector2(15,15),Vector2(30,30)),MASK,true,-1,true)
		if not seen[i].has(0):
			var stamp := clampf((motion.clock-stamped[i])*3.4,0,1)
			var mark := Vector2(-245,y+9)
			var pop := sin(PI*stamp)
			draw_line(mark,mark+Vector2(-9,-9)*smoothstep(0,0.35,stamp),RUST,5+3*pop,true)
			draw_line(mark,mark+Vector2(19,-20)*smoothstep(0.24,0.8,stamp),RUST,5+3*pop,true)
			if stamp<1: DetailInk.arc(self, mark-Vector2(0,9),12+23*stamp,0,TAU,32,Color(RUST,1-stamp),3,true)
	if letter.unfold < 1:
		_roll(end)
		arrow(handle(),PI/2)
	else:
		var seal := Vector2(223,147)
		if breeze>WIND_START and folds<2 and not finished():
			var u := clampf((breeze-WIND_START)/WIND_LENGTH,0,1)
			_gust(u)
			DetailInk.arc(self, seal,43,-PI/2,TAU*(1-u)-PI/2,42,RED,6,true)
		Letter.seal(self,seal,33+settle*7*sin(settle*TAU))
		if settle>0: DetailInk.arc(self, seal,35+48*(1-settle),0,TAU,50,Color(RUST,settle),4,true)


# 卷边按横向切片；手在右边，靠近手的部分先展平，左边延迟起伏。
func _roll(end: float) -> void:
	var edge := PackedVector2Array()
	var lift := sin(letter.unfold*PI)
	var clock := motion.clock*5.1
	for i in 37:
		var t := i/36.0
		var phase_shift := t*7.0+folds*2.1
		var wave := 4*sin(phase_shift+clock)+2.1*sin(phase_shift*2.7-clock*0.61)
		var rise := t*lift*(54+wave*1.4) if creased else wave*0.45
		edge.append(Vector2(lerpf(-287,287,t),end-41-rise+4*sin(phase_shift)))
	for i in 36:
		var a := edge[i]
		var b := edge[i+1]
		var foot_a := Vector2(a.x,end-3)
		var foot_b := Vector2(b.x,end-3)
		DetailInk.fill(self, [a,b,foot_b,foot_a],Color("f6cf87"))
		for j in 5:
			var offset := Vector2.UP*(j*2+1)
			draw_line(a+offset,b+offset,Color(INK,0.21-j*0.04),2.2,true)
			var u := (j+1)*0.09
			draw_line(a.lerp(foot_a,u),b.lerp(foot_b,u),Color(PAPER,0.9-u*1.85),4.5,true)
	DetailInk.stroke(self, edge,Color("895431"),3,true)

func _gust(u: float) -> void:
	var clock := motion.clock
	var strength := smoothstep(0,0.24,u)*(0.45+u*0.55)
	var wind := 0.84+0.11*sin(clock*13)+0.05*sin(clock*23+folds)
	var span := 18+strength*wind*228
	var a := Vector2(289-span,202)
	var b := Vector2(289,202-span*(0.86+0.06*sin(clock*8)))
	var axis := b-a
	var inward := Vector2(axis.y,-axis.x).normalized()
	var edge := PackedVector2Array()
	var rim := PackedVector2Array()
	for i in 25:
		var t := i/24.0
		var curve := sin(t*PI)
		var crease := a.lerp(b,t)+inward*curve*(3+sin(clock*7+t*9))*strength
		var height := span*curve*(0.58-0.19*t+0.04*sin(clock*9+4*t))
		edge.append(crease)
		rim.append(crease+inward*height)
	# 掀起的纸角露出桌面，反面沿弧形折线逐渐转亮。
	DetailInk.fill(self, [a+Vector2(-3,17),a-Vector2(3,0),b-Vector2(0,4),b+Vector2(17,-4),Vector2(306,219)],TEAL)
	draw_line(a,b,INK,5,true)
	for j in range(6,0,-1):
		var shift := Vector2(-j*1.7,j*1.1)
		DetailInk.stroke(self, Transform2D(0,shift)*rim,Color(INK,0.055),j*3.0,true)
	for i in 24:
		var strip := PackedVector2Array([edge[i],edge[i+1],rim[i+1],rim[i]])
		if i==0: strip.remove_at(3)
		if i==23: strip.remove_at(2)
		DetailInk.fill(self, strip,Color("e1a85f").lerp(Color("fff7d3"),sin(PI*i/24.0)))
	DetailInk.stroke(self, rim,Color("854a34"),2,true)
	DetailInk.stroke(self, edge,PAPER,3,true)
	# 右下往左上，风线跟卷起的纸角共用一个方向。
	for j in 7:
		var path := PackedVector2Array()
		var travel := fposmod(clock*0.71+j*0.37,1.0)
		var origin := Vector2(429,34+j*38)+inward*(travel*365)
		for k in 22:
			var t := k/21.0
			path.append(origin+inward*(165*t)+axis.normalized()*sin(t*6+clock*6+j)*12)
		var alpha := sin(travel*PI)*smoothstep(0,0.08,u)
		DetailInk.stroke(self, path,Color(TEAL,alpha*0.38),7,true)
		DetailInk.stroke(self, path,Color(PAPER,alpha),4,true)
		DetailInk.circle(self, path[-1],4,Color(GOLD,alpha),true,-1,true)

# 纸边沿同一风向起伏。墨层和蜡印保持稳定，便于阅读和按住。
func _living_page(end: float) -> void:
	var r := Rect2(-289,-212,578,end+212)
	var corners := [r.position,Vector2(289,-212),r.end,Vector2(-289,end)]
	var gust := smoothstep(WIND_START,WIND_START+2,breeze) if letter.step()==3 else 0.0
	var edge := PackedVector2Array()
	var uv := PackedVector2Array()
	for side in 4:
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side+1)%4]
		var normal := (b-a).normalized().orthogonal()
		for k in 24:
			var t := k/24.0
			var pt := a.lerp(b,t)
			var wave := (pt.x+pt.y)*0.017+motion.clock*(3.1+gust*2)
			var ripple := sin(t*PI)*(sin(wave)+0.45*sin(2*wave+side))*(5+gust*6)
			edge.append(pt+normal*ripple)
			uv.append((pt-r.position)/STOCK.get_size())
	DetailInk.fill(self, Transform2D(0,Vector2(9,11))*edge,INK)
	DetailInk.fill(self, edge,Color.WHITE,uv,STOCK)
	edge.append(edge[0])
	DetailInk.stroke(self, edge,INK,5,true)
	DetailInk.stroke(self, Transform2D(0,Vector2(0.962,0.946),0,Vector2(0,r.get_center().y*0.054))*edge,Color(RUST,0.53),2,true)
