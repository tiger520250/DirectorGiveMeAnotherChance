@tool
extends RefCounted
## Seconds, command, arguments. Coordinates are relative to the actor's
## original stage mark. Checkpoints are evidence, never playback targets.
const MAX_TIME:=90.0
const MAX_ROWS:=9000
const START:=0
const MOVE:=1
const TURN:=2
const RELEASE:=3
const CHECK:=4
var body
var mark:=0.0
var elapsed:=0.0
var rows:=[]
var next_sample:=0.0
var full:=false

static func validate(data: Dictionary) -> String:
	if data.size()!=2 or not data.get("rows") is Array or not _finite(data.get("duration"),MAX_TIME) or data.duration<=0: return "录制时长无效"
	if data.rows.is_empty() or data.rows.size()>MAX_ROWS: return "录制内容为空或过长"
	var held:=false
	var last:=0.0
	var count:=0
	for row in data.rows:
		if not row is Array or row.size()<2 or not _finite(row[0],data.duration) or row[0]<last: return "录制时间顺序无效"
		last=row[0]
		if not _finite(row[1],4) or int(row[1])!=row[1] or row[1]<0: return "未知的录制指令"
		for i in range(2,row.size()):
			if not _finite(row[i],8192): return "录制坐标无效"
		match int(row[1]):
			START:
				if held or row.size()!=5 or int(row[2])!=row[2] or row[2]<0 or row[2]>10: return "录制抓取部位无效"
				held=true
				count+=1
			MOVE,TURN:
				if not held or row.size()!=4: return "录制拖动缺少起点"
			RELEASE:
				if not held or row.size()!=3 or not (row[2]==0 or row[2]==1): return "录制松开顺序无效"
				held=false
			CHECK:
				if row.size()!=24: return "录制对照点无效"
	return "请至少录下一次完整动作" if count==0 or held else ""

static func _finite(x: Variant, limit: float) -> bool:
	return (x is float or x is int) and is_finite(x) and absf(x)<=limit

func start(actor) -> void:
	stop()
	body=actor
	mark=actor.rig.position.x
	rows=[]
	elapsed=0
	next_sample=0
	full=false
	body.gesture.connect(_gesture)

func _gesture(op: int, slot: int, v: Vector2) -> void:
	if full: return
	match op:
		START: rows.append([elapsed,op,slot,v.x-mark,v.y])
		MOVE,TURN:
			var row:=[elapsed,op,v.x-mark if op==MOVE else v.x,v.y]
			if not rows.is_empty() and rows.back()[0]==elapsed and rows.back()[1]==op: rows[-1]=row
			else: rows.append(row)
		RELEASE: rows.append([elapsed,op,slot])
	full=rows.size()>=MAX_ROWS-2

func advance(dt: float) -> void:
	if full or not is_instance_valid(body): return
	# Sample the position at the start of this physics tick, before the body solves.
	if elapsed+0.00001>=next_sample:
		var row:=[elapsed,CHECK]
		for point in body.controls:
			row.append(roundi(point.x-mark))
			row.append(roundi(point.y))
		rows.append(row)
		next_sample+=0.2
	elapsed=minf(MAX_TIME,elapsed+dt)
	full=elapsed>=MAX_TIME or rows.size()>=MAX_ROWS-2

func stop() -> Dictionary:
	if is_instance_valid(body):
		body.gesture.disconnect(_gesture)
		if body.held>=0: rows.append([elapsed,RELEASE,0])
	body=null
	return {"duration":elapsed,"rows":rows}
