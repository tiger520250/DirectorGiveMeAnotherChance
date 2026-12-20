@tool
extends RefCounted
## 仅编辑时根据真实承重面计算随动，不给剧本添加父子绑定。
const Opening=preload("res://workshop/core/opening.gd")


static func loose(item:Dictionary) -> bool:
	return item.get("bag","")=="" and Opening.grips(item).is_empty()

static func on_top(base:Dictionary,item:Dictionary) -> bool:
	if Opening.Registry.lookup(base.kind).platform<=0 or Opening.Registry.lookup(item.kind).decorative() or not loose(item) or not loose(base): return false
	var dim:Vector2=Opening.Registry.lookup(base.kind).size
	var top:float=base.y+dim.y/2-Opening.Registry.lookup(base.kind).platform
	return absf(item.x-base.x)<dim.x/2 and absf(item.y+Opening.Registry.lookup(item.kind).size.y/2-top)<=1.0

static func stack(stage:Dictionary,base:Dictionary) -> Array:
	var group:=[base]
	var index:=0
	while index<group.size():
		var row:Dictionary=group[index]
		if Opening.Registry.lookup(row.kind).platform>0:
			for other in stage.props:
				if on_top(row,other) and not group.has(other): group.append(other)
		index+=1
	return group

static func constrain(group:Array,pos:Vector2,span:float) -> Vector2:
	var base:Dictionary=group[0]
	var start:=Vector2(base.x,base.y)
	var box:=Rect2(start,Vector2.ZERO)
	for item in group:
		var size:Vector2=Opening.Registry.lookup(item.kind).size
		box=box.merge(Rect2(Vector2(item.x,item.y)-size/2,size))
	return pos.clamp(start-box.position,Vector2(span,688)+start-box.end)

static func table_slot(stage:Dictionary,item:Dictionary,at:Vector2) -> Vector2:
	var half:Vector2=Opening.Registry.lookup(item.kind).size*0.5
	var tables: Array = stage.props.filter(func(other):
		var data := Opening.Registry.lookup(other.kind)
		return data.fixed and data.platform > 0 and other.y+data.size.y/2-data.platform >= half.y*2)
	tables.sort_custom(func(a,b):return absf(at.x-a.x)<absf(at.x-b.x))
	for table in tables:
		var data := Opening.Registry.lookup(table.kind)
		var taken:Array=stage.props.filter(func(row):return row.id!=item.id and on_top(table,row))
		var step := minf(66.0, data.size.x/2-half.x)
		if step < 0: continue
		for dx in [-step,0,step]:
			var spot:=Vector2(table.x+dx,table.y+data.size.y/2-data.platform-half.y)
			if not taken.any(func(row):return absf(row.x-spot.x)<half.x+Opening.Registry.lookup(row.kind).size.x/2): return spot
	return Vector2.INF

# 仅点击添加时选一个不遮挡现有物件的位置。手动拖放不经过这里。
static func vacant_x(stage:Dictionary,offset:float,dim:Vector2,margin:float) -> float:
	var best:=INF
	var result:=offset+752
	var occupied:Array[Rect2]=[]
	for actor in stage.actors: occupied.append(Rect2(actor.x-135,200,270,488))
	for other in stage.props:
		if not loose(other) or Opening.Registry.lookup(other.kind).decorative(): continue
		var extent:Vector2=Opening.Registry.lookup(other.kind).size
		occupied.append(Rect2(Vector2(other.x,other.y)-extent/2,extent))
	for kind in ["doors","gates"]:
		for row in stage.get(kind,[]): occupied.append(Rect2(row.x-55,200,110,488))
	for i in 39:
		var x:float=offset+752+ceilf(i/2.0)*(1 if i%2 else -1)*36
		if x<offset+margin or x>offset+1504-margin: continue
		var rect:=Rect2(Vector2(x-dim.x/2,688-dim.y),dim).grow(18)
		var overlap:=0.0
		for box in occupied: overlap+=rect.intersection(box).get_area()
		if overlap<best:
			best=overlap
			result=x
		if best==0: break
	return result
