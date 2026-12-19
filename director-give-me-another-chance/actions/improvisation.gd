@tool
extends RefCounted
## 观众看身体的相对位置和真正的支撑，不看纸板、得分或玩家是否松手。
## 同一姿势只报一次；短暂经过中间姿势不重置。
var candidate := ""
var since := 0.0
var shown := ""
var next_at := 0.0

static func shape(p, ground: Dictionary) -> String:
	var palms := int(ground.has(0))+int(ground.has(1))
	var feet := int(ground.has(2))+int(ground.has(3))
	var elbows := ground.has(6) or ground.has(7)
	var knees := ground.has(4) or ground.has(5)
	var hip:Vector2=p[10]
	var high := hip.y-maxf(p[2].y,p[3].y)
	var spread := absf(p[2].x-p[3].x)
	var reach := absf(p[0].x-p[1].x)
	if feet==0 and high>30 and hip.y+50<p[8].y:
		if elbows: return "elbow_stand"
		if palms==1 and ground.size()==1: return "one_palm"
		if palms==2 and spread>178 and (p[2].x-hip.x)*(p[3].x-hip.x)<0: return "sky_split"
		if palms==2 and absf(p[2].y-p[3].y)>80: return "scissors"
	if feet>0 and palms>0 and not ground.has(10):
		if hip.y+68<minf(p[0].y if ground.has(0) else p[1].y,p[2].y if ground.has(2) else p[3].y) and p[9].y>hip.y+16: return "bridge"
	if (palms>0 or elbows) and knees and absf(hip.x-p[8].x)>118 and absf(hip.y-p[9].y)<54: return "sneak"
	if feet==1 and ground.size()==1 and hip.y>p[8].y+86:
		if minf(p[2].y,p[3].y)<p[9].y+14: return "high_kick"
		if minf(p[2].y,p[3].y)<hip.y+109 and maxf(p[0].y,p[1].y)<p[8].y: return "flamingo"
	if feet==2 and p[8].y+90<hip.y:
		if spread>295 and reach>260: return "star_pose"
		if maxf(p[0].y,p[1].y)<p[8].y-16 and reach>230: return "victory"
		if p[0].x>p[1].x+32 and maxf(p[0].y,p[1].y)<hip.y: return "crossed"
	return ""

func observe(p,ground:Dictionary,t:float) -> String:
	var kind:=shape(p,ground)
	if candidate!=kind:
		candidate=kind
		since=t
	if kind=="" and t-since>0.38: shown=""
	if t-since<0.19 or t<next_at or kind==shown: return ""
	return kind

func reacted(t:float) -> void:
	shown=candidate
	next_at=t+1.15
