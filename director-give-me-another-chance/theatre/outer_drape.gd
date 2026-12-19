@tool
extends Node2D
## The proscenium stays at 1600 x 900. Only the fabric outside its trim expands.
const FRAME = preload("res://theatre/art/proscenium/frame.png")
const RAIL = preload("res://theatre/art/proscenium/rail.png")
const INK := Color("141720")
var extra := Vector2.ZERO

func fit(margin: Vector2) -> void:
	extra = margin.ceil()
	queue_redraw()

func _draw() -> void:
	if extra.y > 0:
		draw_rect(Rect2(0, -extra.y, 1600, extra.y), Color("911b22"))
		draw_texture_rect_region(FRAME, Rect2(0, -extra.y, 1600, extra.y), Rect2(0, 0, 1600, 5))
		draw_rect(Rect2(0, 900, 1600, extra.y), INK)
	if extra.x <= 0: return
	for side in [1, -1]:
		draw_set_transform(Vector2(0 if side == 1 else 1600, 0), 0, Vector2(side, 1))
		draw_rect(Rect2(-extra.x, -extra.y, extra.x, 900 + 2 * extra.y), INK)
		for i in ceili(extra.x / 80.0):
			var x: float = -80.0 * i
			# Pair mirrored fabric strips so the tie, pleats and hem continue across the join.
			for d in [1, -1]:
				draw_set_transform(Vector2(0 if side == 1 else 1600, 0) + Vector2(side * (x - 40), 0), 0, Vector2(side * d, 1))
				draw_texture_rect_region(FRAME, Rect2(-40, 0, 40, 720), Rect2(0, 0, 40, 720))
				if extra.y > 0:
					draw_texture_rect_region(FRAME, Rect2(-40, -extra.y, 40, extra.y), Rect2(0, 0, 40, 5))
			draw_set_transform(Vector2(0 if side == 1 else 1600, 0), 0, Vector2(side, 1))
			draw_texture_rect_region(RAIL, Rect2(x - 80, 719, 80, 181), Rect2(0, 0, 80, 181))
			draw_texture_rect_region(FRAME, Rect2(x - 80, 719, 80, 42), Rect2(0, 719, 80, 42))
	draw_set_transform(Vector2.ZERO)
