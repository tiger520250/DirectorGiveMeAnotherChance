@tool
extends Control
## The same measured lines and ink are used on the editor proof and the stage.
const Ink=preload("res://theatre/print_layer.gd")
const KEYS:=["synopsis","bill_action","bill_line"]
const TAGS:=["剧情","动作","台词"]
const COLORS:=[Ink.BLUE,Ink.INK,Ink.RED]
const SIZES:=[25,24,28]
const WIDTH:=438
var regular:=SystemFont.new()
var bold:=SystemFont.new()
var proof:Dictionary
var actor:String

# On Android the fallback selected for a Latin run may lack its closing CJK
# punctuation. Reuse the device's Chinese face for input and both printed bills.
static var _cjk:FontFile
static var _checked:=false

static func prepare_font(face:Font) -> void:
	if not OS.has_feature("android") or not face.fallbacks.is_empty(): return
	if not _checked:
		_checked=true
		for path in OS.get_system_font_path_for_text("sans-serif","剧本」？","zh_CN","Hani"):
			var font:=FontFile.new()
			if font.load_dynamic_font(path)==OK and font.has_char(0x300d):
				_cjk=font
				break
	if _cjk: face.fallbacks=[_cjk]

func _init() -> void:
	regular.font_names=PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","Droid Sans Fallback","SimHei"])
	bold.font_names=regular.font_names
	bold.font_weight=800
	mouse_filter=MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

static func pages_for(part:Dictionary,opening:Dictionary,font:Font,heavy:Font) -> Array[Dictionary]:
	prepare_font(font)
	prepare_font(heavy)
	var columns:=[]
	var count:=1
	for i in KEYS.size():
		var text:String=part.get(KEYS[i],"").strip_edges()
		if i==0 and text.is_empty():
			text=opening.get("prompt","")
			if text.is_empty(): text=opening.get("name","尚未指定入口")
		var face:=font if i==1 else heavy
		var rows:=PackedStringArray()
		var line:=""
		var width:=0.0
		for ch in text:
			var dx:=face.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,SIZES[i]).x
			if ch=="\n" or width+dx>WIDTH:
				if ch in "。，、！？；：）」』》…" and line.length()>1:
					rows.append(line.left(-1))
					line=line.right(1)+ch
					width=face.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,SIZES[i]).x
					continue
				rows.append(line)
				line=""
				width=0
				if ch=="\n": continue
			line+=ch
			width+=dx
		rows.append(line)
		columns.append(rows)
		count=maxi(count,ceili(rows.size()/2.0))
	var pages:Array[Dictionary]=[]
	for index in count:
		var lines:=PackedStringArray()
		for rows in columns:
			for j in 2:
				var at:=index*2+j
				lines.append(rows[at] if at<rows.size() else "")
		pages.append({"name":part.name,"seconds":opening.get("seconds",0),"lines":lines,"custom":true})
	return pages

static func print_body(canvas:CanvasItem,page:Dictionary,font:Font,heavy:Font,left:int) -> void:
	var lines:PackedStringArray=page.lines
	var active:=[]
	for i in 3:
		if lines[i*2]!="" or lines[i*2+1]!="": active.append(i)
	var top:=322.0
	for i in active:
		var ink:Color=COLORS[i]
		var a:=Vector2(307,top-17)
		canvas.draw_colored_polygon(PackedVector2Array([a+Vector2(9,0),a+Vector2(74,0),a+Vector2(65,34),a+Vector2(0,34)]),ink)
		canvas.draw_string(heavy,a+Vector2(0,25),TAGS[i],HORIZONTAL_ALIGNMENT_CENTER,74,21,Ink.PAPER)
		for j in 2:
			var row:String=lines[2*i+j]
			var words:=row.left(maxi(left,0))
			left-=row.length()
			var face:=font if i==1 else heavy
			var px:int=SIZES[i]
			var base:=Vector2(393,top+34*j+(face.get_ascent(px)-face.get_descent(px))*0.5).round()
			canvas.draw_string(face,base,words,HORIZONTAL_ALIGNMENT_LEFT,WIDTH,px,ink)
			if i==2 and not words.is_empty():
				var end:=minf(WIDTH,face.get_string_size(words,0,-1,px).x)
				canvas.draw_line(base+Vector2(0,6),base+Vector2(end,4),Color(ink,0.65),2,true)
		top+=74 if active.size()==3 else 94

func _draw() -> void:
	if proof.is_empty(): return
	var ratio:=minf(size.x/648.0,size.y/386.0)
	if ratio<=0: return
	var inset:=(size/ratio-Vector2(632,368))*0.5
	draw_set_transform((size-Vector2(648,386)*ratio)*0.5-Vector2(226,195)*ratio,0,Vector2.ONE*ratio)
	var sheet:=Rect2(Vector2(232,201)-inset,size/ratio)
	draw_rect(sheet,Ink.PAPER)
	draw_texture_rect(preload("res://props/letter_stock.png"),sheet,false,Color(1,1,1,0.66))
	draw_rect(Rect2(sheet.position,Vector2(14,sheet.size.y)),Color("97262a"))
	draw_rect(Rect2(sheet.end.x-9,sheet.position.y,9,sheet.size.y),Color("5a36133b"))
	draw_rect(sheet.grow(-16),Color("b1794280"),false,1.6)
	if inset.y>60:
		draw_string(bold,Vector2(270,sheet.position.y+58),"开  演  戏  单",HORIZONTAL_ALIGNMENT_CENTER,555,24,Color("994327"))
		draw_line(Vector2(444,sheet.position.y+76),Vector2(652,sheet.position.y+76),Color("b17942"),2)
	for j in 5:
		var hole:=Vector2(sheet.position.x+39,255+j*60)
		draw_circle(hole,9,Ink.INK)
		draw_line(hole-Vector2(38,0),hole,Ink.INK,11)
		draw_line(hole-Vector2(38,0),hole,Ink.GOLD,5)
	draw_string(bold,Vector2(308,263),"你饰 · "+actor.left(7),HORIZONTAL_ALIGNMENT_LEFT,301,26,Ink.BLUE)
	draw_string(bold,Vector2(612,262),proof.name,HORIZONTAL_ALIGNMENT_RIGHT,222,22,Color("994327"))
	draw_dashed_line(Vector2(317,295),Vector2(839,295),Ink.INK,2,8)
	print_body(self,proof,regular,bold,1000000)
	draw_line(Vector2(308,531),Vector2(838,531),Ink.INK,2)
	draw_string(regular,Vector2(309,sheet.end.y-32 if inset.y>60 else 551),"开演戏单     ·     玩家预览",HORIZONTAL_ALIGNMENT_LEFT,520,17,Ink.BLUE)
