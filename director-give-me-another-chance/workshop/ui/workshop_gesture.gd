@tool
extends RefCounted
## Distances are display pixels, independent of stage scale. One pointer owns a drag.
const MOUSE_DISTANCE:=3.0
const TOUCH_DISTANCE:=8.0
var origin:=Vector2.ZERO
var threshold:=0.0
var moved:=false

func begin(point:Vector2,touch:bool) -> void:
	origin=point
	threshold=TOUCH_DISTANCE if touch else MOUSE_DISTANCE
	moved=false

func crossed(point:Vector2) -> bool:
	if not moved and origin.distance_squared_to(point)>=threshold*threshold: moved=true
	return moved

static func on_empty_canvas(canvas:GraphEdit,point:Vector2,nodes:Array) -> bool:
	var pos:Vector2=(point+canvas.scroll_offset)/canvas.zoom
	for node in nodes:
		var bounds:=Rect2(node.position_offset,node.size.max(node.get_combined_minimum_size()))
		if bounds.grow(18.0/canvas.zoom).has_point(pos): return false
	return true
