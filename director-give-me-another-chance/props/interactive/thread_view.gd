extends "res://props/interactive/fly_panel.gd"
## 把绳头依次套上滑轮。拖过目标也算命中，低帧率触屏不要求停在圆心。
const START := Vector2(-262,98)
const PEGS := [Vector2(-148,-93),Vector2(9,93),Vector2(162,-96),Vector2(265,81)]
var end := START
var step := 0
var dragging := false
var offset := Vector2.ZERO
var saved := 0
var left := 0.0
var limit := 1.55
var slipped := false

func hint() -> String:
	return "按住红绳头，顺着箭头穿过四只金环。中途能松手换指，可别歇太久，绳子会溜回去一环。"

func anchor(index: int) -> Vector2:
	return START if index==0 else PEGS[index-1]

func press(point: Vector2) -> void:
	if payoff>=0 or end.distance_to(point)>65: return
	saved=step
	dragging=true
	offset=point-end
	slipped=false

func move(point: Vector2) -> void:
	if not dragging or step==PEGS.size(): return
	var next := (point-offset).clamp(Vector2(-324,-187),Vector2(324,166))
	var goal: Vector2 = PEGS[step]
	if next.distance_to(goal)<48 or (next!=end and Geometry2D.get_closest_point_to_segment(goal,end,next).distance_to(goal)<44):
		step+=1
		left=limit
		theatre.sound.cue("latch",0.82+step*0.16)
		if step==PEGS.size(): next=goal
	end=next

func finish(_point: Vector2) -> void:
	if not dragging: return
	saved=step
	if step==PEGS.size():
		payoff=0
		theatre.sound.cue("hoist")

func cancel() -> void:
	if not dragging: return
	dragging=false
	step=saved
	end=anchor(step)

func advance_prop(dt: float) -> void:
	super(dt)
	if step==0 or step==PEGS.size() or not is_finite(left): return
	left-=dt
	if left>0: return
	# 一次只弹回一环，不让搁置的手机丢掉全部进度。
	step-=1
	saved=step
	dragging=false
	end=anchor(step)
	left=INF
	limit=minf(limit+0.4,3.2)
	slipped=true
	theatre.sound.cue("slip")

func perform_step(dt: float) -> void:
	advance_prop(dt)
	if payoff>=0: return
	if not dragging: press(end)
	move(end.move_toward(PEGS[step],dt*420))
	if step==PEGS.size(): finish(end)

func _draw() -> void:
	stage_set()
	for i in PEGS.size():
		var at: Vector2 = PEGS[i]
		draw_texture_rect(GRIP,Rect2(at-Vector2.ONE*45,Vector2.ONE*90),false,Color.WHITE if i<=step else Color(0.58,0.5,0.46))
		if i==step:
			glint(at,49)
			if left>0 and is_finite(left): draw_arc(at,51,-PI/2,TAU*left/limit-PI/2,48,Art.GOLD if left>0.55 else Art.RED,6,true)
	var line := PackedVector2Array([START])
	for i in step: line.append(PEGS[i])
	if end!=line[-1]: line.append(end)
	if line.size()>1:
		draw_polyline(line,Art.INK,20,true)
		draw_polyline(line,Art.BRASS,13,true)
		draw_polyline(line,Art.GOLD,6,true)
	for i in step: House.star(self,PEGS[i],17,Art.PAPER)
	Art.Stamp.disc(self,end,37,Art.INK)
	Art.Stamp.disc(self,end,32,Art.RED)
	House.star(self,end,21,Art.PAPER)
	if step<PEGS.size():
		var target: Vector2=PEGS[step]
		var dir:=end.direction_to(target)
		if end.distance_to(target)>125: arrow(end+dir*47,target-dir*55)
	var tip:="拖着红绳头，哪只环亮就穿哪只"
	if slipped: tip="溜了一环！捉住红绳头，接着穿"
	if step==PEGS.size(): tip="穿齐了，松手扣牢绳头！" if payoff<0 else "四环一线，吊绳接上了！"
	caption("%d / 4    "%step+tip)
