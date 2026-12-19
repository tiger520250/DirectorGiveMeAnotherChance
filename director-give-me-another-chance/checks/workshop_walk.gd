extends RefCounted
## Cross the threshold with the normal foot motor. No stage teleport or pose reset.
static func enter(tree:SceneTree,body,advance:float) -> bool:
	var goal:float=body.rig.position.x+advance
	for cycle in 8:
		if absf(body.rig.position.x-goal)<6 or body.fallen: break
		for i in [1,0]:
			var delta:=clampf(goal+(2*i-1)*55-body.feet[i].x,-85,85)
			if absf(delta)<2: continue
			var part:int=body.FOOT+i
			var start:Vector2=body.controls[part]
			body.begin(part,start)
			for j in 24:
				body.aim_drag(start+Vector2(delta,0)*(j+1)/24.0)
				await tree.physics_frame
			body.finish()
			for tick in 12: await tree.physics_frame
	print("Foot crossing ",body.rig.position.x," / ",goal," fallen=",body.fallen)
	return absf(body.rig.position.x-goal)<42 and not body.fallen
