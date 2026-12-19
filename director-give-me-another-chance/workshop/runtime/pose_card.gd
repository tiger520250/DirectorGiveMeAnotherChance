extends RefCounted
## One target per actor, using the same active positive requirements as the understudy.
const Catalog=preload("res://workshop/assets/catalog.gd")
const Scorer=preload("res://workshop/assets/scorer.gd")
var paper:=preload("res://theatre/dance_cards.gd").new()
var received:=""
var id:=""
var title:=""
var points:=PackedVector2Array()
var threshold:=0.0
var score:={}
var age:=0.0

func reset() -> void:
	received=""
	id=""
	score={}
	points.clear()

func update(play,dt:float) -> void:
	var next:String=received if play.replica else play.runner.directions(play.role).get("action",{}).get("id","")
	var challenge:Dictionary=play.entry.challenges.target()
	if not challenge.is_empty(): next=challenge.asset.id if challenge.asset.kind=="action" else ""
	if not play._checks.has(next) or play._checks[next].kind!="action": next=""
	if next!=id:
		id=next
		age=0.0
		points.clear()
		if id!="":
			var asset:Dictionary=play._checks[id]
			var data:=Catalog.expand(asset)
			title=asset.name
			threshold=data.threshold
			if not data.has("event"): points=Catalog.unpack(data.points)
	if id=="" or points.is_empty(): return
	age+=dt
	score=Scorer.evaluate(play._checks[id],play.stage.body) if play.replica else play.scores.get(id,{})

# 顶部工具条独占第一行。左侧三列放道具，正中给动作牌留出落下和回弹的空间。
const CARD := Rect2(635,58,330,118)
const CLEARANCE := Rect2(620,0,360,193)
const TOOL_ORIGIN := Vector2(25,58)
const TOOL_SIZE := Vector2(184,62)
const TOOL_STEP := Vector2(198,76)

func layout_tools(targets:Dictionary) -> void:
	# 始终使用同一个起点，换事件时按钮不会在手指下方跳位。
	var slot:=0
	for key:String in targets:
		if key!="mode" and not key.begins_with("drop_") and not key.begins_with("turn_"): continue
		var cell:=Vector2(slot%3,floori(slot/3.0))
		targets[key]=Rect2(TOOL_ORIGIN+TOOL_STEP*cell,TOOL_SIZE)
		slot+=1

func draw(hud) -> void:
	if id=="" or points.is_empty() or score.is_empty(): return
	var offset:=-204.0*pow(1.0-smoothstep(0.0,0.23,age),2.0)+7*sin(19*age)*exp(-4*age)
	var rect:=Rect2(CARD.position+Vector2(0,offset),CARD.size)
	var center:=rect.get_center()
	for x in [686,914]:
		hud.draw_line(Vector2(x,-260),Vector2(x,center.y-48),hud.INK,6,true)
		hud.draw_line(Vector2(x,-260),Vector2(x,center.y-48),hud.GOLD,2,true)
	paper._paper(hud,rect)
	var bounds:=Rect2(points[0],Vector2.ZERO)
	for p in points: bounds=bounds.expand(p)
	var scale:=minf(92.0/(bounds.size.x+74),91.0/(bounds.size.y+100))
	hud.draw_set_transform(center-Vector2(101,0)-bounds.get_center()*scale,0,Vector2.ONE*scale)
	hud._silhouette(points,0,hud.INK)
	hud.draw_set_transform(Vector2.ZERO)
	var at:=center+Vector2(47,0)
	hud._text(title.left(9),at-Vector2(0,26),23,hud.INK)
	var label:="定格中" if score.matched else "%d%%  /  %d%%"%[floori(score.score),roundi(threshold)]
	if not score.matched and score.score>=threshold: label=str(score.reason).left(10)
	hud._text(label,at+Vector2(0,4),19,hud.BLUE)
	var start:=at+Vector2(-85,30)
	hud.draw_line(start,start+Vector2(170,0),hud.INK,7,true)
	hud.draw_line(start,start+Vector2(1.7*clampf(score.score,0,100),0),hud.BLUE if score.matched else hud.RED,5,true)
	var mark:=start+Vector2(threshold*1.7,0)
	hud.draw_line(mark-Vector2(0,7),mark+Vector2(0,7),hud.GOLD,3,true)
