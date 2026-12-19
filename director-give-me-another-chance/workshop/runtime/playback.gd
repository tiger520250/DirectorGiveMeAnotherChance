extends RefCounted
const Tape=preload("res://workshop/core/recording.gd")
var actor
var mark:=0.0
var time:=0.0
var index:=0
var clip: Dictionary
var first_offset:=-1.0
var part:=-1
var request: Dictionary

func begin(body, data: Dictionary, command: Dictionary) -> void:
	actor=body
	clip=data
	request=command
	mark=body.rig.position.x

func stop() -> void:
	if is_instance_valid(actor) and actor.held>=0: actor.finish(false)

func advance(dt: float) -> String:
	if not is_instance_valid(actor): return "interrupted"
	while index<clip.rows.size() and clip.rows[index][0]<=time+0.00001:
		var row: Array=clip.rows[index]
		index+=1
		match int(row[1]):
			Tape.START:
				actor.begin(int(row[2]),Vector2(mark+row[3],row[4]))
				if actor.held!=int(row[2]): return "interrupted"
			Tape.MOVE: actor.aim_drag(Vector2(mark+row[2],row[3]))
			Tape.TURN: actor.adjust(row[2],row[3])
			Tape.RELEASE: actor.finish(row[2]!=0)
			Tape.CHECK:
				if first_offset>=0: continue
				for i in actor.controls.size():
					var expected:=Vector2(mark+row[2+i*2],row[3+i*2])
					if expected.distance_to(actor.controls[i])>38:
						first_offset=row[0]
						part=i
						break
	if time+0.00001>=clip.duration: return "success" if first_offset<0 else "deviated"
	time+=dt
	return ""
