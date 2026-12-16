extends RefCounted
const DetailInk = preload("res://actors/ink.gd")
## Cut-paper lips, same silhouette on the stage button and in the close-up.
const INK := Color("161a21")
const PAPER := Color("fff0bf")

static func draw(c: Node2D, up: float, down: float, active: int) -> void:
	var top := -10.0-78*up
	var low := 12.0+83*down
	var upper := PackedVector2Array([Vector2(-202,0),Vector2(-143,top-21),Vector2(-74,top-67),Vector2(-35,top-69),Vector2(0,top-52),Vector2(44,top-71),Vector2(79,top-62),Vector2(147,top-21),Vector2(202,0)])
	var lower := PackedVector2Array([Vector2(153,low+24),Vector2(89,low+61),Vector2(31,low+74),Vector2(-38,low+72),Vector2(-112,low+51),Vector2(-163,low+21)])
	var outer := upper + lower
	outer.append(outer[0])
	DetailInk.fill(c, outer.slice(0,-1),Color("ac2629"))
	DetailInk.stroke(c, outer,INK,16,true)
	DetailInk.fill(c, upper+PackedVector2Array([Vector2(0,top*0.7)]),Color("ff7143") if active<0 else Color("ef3f2c"))
	DetailInk.fill(c, [Vector2(-195,0),Vector2(193,0),Vector2(111,low+33),Vector2(41,low+56),Vector2(-42,low+57),Vector2(-121,low+35)],Color("ff7048") if active>0 else Color("f34c2f"))
	var opening := PackedVector2Array([Vector2(-197,0),Vector2(-115,top*0.74),Vector2(-54,top),Vector2(0,top+4),Vector2(59,top),Vector2(118,top*0.72),Vector2(197,0),Vector2(110,low*0.66),Vector2(44,low),Vector2(-41,low),Vector2(-109,low*0.7)])
	DetailInk.fill(c, opening,INK)
	var teeth := minf(29,(low-top)*0.42)
	DetailInk.fill(c, [Vector2(-115,top*0.74),Vector2(-54,top),Vector2(0,top+4),Vector2(59,top),Vector2(118,top*0.72),Vector2(88,top*0.74+teeth*0.76),Vector2(0,top+teeth+4),Vector2(-89,top*0.74+teeth*0.76)],PAPER)
	# 舌尖和舌底共享端点。以上下唇总开度控制高度，底边始终低于舌尖。
	var h := clampf((low-top-38)*0.42,0,42)
	if h>0.25:
		var base := low-3.0
		var tongue := PackedVector2Array([Vector2(-85,base-h*0.21),Vector2(-51,base-h*0.8),Vector2(-13,base-h),Vector2(8,base-h*0.7),Vector2(38,base-h*0.93),Vector2(79,base-h*0.2),Vector2(40,base),Vector2(-41,base)])
		DetailInk.fill(c, tongue,Color("dc3851"))
	DetailInk.stroke(c, [Vector2(-120,top-20),Vector2(-74,top-51),Vector2(-47,top-54)],PAPER,8,true)
	DetailInk.stroke(c, [Vector2(27,low+38),Vector2(62,low+32),Vector2(87,low+23)],Color("ffad6e"),8,true)
