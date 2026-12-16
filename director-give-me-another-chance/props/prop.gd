extends Node2D
## 舞台道具以图心为原点。贴图可独立替换，尺寸、承重面与拿法由场景配置。
@export var title := ""
@export var artwork: Texture2D:
	set(value):
		artwork = value
		_pixels = value.get_image() if value else null
		if _pixels and _pixels.is_compressed(): _pixels.decompress()
		queue_redraw()
@export var size := Vector2(100,100)
@export var weight := 2.0
@export_range(1,2) var required_hands := 1
## 从图像底部到承重面的高度，0 表示不能踩。
@export var platform := 0.0
@export var can_turn := false
@export var fixed := false
@export var closeup_scene: PackedScene
signal released
## 抓取点记录在道具局部空间。以各部位的实际控制点为轴旋转。
var grips: Array[int] = []
# 搭档的手和玩家的部位编号属于不同的控制器。
var guest_hand := -1
var occupied := false
var net_taken := false
var shared := false
var anchor := Transform2D.IDENTITY
var manual_angle := 0.0
var floor_angle := 0.0
var drag_offset := 0.0
var lift_start := 0.0
var _pixels: Image

var home: Vector2
var velocity := Vector2.ZERO
var resting := true
var sideways := false
# 家具被放在演员脚前时保持前后分层，等双脚离开后再允许踏上。
var foreground := false
var clearing_actor := false
var highlighted := false


func _ready() -> void:
	home = position


func reset() -> void:
	guest_hand = -1
	occupied = false
	net_taken = false
	shared = false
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
	grips.clear()
	manual_angle = 0
	floor_angle = 0
	queue_redraw()


func lifted() -> bool:
	return shared or grips.size() >= required_hands


func touches(point: Vector2, radius: float) -> bool:
	# 以透明度裁掉椅腿之间、杯把外侧的空白。
	if distance(point) > radius: return false
	if not _pixels: return true
	var local := (point - position).rotated(-rotation) + size / 2
	var scale_px := Vector2(_pixels.get_size()) / size
	for j in 17:
		var sample := local
		if j > 0: sample += Vector2.RIGHT.rotated(j * PI/4) * radius * (0.5 if j <= 8 else 1.0)
		if sample.x >= 0 and sample.y >= 0 and sample.x < size.x and sample.y < size.y:
			if _pixels.get_pixelv(Vector2i(sample * scale_px)).a > 0.25: return true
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
	if artwork: canvas.draw_texture_rect(artwork, rect, false)


func _draw() -> void:
	if artwork:
		draw_texture_rect(artwork, Rect2(-size/2, size), false)
	if highlighted:
		for side in [-1,1]:
			var p := Vector2(side * (size.x/2 + 8), -size.y/2)
			for i in [-1,0,1]:
				var dir := Vector2(side,-1).rotated(i*0.58)
				draw_line(p + dir*5, p + dir*20, Color("ffe194"), 4, true)

