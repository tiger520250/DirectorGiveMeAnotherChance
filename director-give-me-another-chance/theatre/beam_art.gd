@tool
extends RefCounted
## 梁底含 6 像素外描边；与身体接触使用同一外沿。
const Palette=preload("res://theatre/print_layer.gd")
const INK=Palette.INK
const GOLD=Palette.GOLD
const RED=Palette.RED
const PAPER=Palette.PAPER
const BORDER:=6.0
const HEIGHT:=178.0

static func paint(canvas:CanvasItem,x:float,width:float,bottom:float,clock:float,amount:=0.0,low:=true) -> void:
	var y:=lerpf(bottom-BORDER,254.0 if low else 228.0,smoothstep(0,1,amount))
	for side in [-1,1]:
		var a:=Vector2(x+side*(width/2-15),y-45)
		canvas.draw_line(Vector2(a.x,-16),a,INK,10,true)
		canvas.draw_line(Vector2(a.x,-16),a,GOLD,3,true)
	var r:=Rect2(x-width/2,y-61,width,61)
	canvas.draw_rect(r.grow(6),INK,true,-1,true)
	canvas.draw_rect(r,RED,true,-1,true)
	var stripes:=maxi(2,roundi(width/39.0)) if low else 2
	var spacing:=(width-37.0)/(stripes-1) if low else 39.0
	for i in stripes:
		var a:=r.position+Vector2(7+spacing*i,55)
		canvas.draw_line(a,a+Vector2(24,-49),PAPER,13,true)
	if low:
		var top:=Vector2(x,y-113)
		canvas.draw_rect(Rect2(top-Vector2(width/2+6,53),Vector2(width+12,108)),INK,true,-1,true)
		canvas.draw_rect(Rect2(top-Vector2(width/2,47),Vector2(width,96)),GOLD,true,-1,true)
		# 侧身匍匐的剪影和向下的活动箭头。
		canvas.draw_circle(top+Vector2(39,-10),15,INK,true,-1,true)
		canvas.draw_line(top-Vector2(34,8),top+Vector2(20,-8),INK,21,true)
		for path in [[-67,24,-44,5,-27,-8,-7,23,-38,24],[14,-9,37,23,67,23]]:
			var pts:=PackedVector2Array()
			for j in range(0,path.size(),2): pts.append(top+Vector2(path[j],path[j+1]))
			canvas.draw_polyline(pts,INK,10,true)
		for side in [-1,1]:
			var arrow:=top+Vector2(side*89,7+sin(clock*4)*5)
			canvas.draw_line(arrow-Vector2(0,32),arrow,RED,7,true)
			canvas.draw_polyline([arrow-Vector2(13,11),arrow+Vector2(0,3),arrow+Vector2(13,-11)],RED,7,true)
		return
