@tool
extends RefCounted
## 仅编辑时根据真实承重面计算随动，不给剧本添加父子绑定。
const Opening=preload("res://workshop/core/opening.gd")
const HEIGHT={"Desk":186,"Chair":135,"Crate":156}

static func loose(item:Dictionary) -> bool:
	return item.get("bag","")=="" and Opening.grips(item).is_empty()

static func on_top(base:Dictionary,item:Dictionary) -> bool:
	if not HEIGHT.has(base.kind) or not loose(item) or not loose(base): return false
	var dim:Vector2=Opening.SIZES[base.kind]
	var top:float=base.y+dim.y/2-HEIGHT[base.kind]
	return absf(item.x-base.x)<dim.x/2 and absf(item.y+Opening.SIZES[item.kind].y/2-top)<=1.0

static func stack(stage:Dictionary,base:Dictionary) -> Array:
	var group:=[base]
	var index:=0
	while index<group.size():
		var row:Dictionary=group[index]
		if HEIGHT.has(row.kind):
			for other in stage.props:
				if on_top(row,other) and not group.has(other): group.append(other)
		index+=1
	return group

static func constrain(group:Array,pos:Vector2,span:float) -> Vector2:
	var base:Dictionary=group[0]
	var start:=Vector2(base.x,base.y)
	var box:=Rect2(start,Vector2.ZERO)
	for item in group:
		var size:Vector2=Opening.SIZES[item.kind]
		box=box.merge(Rect2(Vector2(item.x,item.y)-size/2,size))
	return pos.clamp(start-box.position,Vector2(span,688)+start-box.end)

static func table_slot(stage:Dictionary,item:Dictionary,at:Vector2) -> Vector2:
	var half:Vector2=Opening.SIZES[item.kind]*0.5
	var tables:Array=stage.props.filter(func(other):return other.kind=="Desk" and other.y>=93+half.y*2)
	tables.sort_custom(func(a,b):return absf(at.x-a.x)<absf(at.x-b.x))
	for table in tables:
		var taken:Array=stage.props.filter(func(row):return row.id!=item.id and on_top(table,row))
		for dx in [-66,0,66]:
			var spot:=Vector2(table.x+dx,table.y-93-half.y)
			if not taken.any(func(row):return absf(row.x-spot.x)<half.x+Opening.SIZES[row.kind].x/2): return spot
	return Vector2.INF

# 仅点击添加时选一个不遮挡现有物件的位置。手动拖放不经过这里。
static func vacant_x(stage:Dictionary,offset:float,dim:Vector2,margin:float) -> float:
	var best:=INF
	var result:=offset+752
	var occupied:Array[Rect2]=[]
	for actor in stage.actors: occupied.append(Rect2(actor.x-135,200,270,488))
	for other in stage.props:
		if not loose(other): continue
		var extent:Vector2=Opening.SIZES[other.kind]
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
