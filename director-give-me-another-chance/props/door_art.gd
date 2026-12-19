extends RefCounted
const DetailInk = preload("res://actors/ink.gd")
## 铜星门。舞台与特写共用门扇、放射窗及活动铜环；参数 at 是手指抓住的环底。
const INK := Color("161a21")
const GOLD := Color("ffc356")
const GLINT := Color("ffefb9")
const WOOD := Color("20515a")
const SHADE := Color("112e39")
const EDGE := Color("418482")
const BRASS := Color("b76329")

static func panel(c: CanvasItem, r: Rect2, taper: float, fill: Color, rim: Color, width: float) -> void:
	var a := r.position
	var b := r.end
	var outline := PackedVector2Array([a,Vector2(b.x,a.y+taper),b-Vector2(0,taper*0.65),Vector2(a.x,b.y)])
	if fill.a>0: DetailInk.fill(c, outline,fill)
	outline.append(a)
	DetailInk.stroke(c, outline,rim,width,true)

static func leaf(c: CanvasItem, r: Rect2, taper: float, depth: float, detail := false) -> void:
	var a := r.position
	var foot := Vector2(a.x,r.end.y)
	var offset := Vector2(-depth,depth*0.48)
	DetailInk.fill(c, [a,a+offset,foot+offset,foot],SHADE)
	DetailInk.stroke(c, [a,a+offset,foot+offset,foot],INK,6,true)
	c.draw_line(a+offset*0.7,foot+offset*0.7,BRASS,4,true)
	panel(c,r,taper,WOOD,INK,7)
	panel(c,r.grow(-12),taper*0.94,Color.TRANSPARENT,GOLD,3)
	var w := r.size.x
	var h := r.size.y
	var hub := a+Vector2(w*0.5,h*0.35+taper*0.4)
	var radius := minf(w*0.39,h*0.26)
	if detail:
		hub = a+Vector2(w*0.25,170)
		radius = w*0.16
	var fan := PackedVector2Array([hub])
	for j in 41: fan.append(hub+Vector2.RIGHT.rotated(PI+PI*j/40)*radius)
	DetailInk.fill(c, fan,Color("eda23a"))
	for j in 7:
		var ray := Vector2.RIGHT.rotated(PI+PI*j/7)
		if j%2==0: DetailInk.fill(c, [hub,hub+ray*radius,hub+ray.rotated(PI/7)*radius],GLINT)
		c.draw_line(hub,hub+ray*radius,INK,5,true)
	DetailInk.arc(c, hub,radius,PI,TAU,40,INK,11,true)
	DetailInk.arc(c, hub,radius+7,PI,TAU,40,GOLD,3,true)
	DetailInk.circle(c, hub,19,INK,true,-1,true)
	DetailInk.circle(c, hub,12,GOLD,true,-1,true)
	c.draw_line(hub-Vector2(radius+7,0),hub+Vector2(radius+7,0),INK,10,true)
	var box := Rect2(a+Vector2(28,h*0.44),Vector2(w-56,h*0.56-30))
	if detail: box = Rect2(a+Vector2(32,212),Vector2(w*0.38,h-245))
	panel(c,box,taper*0.4,SHADE,INK,5)
	panel(c,box.grow(-10),taper*0.36,Color.TRANSPARENT,EDGE,4)
	for j in 5:
		var x := box.position.x+(j+1)*box.size.x/6
		c.draw_line(Vector2(x,box.position.y+25),Vector2(x,box.end.y-25),Color(EDGE,0.29),3,true)
	for j in 3:
		var pin := Vector2(r.end.x-5,a.y+taper+55+j*(h-110-taper*1.65)*0.5)
		c.draw_line(pin-Vector2(28,0),pin,INK,17,true)
		c.draw_line(pin-Vector2(23,0),pin,GOLD,8,true)

static func knocker(c: CanvasItem, at: Vector2, size: float, lift: float, shine: float) -> void:
	var pivot := at+Vector2(0,-1.65*size)
	var ring := pivot+Vector2(0,(0.79-0.27*lift)*size)
	var plate := PackedVector2Array()
	for i in 16:
		var d := Vector2.UP.rotated(i*PI/8)
		plate.append(pivot+d*size*(1.24 if i%4==0 else (0.83 if i%2==0 else 0.51)))
	DetailInk.fill(c, plate,BRASS)
	plate.append(plate[0])
	DetailInk.stroke(c, plate,INK,size*0.13,true)
	DetailInk.stroke(c, plate,GOLD,size*0.055,true)
	for j in 3:
		var width: float = [0.43,0.31,0.17][j]*size
		var color: Color = [INK,BRASS,GOLD][j]
		DetailInk.arc(c, ring,0.86*size,0,TAU,48,color,width,true)
	DetailInk.arc(c, ring,0.86*size,PI*0.78+shine*0.82,PI*1.13+shine*0.82,14,GLINT,size*0.12,true)
	DetailInk.circle(c, pivot,size*0.42,INK,true,-1,true)
	DetailInk.circle(c, pivot,size*0.31,GOLD,true,-1,true)
	DetailInk.circle(c, pivot+Vector2(-0.06,-0.08)*size,size*0.14,GLINT,true,-1,true)
