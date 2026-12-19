extends RefCounted
## 赛道只描述规则，不持有节点或联机状态。x 是舞台世界坐标。
const START := 500.0
const FINISH := 4210.0
const SECONDS := 180.0
const COUNT_IN := 3.0
const BEAM_BOTTOM := 432.0
const BEAM_WIDTH := 232.0
const CHECKS := [
	{"id":"smile", "x":1020.0, "kind":"face", "title":"露出微笑", "goal":"微笑", "rule":preload("res://actions/smile.tres"), "hint":"照着门上的脸调整五官"},
	{"id":"wings", "x":1760.0, "kind":"pose", "title":"平展双臂", "goal":&"fan", "hint":"双脚踩稳，平展双臂"},
	{"id":"call", "x":2500.0, "kind":"voice", "title":"喊出口令", "goal":"让路 我 来 了", "hint":"说出「让路，我来了！」"},
	{"id":"lock", "x":3240.0, "kind":"door", "title":"转动铜环", "hint":"把手伸到铜环前"},
	{"id":"low", "x":3960.0, "kind":"crawl", "title":"贴地爬过去", "hint":"压低身体，爬过横梁右沿"}
]
const ITEMS := {"Cup":Vector2(785,652.5)}
const LINES := ["让路 我 来 了","让路 我 先 走","等等 我 还没 准备好","我 来 报名","追 得 上 我 吗","终点 见","加油 别 掉队"]

# 每场独立持有布置。默认作品仍从常量构造，运行时不改共享数组。
var start_x:=START
var finish_x:=FINISH
var seconds:=SECONDS
var count_in:=COUNT_IN
var gates:=CHECKS.duplicate(true)
var items:=ITEMS.duplicate(true)
var lines:=LINES.duplicate()

static func beam_size(gate:Dictionary) -> Vector2:
	return Vector2(gate.get("width",BEAM_WIDTH),gate.get("bottom",BEAM_BOTTOM))

# 返回角色编号，不按主客机编号排位。只有两人都未到终点时才按检查点和最远距离比较。
static func rank(times:Array,steps:Array,best:Array) -> int:
	if times[0]>=0 or times[1]>=0:
		if times[0]<0: return 1
		if times[1]<0: return 0
		return -1 if times[0]==times[1] else int(times[1]<times[0])
	if steps[0]!=steps[1]: return int(steps[1]>steps[0])
	return -1 if is_equal_approx(best[0],best[1]) else int(best[1]>best[0])

static func time_text(seconds:float) -> String:
	var n:=ceili(maxf(seconds,0))
	return "%02d:%02d"%[floori(n/60.0),n%60]
