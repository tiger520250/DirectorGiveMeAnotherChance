extends "res://props/core/prop_base.gd"
## 舞台道具以图心为原点。贴图可独立替换，尺寸、承重面与拿法由道具定义配置。
var title := ""
var artwork: Texture2D:
	get: return definition.artwork if definition else null
var size := Vector2(100,100)
var weight := 2.0
var required_hands := 1
## 从图像底部到承重面的高度，0 表示不能踩。
var platform := 0.0
var can_turn := false
var fixed := false
var closeup_scene: PackedScene
signal released
## 抓取点记录在道具局部空间。以各部位的实际控制点为轴旋转。
var grip := preload("res://props/runtime/prop_grip.gd").new()
var grips: Array[int]:
	get: return grip.local_parts
var guest_hand: int:
	get: return grip.guest_part
	set(value): grip.guest_part = value
var shared: bool:
	get: return grip.shared
	set(value): grip.shared = value
var occupied := false
var net_taken := false
var anchor := Transform2D.IDENTITY
var manual_angle := 0.0
var floor_angle := 0.0
var drag_offset := 0.0
var lift_start := 0.0

var velocity := Vector2.ZERO
var resting := true
var sideways := false
# 家具被放在演员脚前时保持前后分层，等双脚离开后再允许踏上。
var foreground := false
var clearing_actor := false
var highlighted := false


func _apply_definition(data: Definition) -> void:
	title = data.title
	size = data.size
	weight = data.weight
	platform = data.platform
	required_hands = data.required_hands
	can_turn = data.can_turn
	fixed = data.fixed
	game = ""
	closeup_scene = data.closeup_scene


func reset() -> void:
	grip.reset()
	detail_cued = false
	occupied = false
	net_taken = false
	position = home
	self_modulate.a = 1.0
	velocity = Vector2.ZERO
	rotation = 0
	resting = true
	sideways = false
	foreground = false
	clearing_actor = false
	z_index = 0
	highlighted = false
	manual_angle = 0
	floor_angle = 0
	queue_redraw()


func bind_guest(actor, hand: int) -> void:
	grip.bind_guest(actor,hand)
	anchor = Transform2D(rotation,position-actor.controls[hand])
	velocity = Vector2.ZERO
	resting = false
	z_index = 2

func in_front_of_hand() -> bool:
	return definition != null and definition.in_front_of_hand

var detail_cued := false
var game := ""

func cue_game(available: bool, choice: String) -> void:
	detail_cued = available
	game = choice if available else ""
	closeup_scene = definition.scene_for(game)
	if fixed and definition.cue_only: visible = available

func action_label() -> String:
	return game if game!="" else definition.action_label


func detail_tag(center: Vector2, time: float) -> Rect2:
	var radius := size.x*0.5+5
	var at := center+Vector2(0,-radius-40-5*sin(time*4))
	if at.y<100: at=center+Vector2(radius+76 if center.x<1200 else -radius-76,0)
	return Rect2(at-Vector2(63,23),Vector2(126,46))

func inspectable() -> bool:
	return closeup_scene != null and (not definition.cue_only or detail_cued) and (fixed or lifted())

func lifted() -> bool:
	return shared or grips.size() >= required_hands


func touches(point: Vector2, radius: float) -> bool:
	# 以透明度裁掉椅腿之间、杯把外侧的空白。
	if distance(point) > radius: return false
	var pixels := definition.hit_image() if definition else null
	if not pixels: return true
	var local := (point - position).rotated(-rotation) + size / 2
	var scale_px := Vector2(pixels.get_size()) / size
	for j in 17:
		var sample := local
		if j > 0: sample += Vector2.RIGHT.rotated(j * PI/4) * radius * (0.5 if j <= 8 else 1.0)
		if sample.x >= 0 and sample.y >= 0 and sample.x < size.x and sample.y < size.y:
			if pixels.get_pixelv(Vector2i(sample * scale_px)).a > 0.25: return true
	return false


func extent() -> Vector2:
	var c := absf(cos(rotation))
	var s := absf(sin(rotation))
	return (size * c + Vector2(size.y, size.x) * s) * 0.5


func top() -> float:
	return position.y + extent().y - platform


func supports(x: float) -> bool:
	return platform > 0 and resting and absf(rotation) < 0.01 and absf(x-position.x) < size.x * 0.45


func distance(point: Vector2) -> float:
	var d := (point - position).rotated(-rotation).abs() - size * 0.5
	return d.max(Vector2.ZERO).length()


func draw_badge(canvas: Node2D, rect: Rect2) -> void:
	if artwork: canvas.draw_texture_rect(artwork,rect,false)


func _draw() -> void:
	if definition and not definition.instance_script:
		definition.paint(self)
	elif artwork:
		draw_texture_rect(artwork, Rect2(-size/2, size), false)
	if highlighted:
		for side in [-1,1]:
			var p := Vector2(side * (size.x/2 + 8), -size.y/2)
			for i in [-1,0,1]:
				var dir := Vector2(side,-1).rotated(i*0.58)
				draw_line(p + dir*5, p + dir*20, Color("ffe194"), 4, true)

