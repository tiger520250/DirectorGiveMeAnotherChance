@tool
extends RefCounted
## 单个演员的表情，不写入多名演员可以共用的戏服。左右按画面排列。
signal changed

enum Part { BROW_L, BROW_R, UPPER_L, UPPER_R, EYE_L, EYE_R, LIP_L, LIP_R, JAW, LIP_MID, LOWER_L, LOWER_R }
const UPPER_REST := 0.1
const LOWER_REST := 0.9
var brows: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
# 眼皮的纵坐标从眼眶顶部 0 到底部 1，互不推动，也不能交叉。
var upper: Array[float] = [UPPER_REST, UPPER_REST]
var lower: Array[float] = [LOWER_REST, LOWER_REST]
var gaze: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var corners: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var lip_mid := Vector2.ZERO
var jaw := 0.0


func reset() -> void:
	brows.fill(Vector2.ZERO)
	upper.fill(UPPER_REST)
	lower.fill(LOWER_REST)
	gaze.fill(Vector2.ZERO)
	corners.fill(Vector2.ZERO)
	lip_mid = Vector2.ZERO
	jaw = 0
	changed.emit()


func drag(part: int, delta: Vector2) -> void:
	# 增量而不是累计位移，碰到边界后反拖立即响应。
	var i := part % 2
	var side := 2*i-1
	match part:
		Part.BROW_L, Part.BROW_R:
			brows[i] = (brows[i] + delta / Vector2(60,34)).clamp(-Vector2.ONE,Vector2.ONE)
		Part.UPPER_L, Part.UPPER_R:
			upper[i] = clampf(upper[i] + delta.y/64,0,lower[i])
		Part.LOWER_L, Part.LOWER_R:
			lower[i] = clampf(lower[i] + delta.y/64,upper[i],1)
		Part.EYE_L, Part.EYE_R:
			gaze[i] = (gaze[i] + delta/Vector2(36,28)).limit_length(1)
		Part.LIP_L, Part.LIP_R:
			corners[i] = (corners[i] + delta/Vector2(side*36,38)).clamp(-Vector2.ONE,Vector2.ONE)
		Part.LIP_MID:
			lip_mid = (lip_mid + delta/Vector2(30,32)).clamp(-Vector2.ONE,Vector2.ONE)
		Part.JAW:
			jaw = clampf(jaw+delta.y/64,0,1)
		_: return
	changed.emit()


func opening(i: int) -> float:
	return lower[i]-upper[i]


func expression_name(rest_jaw := -1.0) -> String:
	var opening_jaw := jaw if rest_jaw<0.0 else rest_jaw
	# 只读当前几何关系，不记录操作顺序，也不把五官吸附到预设表情。
	var curve := 6*lip_mid.y - 4*(corners[0].y+corners[1].y)
	var smile := curve > 2.3
	var frown := curve < -2.3
	var slant := (brows[0].x-brows[1].x)*0.5
	var raised := -(brows[0].y+brows[1].y)*0.5
	var narrow := maxf(opening(0),opening(1)) < 0.48
	var shut := maxf(opening(0),opening(1)) < 0.1
	var wink := minf(opening(0),opening(1)) < 0.1 and maxf(opening(0),opening(1)) > 0.36
	var crooked := absf(corners[0].y-corners[1].y)>0.68
	if wink: return "俏皮眨眼" if smile else "眨眼"
	if shut:
		if opening_jaw>0.6: return "开怀大笑" if smile else "打哈欠"
		return "闭眼微笑" if smile else ("委屈" if frown else "闭目养神")
	if slant > 0.44 or (raised < -0.5 and frown):
		return "坏笑" if smile else ("怒吼" if opening_jaw>0.5 else "生气")
	if opening_jaw > 0.52:
		if smile: return "大笑"
		if frown and slant < -0.35: return "惊恐"
		return "惊讶" if raised>0.27 or opening_jaw>0.8 else "发愣"
	if frown: return "难过" if slant < -0.22 or curve < -4 else "不悦"
	if smile:
		if crooked or absf(brows[0].y-brows[1].y)>0.9: return "得意"
		return "眯眼笑" if narrow else "微笑"
	if slant < -0.38: return "担心"
	if crooked or absf(brows[0].y-brows[1].y)>0.64: return "疑惑"
	if narrow: return "困倦" if upper[0]+upper[1]>1.0 else "眯眼"
	if raised>0.44: return "惊讶"
	if raised< -0.5: return "严肃"
	if gaze[0].x>0.48 and gaze[1].x< -0.48: return "对眼"
	if gaze[0].distance_to(gaze[1])>1.14: return "做鬼脸"
	if gaze[0].y+gaze[1].y < -1.05: return "翻白眼"
	if absf(gaze[0].x+gaze[1].x)>1.05: return "斜视"
	return "平静"
