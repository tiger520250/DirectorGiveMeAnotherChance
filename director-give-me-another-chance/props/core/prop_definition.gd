@tool
extends Resource
## 仅保存随游戏发布的配置。每场演出的变化留在节点上。
enum Category { DECORATION, FUNCTIONAL, INTERACTIVE }

@export var kind: String
@export var title: String
@export var category := Category.FUNCTIONAL
@export var size := Vector2(100,100)
@export var artwork: Texture2D:
	set(value):
		artwork = value
		_hit_image = null
@export var painter: Script
@export var instance_script: Script
@export var weight := 2.0
@export_range(1,2) var required_hands := 1
@export var platform := 0.0
@export var fixed := false
@export var can_turn := false
@export var fits_bag := false
@export var closeup_scene: PackedScene
@export var action_label := ""
## 非默认特写以随游戏发行的选项为准，作品只保存选项名，不接受资源路径。
@export var alternatives: Dictionary[String, PackedScene] = {}

func scene_for(game: String) -> PackedScene:
	return closeup_scene if game.is_empty() else alternatives.get(game)

func game_options() -> Dictionary:
	var options := {"":action_label}
	for key in alternatives: options[key] = key
	return options

## 只在剧本要求这个特写时亮相。手持物仍可正常拿放，固定机关不占手。
@export var cue_only := false
## 绘制超出物理范围的部分也可单独命中，例如桌上的灯。
@export var extra_bounds := Rect2()
@export var in_front_of_hand := false

# 同种道具共享只读的透明度采样图，重试和替演副本无需重复读取显存。
var _hit_image: Image

func hit_image() -> Image:
	if artwork and not _hit_image:
		_hit_image = artwork.get_image()
		if _hit_image and _hit_image.is_compressed(): _hit_image.decompress()
	return _hit_image

func decorative() -> bool:
	return category == Category.DECORATION

func portable() -> bool:
	return not fixed and not decorative()

func one_hand() -> bool:
	return portable() and required_hands == 1

func paint(canvas: CanvasItem) -> void:
	if painter:
		painter.paint_prop(canvas)
	elif artwork:
		canvas.draw_texture_rect(artwork, Rect2(-size/2, size), false)
