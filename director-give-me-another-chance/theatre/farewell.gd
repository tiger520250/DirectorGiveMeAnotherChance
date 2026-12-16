extends Node2D
## 退场独立于演出结算。只有这一段的终点才请求关闭窗口。
const HouseMotion = preload("res://theatre/house_motion.gd")
const Bow = preload("res://theatre/curtain_call.gd")
const SUN := Color("ffbe32")
const CREAM := Color("fff0c7")
const HANG := [Vector2(351,276),Vector2(1076,163),Vector2(1192,258),Vector2(477,174),Vector2(615,217),Vector2(931,152),Vector2(1025,277)]
const FIRST_CLOSE := 0.52
const LAST_CLOSE := 5.25
const END := 6.22
var start_cover := 0.0
var elapsed := 0.0
var lift := 0.0
var light := 1.0
var bow: RefCounted
var scenery := HouseMotion.new()
@onready var stage = get_parent()

func _ready() -> void:
	hide()
	start_cover = stage.get_node("House").cover
	scenery.anchors = HANG
	scenery.pieces.resize(HANG.size())
	stage.sound.cue("curtain")

func _set_stage() -> void:
	if stage.room.exit_cue:
		stage.room.exit_cue.prepare(stage)
		# 布景必须先于两位演员绘制；远端演员通常排在本机演员之前。
		if stage.room.remote:
			stage.move_child(self,stage.room.remote.rig.get_index())
	for node in stage.get_children():
		if node is CanvasItem and node not in [self,stage.body,stage.get_node("House")]: node.hide()
	stage.props.reset(true)
	stage.props.hide()
	stage.partner.reset(false)
	stage._scroll_to(0)
	stage.body.terrain = Callable()
	stage.body.foot_barrier = Callable()
	stage.body.modulate = Color.WHITE
	stage.body.reset_pose(800)
	stage.body.set_physics_process(false)
	stage.body.rig.expression.corners.fill(Vector2(0,-0.48))
	if stage.room.exit_cue:
		stage.say("房主结束了本次同台。两位，向观众谢幕！",6.0)
		stage.hud.show()
	else: stage.say("",0)
	stage.show_run = stage.Run.new(stage)
	stage.menu = false
	bow = Bow.new(stage,true)
	show()

func advance(dt: float) -> void:
	# 卡顿时保留合拢画面，避免越过换景或最后一次落幕。
	dt = minf(dt,0.12)
	var prev := elapsed
	elapsed += dt
	stage.time += dt
	if not bow and elapsed>=FIRST_CLOSE: _set_stage()
	var t := elapsed-FIRST_CLOSE
	if bow:
		if stage.room.exit_cue:
			stage.reveal.advance(dt)
			stage.hud.queue_redraw()
		bow.advance(stage,maxf(0,t-0.36)-maxf(0,t-dt-0.36))
		var eyes := smoothstep(1.05,1.68,t)*(1.0-smoothstep(2.34,2.85,t))
		stage.body.rig.expression.upper.fill(0.1+0.8*eyes)
		stage.body.rig.expression.changed.emit()
		if prev<2.01 and elapsed>=2.01:
			stage.show_run.reception.event("curtain")
			stage.sound.cue("clap",0.95,-1.0)
		lift = maxf(0,t-2.35)
		light = 1.0-smoothstep(2.93,4.88,t)
		stage.body.modulate = Color.WHITE.lerp(Color("16121d"),1-light)
		stage.get_node("House/FrontRow").modulate = Color.WHITE.lerp(Color("666079"),1-light)
		queue_redraw()
	if prev<LAST_CLOSE and elapsed>=LAST_CLOSE: stage.sound.cue("curtain",0.87)
	var closing := elapsed<FIRST_CLOSE or elapsed>=LAST_CLOSE
	var amount := lerpf(start_cover,1.0,smoothstep(0.0,0.48,elapsed)) if not bow else 1.0-smoothstep(0.14,0.77,t)
	if elapsed>=LAST_CLOSE: amount = smoothstep(LAST_CLOSE,LAST_CLOSE+0.68,elapsed)
	stage.get_node("House").pull(amount,closing)
	stage.hud.self_modulate.a = 1.0-smoothstep(0,0.38,amount)
	# 闭幕后留几帧给音频线程回收音乐与掌声。
	if prev<5.98 and elapsed>=5.98 and not stage.room.exit_cue:
		stage.sound.stop()
		for channel in stage.sound.get_children(): channel.stop()
	if elapsed>=END and not stage.room.exit_cue: get_tree().quit()

func _star(c, at, size, color, angle):
	stage.marquee._star(c,at,size,color,angle)

func _draw() -> void:
	var glow := smoothstep(0.0,0.79,elapsed-FIRST_CLOSE)*light
	draw_rect(Rect2(0,0,1600,740),Color("080e19"),true,-1,true)
	draw_texture(stage.get_node("MenuSky").texture,Vector2.ZERO,Color(1,1,1,light*0.78))
	for i in HANG.size():
		var rest: Vector2 = HANG[i]
		var up := smoothstep(0.12*i,0.96+0.12*i,lift)
		var turn := (0.055+0.14*sin(up*PI))*sin(elapsed*2.4+i)
		scenery.pieces[i] = Vector2(rest.x,0)+Vector2(0,rest.y).rotated(turn)
	scenery.decorations(self,stage.time,lift)
	draw_texture(HouseMotion.BOARDS,Vector2(0,616),Color.WHITE.lerp(Color("151625"),1-light))
	for j in 7:
		var width := (280.0-j*27)*glow
		if width<1: continue
		draw_colored_polygon([Vector2(740,0),Vector2(860,0),Vector2(800+width,677),Vector2(800-width,677)],Color(CREAM,0.055*glow))
	draw_set_transform(Vector2(800,675),0,Vector2(1,0.14))
	draw_circle(Vector2.ZERO,292*glow,Color(CREAM,0.86*glow),true,-1,true)
	draw_set_transform(Vector2.ZERO)
	for i in 45:
		var y := fposmod(i*121-elapsed*(20+i%11),610.0)
		var x := 800+(0.5-fmod(i*0.617,1.0))*(120+y*0.56)*glow
		draw_circle(Vector2(x,y+49),1.5+i%3,Color(CREAM,glow*(0.55+0.43*sin(i+elapsed*3))),true,-1,true)
