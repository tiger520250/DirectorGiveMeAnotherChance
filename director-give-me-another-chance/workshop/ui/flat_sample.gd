@tool
extends Control
## 缩略景片直接用演出布景的绘制函数，固定裁切舞台有效高度。
const Scenery=preload("res://workshop/core/scenery.gd")
const Motion=preload("res://theatre/house_motion.gd")
var flat_id:String

func _init(key:String) -> void:
	flat_id=key
	mouse_filter=MOUSE_FILTER_IGNORE
	clip_contents=true

func _draw() -> void:
	if size.x<2 or size.y<2: return
	var scale_at:=maxf(size.x/1504.0,size.y/688.0)
	draw_set_transform(Vector2((size.x-1504*scale_at)/2,size.y-688*scale_at),0,Vector2.ONE*scale_at)
	draw_texture(Motion.NIGHT,Vector2(-48,0))
	Scenery.paint(self,[flat_id])
	if flat_id=="stage":
		draw_texture(Motion.MOON,Motion.HANG[2]-Vector2(192,144))
		draw_texture(Motion.WHEEL,preload("res://workshop/ui/stage_apron.gd").CENTER-Vector2(392,344))
		draw_texture(Motion.BOARDS,Vector2(-48,616))

static func decorate(b:Button,key:String) -> void:
	var card:=new(key)
	b.add_child(card)
	card.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	card.offset_left=4
	card.offset_top=4
	card.offset_right=-4
	card.offset_bottom=-29
	b.add_theme_font_size_override("font_size",15)
	for state in ["normal","hover","pressed","hover_pressed"]:
		var paper:=b.get_theme_stylebox(state)
		paper.content_margin_top=46
		paper.content_margin_left=1
		paper.content_margin_right=1
		paper.content_margin_bottom=8
