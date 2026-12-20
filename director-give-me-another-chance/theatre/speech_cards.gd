extends RefCounted
## Stage dialogue is visual only. It never enters the script's voice matcher.
const INK:=Color("191921")
const PAPER:=Color("fff0c9")
var messages:Dictionary={}

static func valid(text:String) -> bool:
	if text.is_empty() or text.length()>3 or text!=text.strip_edges(): return false
	for i in text.length():
		if text.unicode_at(i)<32: return false
	return true

func put(actor:Node2D,text:String,now:float) -> void:
	if not is_instance_valid(actor) or text.is_empty(): return
	messages[actor.get_instance_id()]={"actor":actor,"words":text.left(80),"at":now}

func draw(hud,buttons:Dictionary) -> void:
	if messages.is_empty(): return
	var visible:Array[Dictionary]=[]
	for id in messages.keys():
		var entry:Dictionary=messages[id]
		var age:float=hud.theatre.time-entry.at
		if not is_instance_valid(entry.actor) or age>clampf(2.7+entry.words.length()*0.09,3.0,7.0) or age<0:
			messages.erase(id)
			continue
		var actor:Node2D=entry.actor
		if not actor.is_visible_in_tree(): continue
		var head:Vector2=hud.to_local(actor.global_position)
		if actor.get("controls")!=null:
			head=hud.to_local(actor.to_global(actor.controls[actor.HEAD]))
		else: head.y-=190
		if head.x<0 or head.x>1600: continue
		visible.append({"head":head,"words":entry.words})
	# 师徒轮流接话时，发言先后并不等于台上的左右站位。
	var occupied:Array[Rect2]=[]
	if hud.theatre.workshop_run:
		visible.sort_custom(func(a,b): return a.head.x < b.head.x)
		for key in buttons:
			var tool:Rect2=buttons[key]
			if tool.position.y<128 and not buttons.has("near:"+str(key)):
				occupied.append(tool)
		occupied.sort_custom(func(a,b): return a.position.x < b.position.x)
	for card in visible:
		paint(hud,hud.heavy,card.words,card.head,occupied)

static func paint(canvas:CanvasItem,font:Font,words:String,head:Vector2,occupied:Array[Rect2]) -> void:
	var rows:=PackedStringArray()
	var line:=""
	var width:=84.0
	var size:=26 if words.contains("\n") else 29
	for ch in words:
		if ch=="\n" or font.get_string_size(line+ch,0,-1,size).x>466:
			rows.append(line)
			line=""
		if ch!="\n": line+=ch
		width=maxf(width,font.get_string_size(line,0,-1,size).x+44)
	if line!="": rows.append(line)
	var height:=28.0+rows.size()*38
	# 两行对白上提半行，给头顶的道具标记留空。
	var gap:=114 if rows.size()>1 else 95
	var pos:=Vector2(clampf(head.x-width/2,36,1564-width),maxf(38,head.y-gap-height))
	var box:=Rect2(pos,Vector2(width,height))
	for other in occupied:
		if box.grow(12).intersects(other):
			box.position.x=other.end.x+18 if other.end.x+width<1550 else other.position.x-width-18
			box.position.x=clampf(box.position.x,24,1576-width)
	occupied.append(box)
	var tip:=Vector2(clampf(head.x,box.position.x+20,box.end.x-20),box.end.y)
	canvas.draw_colored_polygon(PackedVector2Array([tip-Vector2(16,2),tip+Vector2(16,-2),tip+Vector2(clampf(head.x-tip.x,-25,25),19)]),INK)
	canvas.draw_rect(box,INK)
	canvas.draw_rect(box.grow(-4),PAPER)
	canvas.draw_rect(box.grow(-8),Color("cf8a38"),false,1.5)
	for i in rows.size(): canvas.draw_string(font,box.position+Vector2(0,43+i*38),rows[i],HORIZONTAL_ALIGNMENT_CENTER,width,size,INK)
