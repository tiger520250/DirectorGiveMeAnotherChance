@tool
extends Node2D
## Ordinary painted flats, behind the hanging ornaments and stage lights.
## Geometry is cached by CanvasItem. Moving the camera only moves this node.
const Span=preload("res://workshop/core/stage_span.gd")
const LEVELS:={"-2":"地下二层","-1":"地下一层","0":"地面","1":"楼上 · 一层","2":"楼上 · 二层","3":"楼上 · 三层"}
const CHOICES:={"stage":"原舞台","town":"沿街屋顶","hall":"拱窗厅","pines":"月下松林",
	"moon_bell":"升降金铃","moon_pump":"水房红阀","moon_cat":"屋顶猫匠","moon_lit":"纸月剧场"}
var panels:Array=[]

static func problem(layout:Dictionary) -> String:
	if not layout.has("scenery"): return ""
	var items=layout.scenery
	if not items is Array or items.size()!=int(layout.get("pages",1)): return "布景数量和舞台屏数不一致"
	for i in items.size():
		if not items[i] is String or not CHOICES.has(items[i]): return "第 %d 屏的布景不可用"%(i+1)
	return ""

static func resize_plan(layout:Dictionary,pages:int) -> void:
	var items:Array=layout.get("scenery",[])
	items.resize(mini(items.size(),pages))
	while items.size()<pages: items.append("stage")
	if items.all(func(k):return k=="stage"): layout.erase("scenery")
	else: layout.scenery=items

static func set_flat(layout:Dictionary,index:int,key:String) -> void:
	var items:Array=layout.get("scenery",[])
	while items.size()<int(layout.get("pages",1)): items.append("stage")
	items[index]=key
	if items.all(func(k):return k=="stage"): layout.erase("scenery")
	else: layout.scenery=items


# Empty entries follow the act. An explicit "stage" removes the painted flat.
static func scene_problem(scene:Dictionary,pages:int) -> String:
	if scene.has("flats"):
		if not scene.flats is Array or scene.flats.size()!=pages: return "换景数量应与舞台屏数相同"
		for key in scene.flats:
			if not key is String or (key!="" and not CHOICES.has(key)): return "换景使用了未知布景"
	var level=scene.get("level",0)
	if not (level is int or level is float) or not is_finite(level) or level < -2 or level > 3 or level!=floor(level): return "布景楼层应是地下二层至楼上三层之间的整数"
	var seconds=scene.get("fly_seconds",1.2)
	if not (seconds is float or seconds is int) or not is_finite(seconds) or seconds<0 or seconds>10: return "换景时长应在 0 到 10 秒之间"
	return ""

static func resize_scene(scene:Dictionary,pages:int) -> void:
	var keys:Array=scene.get("flats",[])
	keys.resize(mini(pages,keys.size()))
	while keys.size()<pages: keys.append("")
	if keys.all(func(key):return key==""): scene.erase("flats")
	else: scene.flats=keys

static func resolve(layout:Dictionary,scene:Dictionary) -> Array:
	var result:Array=layout.get("scenery",[]).duplicate()
	if scene.has("flats"):
		while result.size()<scene.flats.size(): result.append("stage")
		for i in scene.flats.size():
			if scene.flats[i]!="": result[i]=scene.flats[i]
	return [] if result.all(func(k):return k=="stage") else result

var level:=0
var level_direction:=0
var _wheel:Sprite2D
var _wheel_visible:=false

func _restore_wheel() -> void:
	if is_instance_valid(_wheel): _wheel.visible=_wheel_visible
	_wheel=null

func _exit_tree() -> void:
	_restore_wheel()

var scene_key:=""
var target:Array=[]
var duration:=0.0
var progress:=1.0
var offsets:Array[float]=[]
var start_offsets:Array[float]=[]
var previous:Array=[]

func select_scene(layout:Dictionary,scene:Dictionary,immediate:=false) -> void:
	scene_key=scene.get("id","")
	var desired:=resolve(layout,scene)
	var next_level:=int(scene.get("level",0))
	if not immediate and desired==target and next_level==level: return
	level_direction=signi(next_level-level)
	level=next_level
	target=desired
	# Large central cutouts need the space normally occupied by the gold wheel.
	_restore_wheel()
	if desired.any(func(k):return k in ["moon_bell","moon_pump","moon_cat","moon_lit"]):
		_wheel=get_parent().get_node_or_null("Sun") as Sprite2D
		if _wheel:
			_wheel_visible=_wheel.visible
			_wheel.hide()
	duration=0.0 if immediate else float(scene.get("fly_seconds",1.2))
	if duration<=0.0:
		_settle()
		return
	previous=panels.duplicate()
	var count:=int(layout.get("pages",1))
	while previous.size()<count: previous.append("stage")
	while offsets.size()<count: offsets.append(0.0)
	start_offsets=offsets.duplicate()
	panels=previous.duplicate()
	progress=0.0
	get_parent().get_node("Wings").hide()
	show()
	advance_fly(0.0)

func _settle() -> void:
	panels=target.duplicate()
	offsets.clear()
	previous.clear()
	start_offsets.clear()
	progress=1.0
	visible=not panels.is_empty()
	get_parent().get_node("Wings").visible=not visible
	queue_redraw()

func advance_fly(delta:float) -> void:
	if progress>=1.0: return
	progress=minf(1.0,progress+delta/duration)
	if progress>=1.0:
		_settle()
		return
	for i in previous.size():
		var old:String=previous[i]
		var next:String=target[i] if i<target.size() else "stage"
		if level_direction!=0:
			# On ascent the old set travels down; the upper one enters from above.
			var travel:=level_direction*670.0
			var mid:=0.0 if old=="stage" else (1.0 if next=="stage" else 0.5)
			if progress<mid:
				offsets[i]=lerpf(start_offsets[i],travel,smoothstep(0.0,mid,progress))
			else:
				panels[i]=next
				offsets[i]=lerpf(-travel,0.0,smoothstep(mid,1.0,progress))
			continue
		if old==next:
			offsets[i]=lerpf(start_offsets[i],0.0,smoothstep(0,1,progress))
			continue
		var split:=0.0 if old=="stage" else (1.0 if next=="stage" else 0.5)
		if progress<split:
			offsets[i]=lerpf(start_offsets[i],-670.0,smoothstep(0,split,progress))
		else:
			panels[i]=next
			offsets[i]=lerpf(-670.0,0.0,smoothstep(split,1,progress))
	queue_redraw()

func install(stage,layout:Dictionary,scene:Dictionary={}) -> void:
	if not is_inside_tree():
		name="WorkshopScenery"
		stage.add_child(self)
		stage.move_child(self,stage.get_node("Flies").get_index())
	position.x=-stage.scroll
	select_scene(layout,scene,true)

func _draw() -> void:
	paint(self,panels,offsets)

static func rect(c:CanvasItem,x:float,y:float,w:float,h:float,ink:String) -> void:
	c.draw_rect(Rect2(x,y,w,h),Color(ink))

static func cut(c:CanvasItem,points:Array,ink:String) -> void:
	c.draw_colored_polygon(PackedVector2Array(points),Color(ink))

static func paint(c:CanvasItem,items:Array,shifts:Array=[]) -> void:
	for i in items.size():
		if not shifts.is_empty(): c.draw_set_transform(Vector2(0,shifts[i]))
		var x:=i*Span.PAGE
		match items[i]:
			"town": _town(c,x)
			"hall": _hall(c,x)
			"pines": _pines(c,x)
			"moon_bell":
				_hall(c,x)
				_bell(c,x+Span.PAGE/2)
			"moon_pump": _waterworks(c,x+Span.PAGE/2)
			"moon_cat":
				_town(c,x)
				_cat(c,x+Span.PAGE/2-354)
			"moon_lit":
				_pines(c,x)
				_moon(c,x+Span.PAGE/2+258)
	for i in range(1,items.size()):
		if items[i-1]==items[i]: continue
		if not shifts.is_empty():
			var edge:int=i-1 if items[i-1]=="hall" or items[i]=="stage" else i
			c.draw_set_transform(Vector2(0,shifts[edge]))
		var x:=i*Span.PAGE
		if items[i-1]=="hall" or items[i]=="hall":
			_column(c,x)
		else:
			_pine(c,x-12,648,255,"212039")
			_pine(c,x+38,648,167,"19192f")

static func _town(c:CanvasItem,x:float) -> void:
	for row in 2:
		var w:=Span.PAGE/(16-row*8)
		for i in (16-row*8):
			var l:=x+i*w
			var y:=350.0+row*122+(i*47+row*35)%96
			var shade:String=["433653","514059","413651"][i%3] if row==0 else ["29253f","322944","28263d"][i%3]
			rect(c,l,y,w+0.4,652-y,shade)
			rect(c,l+w*0.69,y-62,15,65,shade)
			cut(c,[Vector2(l,y+1),Vector2(l+w*0.46,y-62),Vector2(l+w,y+1)],shade)
			c.draw_line(Vector2(l,y),Vector2(l+w*0.46,y-62),Color("bc8b6c93"),3,true)
			for j in 3:
				for r in 2:
					if (i+3*j+r*2)%5==0: continue
					var a:=l+w*(j+0.45)/3.5
					var b:=y+18+r*41
					rect(c,a,b,13,24,"e7ac6c99" if (i+j+r)%3==1 else "17182885")
					rect(c,a,b+9,13,3,shade)

static func _pine(c:CanvasItem,x:float,y:float,h:float,ink:String) -> void:
	rect(c,x-5,y-h*0.52,10,h*0.52,ink)
	for j in 3:
		var half:=h*(0.135+0.041*j)
		var top:=y-h*(1.0-j*0.205)
		cut(c,[Vector2(x,top),Vector2(x+half,top+0.46*h),Vector2(x-half,top+0.46*h)],ink)

static func _pines(c:CanvasItem,x:float) -> void:
	for r in 3:
		var ink:String=["36415a","233448","182736"][r]
		var y:=480.0+60*r
		rect(c,x,y,Span.PAGE,652-y,ink)
		for i in 16:
			var h:=112.0+(i*103+53*r)%183
			if i in [0,15]: h=166
			_pine(c,x+47+i*94,y+10,h,ink)
	for j in 26:
		var point:=Vector2(x+28+(j*283)%1440,394+(j*41)%206)
		c.draw_circle(point,7,Color("ffbc5716"))
		c.draw_circle(point,2,Color("ffc975aa"))

static func _column(c:CanvasItem,x:float) -> void:
	rect(c,x-23,0,46,652,"311e32")
	rect(c,x-15,0,30,638,"6c393d")
	rect(c,x-11,0,4,638,"bf8552")
	for y in [114,566,623]:
		rect(c,x-31,y,62,24,"352034")
		rect(c,x-30,y+3,60,5,"c18c56")

static func _hall(c:CanvasItem,x:float) -> void:
	rect(c,x,0,Span.PAGE,652,"512f40")
	for j in 4:
		var center:=Vector2(x+188+j*376,298)
		for r in [161,155,148]:
			var ink:String={161:"2a2036",155:"b47a51",148:"232b48"}[r]
			c.draw_circle(center,r,Color(ink),true,-1,true)
			rect(c,center.x-r,298,2*r,234,ink)
		for d in [-1,0,1]:
			rect(c,center.x+d*72-4,158+abs(d)*21,8,370-abs(d)*21,"372237")
		rect(c,center.x-150,292,300,11,"372237")
		rect(c,center.x-150,411,300,9,"372237")
		rect(c,center.x-165,528,330,16,"2b1b2d")
		rect(c,center.x-165,528,330,4,"c28b5a")
		if j>0: _column(c,x+j*376)
	rect(c,x,574,Span.PAGE,78,"302037")
	rect(c,x,574,Span.PAGE,5,"9b6447")

# Each hanging flat shares the stage's camera and fly system. The bell and
# valve align with hand zones at page centre; the tread spans the floor.
static func _bell(c:CanvasItem,x:float) -> void:
	for side in [-1,1]:
		rect(c,x+side*137-5,0,10,646,"261f35")
		rect(c,x+side*137-3,0,3,646,"d29956")
		for y in [112,322,589]:
			rect(c,x+side*137-12,y,24,9,"d49a54")
	rect(c,x-5,0,10,182,"e1b268")
	c.draw_circle(Vector2(x,143),21,Color("ffe394"),false,9,true)
	c.draw_circle(Vector2(x,264),19,Color("de6333"))
	for i in 3:
		var r:=70-i*6
		var ink:=Color(["321d32","f4af42","ffd676"][i])
		c.draw_circle(Vector2(x,209),r,ink,true,-1,true)
		cut(c,[Vector2(x-r,205),Vector2(x+r,205),Vector2(x+r+17,253),Vector2(x-r-17,253)],ink.to_html(false))
	rect(c,x-86,247,172,12,"9e452c")
	rect(c,x-84,246,168,5,"fff1aa")
	c.draw_arc(Vector2(x,208),45,3.4,4.45,14,Color("fff5bf"),10,true)
	for side in [-1,1]:
		for j in 2: c.draw_line(Vector2(x+side*88,180+j*26),Vector2(x+side*111,164+j*41),Color("ffdd85"),6,true)

static func _waterworks(c:CanvasItem,x:float) -> void:
	rect(c,x-752,0,1504,652,"18313d")
	for j in 8:
		var left:=x-752+j*188
		rect(c,left,0,5,645,"102331")
		for y in [167,352,583]: c.draw_circle(Vector2(left+17,y),5,Color("526668"))
	for y in [240,553]:
		for i in 3: rect(c,x-752,y-43+i*6,1504,86-12*i,["101e2d","997049","704431"][i])
		rect(c,x-752,y-28,1504,8,"dd9855")
		for j in 5:
			var k:=x-610+305*j
			rect(c,k-18,y-50,36,100,"372332")
			rect(c,k-11,y-48,10,96,"c38a54")
	var hub:=Vector2(x,553)
	c.draw_circle(hub,94,Color("122436"))
	c.draw_circle(hub,78,Color("fa5634"),false,20,true)
	c.draw_circle(hub,86,Color("ffb665"),false,4,true)
	for i in 6: c.draw_line(hub,hub+Vector2.from_angle(i*TAU/6)*74,Color("ea462e"),13,true)
	c.draw_circle(hub,23,Color("ffcb65"))
	for side in [-1,1]:
		var dx:float=x+side*147
		cut(c,[Vector2(dx-26,548),Vector2(dx+26,548),Vector2(dx,581)],"ffdb72")
	rect(c,x-185,592,370,60,"302437")
	for j in 9:
		var k:=x-182+40*j
		cut(c,[Vector2(k,618),Vector2(k+16,594),Vector2(k+40,594),Vector2(k+24,618)],"ffce54")

static func _cat(c:CanvasItem,x:float) -> void:
	var ink:=Color("141525")
	var gold:=Color("ffdc79")
	rect(c,x-185,410,370,32,"24192d")
	rect(c,x-185,410,370,6,"ebb65f")
	c.draw_arc(Vector2(x+63,338),64,-1.9,1.8,35,ink,26,true)
	c.draw_circle(Vector2(x,344),72,ink)
	for side in [-1,1]:
		var ear:=Vector2(x+side*75,125)
		cut(c,[ear,Vector2(x+side*87,239),Vector2(x,210)],"141525")
		cut(c,[ear+Vector2(-side*8,22),Vector2(x+side*67,211),Vector2(x+side*36,191)],"da654b")
	c.draw_circle(Vector2(x,240),89,ink,true,-1,true)
	for side in [-1,1]:
		var eye:=Vector2(x+side*36,229)
		c.draw_circle(eye,21,gold)
		c.draw_circle(eye+Vector2(-5,1),12,ink)
		c.draw_circle(eye+Vector2(-7,-5),4,Color.WHITE)
		for j in 3: c.draw_line(Vector2(x+side*51,265+j*6),Vector2(x+side*119,250+j*18),gold,3,true)
		c.draw_arc(Vector2(x+side*10,269),10,0,PI,16,gold,3,true)
		c.draw_circle(Vector2(x+side*32,396),17,Color("f5daab"))
	cut(c,[Vector2(x-10,258),Vector2(x+10,258),Vector2(x,269)],"ff957b")
	rect(c,x-57,309,114,17,"dd442e")
	c.draw_circle(Vector2(x,334),16,gold)
	c.draw_line(Vector2(x,333),Vector2(x,350),ink,3,true)

static func _moon(c:CanvasItem,x:float) -> void:
	var center:=Vector2(x,230)
	for side in [-1,1]: rect(c,x+side*72,0,4,130,"c2844d")
	for i in 24:
		var ray:=Vector2.from_angle(i*TAU/24)
		c.draw_line(center+ray*146,center+ray*(172 if i%2 else 190),Color("f4bd58"),5,true)
	for i in 4: c.draw_circle(center,[139,133,124,119][i],Color(["462136","ed9840","93452a","ffe295"][i]),true,-1,true)
	for side in [-1,1]: c.draw_arc(center+Vector2(side*47,-9),18,PI,TAU,20,Color("854134"),6,true)
	c.draw_arc(center+Vector2(0,15),40,0.35,PI-0.35,30,Color("854134"),6,true)
