extends RefCounted
## 门按中轴线挡住关节中心；横梁有两个侧面，只有正下方才限制上抬。
var x:=INF
var from_right:=false
var right:=INF
var bottom:=INF
var touching:={}
const RADII:=[24.0,24.0,27.0,27.0,23.0,23.0,18.0,18.0,52.0,42.0,36.0]
const EPS:=0.05

func set_gate(center:float,inside:=false) -> void:
	if x==center and is_inf(bottom) and from_right==inside: return
	from_right=inside
	x=center
	right=INF
	bottom=INF
	touching.clear()

func set_beam(left:float,end:float,y:float) -> void:
	if x==left and right==end and bottom==y: return
	from_right=false
	x=left
	right=end
	bottom=y
	touching.clear()

func span(px:float,r:float) -> bool:
	return is_finite(bottom) and px>x-r+EPS and px<right+r-EPS

func below(previous:Vector2,r:float) -> bool:
	return span(previous.x,r) and previous.y>=bottom+r-0.5

func penetration(p:Vector2,part:int) -> float:
	if is_inf(bottom): return maxf(0,x-p.x if from_right else p.x-x)
	var r:float=RADII[part]
	if not span(p.x,r) or p.y>=bottom+r-EPS: return 0
	return maxf(0,p.x-x+r)

func sample(points) -> void:
	if not is_finite(x):
		touching.clear()
		return
	for i in points.size():
		var r:float=RADII[i]
		var pt:Vector2=points[i]
		var distance:=absf(pt.x-x) if is_inf(bottom) else absf(pt.x-(x-r))
		# 进出阈值分离，避免呼吸造成支撑状态在相邻帧切换。
		if distance<=(3.0 if touching.has(i) else 1.0) and pt.y<bottom+r: touching[i]=pt
		else: touching.erase(i)

func slide(goal:Vector2,previous:Vector2,r:float) -> Vector2:
	if is_inf(bottom): return Vector2(maxf(goal.x,x) if from_right else minf(goal.x,x),goal.y)
	if goal.y>=bottom+r: return goal
	if previous.x<=x-r+EPS: goal.x=minf(goal.x,x-r)
	elif previous.x>=right+r-EPS: goal.x=maxf(goal.x,right+r)
	elif span(goal.x,r): goal.y=bottom+r
	return goal

# 约束骨长圆弧：优先延续上帧的接触分支，避免 IK 限速在两组交点之间来回翻转。
func project(base:Vector2,want:Vector2,length:float,r:float,floor_y:float,previous:Vector2) -> Vector2:
	var goal:=slide(want,previous,r)
	if goal.distance_squared_to(want)<0.0001: return want
	var candidates:Array[Vector2]=[]
	var edge:=x if is_inf(bottom) else (right+r if previous.x>=right+r-EPS else x-r)
	var dx:=edge-base.x
	if absf(dx)<=length and (is_inf(bottom) or not span(previous.x,r)):
		var dy:=sqrt(maxf(0,length*length-dx*dx))
		candidates.append(Vector2(edge,base.y-dy))
		if base.y+dy<=floor_y: candidates.append(Vector2(edge,base.y+dy))
	var offset:=bottom+r-base.y
	if is_finite(bottom) and absf(offset)<=length and bottom+r<=floor_y:
		var run:=sqrt(maxf(0,length*length-offset*offset))
		candidates.append(Vector2(base.x+run,bottom+r))
		candidates.append(Vector2(base.x-run,bottom+r))
	if candidates.is_empty(): return base+base.direction_to(previous)*length
	var target:=goal.lerp(previous,0.8)
	var best:=candidates[0]
	for point in candidates:
		if point.distance_squared_to(target)<best.distance_squared_to(target): best=point
	return best
