extends Resource
## 目标直接保存演员可做出的五官位置，绘图与评分只读同一张脸。
const Pose=preload("res://actors/face_pose.gd")
@export var title:="微笑"
@export_range(0,100) var threshold:=85
@export var seconds:=0.46
@export var lids:=PackedVector2Array([Vector2(0.1,0.9),Vector2(0.1,0.9)])
@export var pupils:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
@export var brows:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
@export var mouth:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
@export var jaw:=0.0

func target() -> Pose:
	var p:=Pose.new()
	for i in 2:
		p.upper[i]=lids[i].x
		p.lower[i]=lids[i].y
		p.gaze[i]=pupils[i]
		p.brows[i]=brows[i]
		p.corners[i]=mouth[i*2]
	p.lip_mid=mouth[1]
	p.jaw=jaw
	return p

# 评分与镜中虚影共用部位编号。容差按画出来的位移取值：唇中横向行程只有纵向的一半。
const P = Pose.Part
const NAMES := ["左眉毛","右眉毛","左上眼皮","右上眼皮","左眼瞳孔","右眼瞳孔","左嘴角","右嘴角","嘴巴开合","唇中","左下眼皮","右下眼皮"]

func evaluate(p:Pose) -> Dictionary:
	var errors:={}
	for i in 2:
		var shut:=lids[i].y-lids[i].x<0.1
		var mismatch:=shut!=(p.opening(i)<0.1)
		var upper:=absf(p.upper[i]-lids[i].x)
		var lower:=absf(p.lower[i]-lids[i].y)
		errors[P.UPPER_L+i]=1.4 if mismatch and upper>=lower else upper/0.36
		errors[P.LOWER_L+i]=1.4 if mismatch and lower>=upper else lower/0.36
		if not shut: errors[P.EYE_L+i]=p.gaze[i].distance_to(pupils[i])/0.68
		errors[P.BROW_L+i]=p.brows[i].distance_to(brows[i])/0.65
		errors[P.LIP_L+i]=((p.corners[i]-mouth[2*i])/Vector2(0.80,0.67)).length()
	errors[P.LIP_MID]=((p.lip_mid-mouth[1])/Vector2(0.94,0.51)).length()
	errors[P.JAW]=absf(p.jaw-jaw)/0.40
	var worst:=0.0
	var hint:=""
	var sum:=0.0
	for part in errors:
		var e:=maxf(0.0,float(errors[part])-0.22)
		errors[part]=e
		sum+=minf(1,e)
		if e>worst:
			worst=e
			hint="调整"+NAMES[part]
			if part==P.JAW: hint="下拉下唇" if p.jaw<jaw else "上推下唇"
	var score:=roundi(100*(1-0.68*sum/errors.size()-0.32*minf(1,worst)))
	return {"score":score,"reason":hint if score<threshold else "","errors":errors}
