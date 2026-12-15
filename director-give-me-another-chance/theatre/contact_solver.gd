extends RefCounted
## 在舞台坐标内处理所有两段肢体。接触半径和关节长度由调用者提供。
var _surface: Callable
var _stage: Callable


func _init(surface: Callable, stage: Callable) -> void:
	_surface = surface
	_stage = stage


func floor_y(x: float, radius: float, previous_bottom := -INF) -> float:
	return _surface.call(x, previous_bottom) - radius


# 两圆交点。pole 是关节上一帧的弯曲方向，避免拖动末端时反折。
static func joint(root: Vector2, end: Vector2, upper: float, lower: float, pole: float) -> Vector2:
	var axis := end - root
	var d := maxf(axis.length(), 0.001)
	var run := (upper * upper - lower * lower + d * d) / (2.0 * d)
	var height := sqrt(maxf(0, upper * upper - run * run))
	return root + (axis * run + Vector2(-axis.y, axis.x) * height * pole) / d


# 固定末端只检验当前弯向。若关节会穿过台面，由躯干让位。
func reachable(root: Vector2, end: Vector2, upper: float, lower: float, radius: float, pole: float, previous_bottom := -INF) -> bool:
	var d := root.distance_to(end)
	if d > upper + lower + 0.01 or d < absf(upper - lower) - 0.01: return false
	var mid := joint(root, end, upper, lower, pole)
	return mid.y <= floor_y(mid.x, radius, previous_bottom) + 0.005


# 将超出台面的点沿骨长圆弧收回。跨台阶时选择离目标最近的合法方向。
func project(root: Vector2, point: Vector2, length: float, radius: float, previous: Vector2) -> Vector2:
	var bottom := previous.y + radius
	if _surface.call(point.x, bottom) == _stage.call(point.x):
		return _solid_project(root, point, length, radius, bottom)
	var result := root + Vector2.UP * length
	var best := INF
	# 每个方向沿真实圆弧寻找首个可行点，台沿侧面也可能比台面近。
	var axis := (point - root).normalized() * length
	if axis.is_zero_approx(): axis = Vector2.DOWN * length
	for side in [-1.0, 1.0]:
		var lo := 0.0
		for j in range(1, 25):
			var hi := PI * j / 24
			var candidate := root + axis.rotated(hi * side)
			if candidate.y > floor_y(candidate.x, radius, bottom):
				lo = hi
				continue
			for n in 12:
				var angle := (lo + hi) * 0.5
				var probe := root + axis.rotated(angle * side)
				if probe.y <= floor_y(probe.x, radius, bottom):
					hi = angle
					candidate = probe
				else: lo = angle
			var cost := point.distance_squared_to(candidate) + 0.15 * previous.distance_squared_to(candidate)
			if cost < best:
				result = candidate
				best = cost
			break
	return result


# 实体地板和楼梯按水平面与骨长圆的交点直接求解。
func _solid_project(root: Vector2, point: Vector2, length: float, radius: float, bottom: float) -> Vector2:
	var result := root + Vector2.UP * length
	var best := INF
	for side in [-1.0, 1.0]:
		for x in [point.x, root.x, root.x + side * length]:
			var y := clampf(floor_y(x, radius, bottom) - root.y, -length, length)
			var candidate := root + Vector2(side * sqrt(maxf(0, length * length - y * y)), y)
			var cost := point.distance_squared_to(candidate)
			if candidate.y <= floor_y(candidate.x, radius, bottom) + 0.01 and cost < best:
				result = candidate
				best = cost
	return result
