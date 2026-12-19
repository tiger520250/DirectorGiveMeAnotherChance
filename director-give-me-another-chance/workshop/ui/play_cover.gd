@tool
extends Control
## 便携封面只保存图案名。三套印色共用戏票边框。
var motif: String
func _init(id: String = "moon") -> void:
	motif=id
	custom_minimum_size=Vector2(54,72)
	size_flags_vertical=Control.SIZE_SHRINK_CENTER
	mouse_filter=Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var ink:Color={"moon":Color("274664"),"rose":Color("843744"),"star":Color("26615e")}.get(motif,Color("274664"))
	var gold:=Color("f2cb89")
	draw_rect(Rect2(Vector2.ZERO,size),ink)
	draw_rect(Rect2(Vector2(4,4),size-Vector2(8,8)),gold,false,1.0,true)
	var c:=size/2
	for side in [-1,1]:
		draw_line(c+Vector2(-10,side*24),c+Vector2(10,side*24),gold,1,true)
	match motif:
		"rose":
			for i in 6: draw_circle(c+Vector2.from_angle(TAU*i/6)*9,6,gold,true,-1,true)
			draw_circle(c,5,ink,true,-1,true)
			draw_circle(c,3,gold,true,-1,true)
		"star":
			var points:=PackedVector2Array()
			for i in 10: points.append(c+Vector2.UP.rotated(TAU*i/10)*(16 if i%2==0 else 7))
			draw_colored_polygon(points,gold)
			points.append(points[0])
			draw_polyline(points,gold,1,true)
		_:
			draw_circle(c,15,gold,true,-1,true)
			draw_circle(c+Vector2(6,-5),12,ink,true,-1,true)
			draw_circle(c+Vector2(9,-8),2,gold,true,-1,true)
