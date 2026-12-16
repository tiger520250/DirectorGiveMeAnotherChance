extends RefCounted
## 用训练纸板的目标点驱动现有女演员，实际落点和玩家共用动作判定。
var body
var mark:float
var start:Array
var angle:float
var said:=false

func _init(actor,x:float) -> void:
	mark=x
	actor.reset(true)
	actor.set_physics_process(false)
	body=actor.body
	body.terrain=actor.get_parent().props.floor_at
	body.set_physics_process(false)
	body.reset_pose(x)

func begin(d) -> void:
	start=Array(body.controls).duplicate()
	angle=body.chest.rotation
	said=false
	d.reply_time=0
	var face=body.rig.expression
	face.reset()
	match d.face(1-d.me):
		"微笑": face.drag(9,Vector2(0,25))
		"惊讶": face.drag(8,Vector2(0,65))
		"难过": face.drag(9,Vector2(0,-32))
		"眨眼": face.drag(2,Vector2(0,64))

func advance(d,dt:float) -> void:
	var role:int=1-d.me
	var rule=d.target(role)
	var points:PackedVector2Array=rule.points
	var t:=smoothstep(0.12,1.15,d.age)
	var offset:=Vector2(mark,0)
	var palms:Array[Vector2]=[]
	var soles:Array[Vector2]=[]
	for i in 2:
		palms.append(start[i].lerp(points[i]+offset,t))
		var sole:Vector2=start[2+i].lerp(points[2+i]+offset,t)+Vector2((1-2*i)*12,21)
		if rule.required.has(2+i) or points[2+i].y>=650: sole.y=688
		soles.append(sole)
	var tilt:=lerp_angle(angle,Vector2.UP.angle_to(points[9]-points[10]),t)
	body.drive_recovery(dt,start[10].lerp(points[10]+offset,t),tilt,soles,palms,1,false)
	if not said and d.age>=0.72 and d.line(role)!="":
		said=true
		d.reply=d.line(role).replace(" ","")
		d.reply_time=2.7
		d.stage.sound.cue("actor")
	var result=d.Session.Eval.evaluate(d.Session.Sample.new(body,&"partner"),rule)
	d.scores[role]=floori(result.score)
	var expression_ok:bool=body.rig.expression.matches_expression(d.face(role))
	d.passed[role]=t>=1 and expression_ok and (said or d.line(role)=="") and result.reason.is_empty() and result.score>=rule.threshold
