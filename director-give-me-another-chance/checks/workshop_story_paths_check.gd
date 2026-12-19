extends SceneTree
## Drive the real event runner from the opening with condition-level input.
## This is not a physics or gesture test. No debug jump or forced branch.
const S=preload("res://workshop/core/schema.gd")
const Runner=preload("res://workshop/runtime/runner.gd")
var failures:=0
func _initialize(): call_deferred("check_all")
func materialize(condition:Dictionary, facts:Array):
	if condition.kind=="not": return
	if condition.kind=="any":
		materialize(condition.children[0],facts)
		return
	if condition.kind=="all":
		for child in condition.children: materialize(child,facts)
	elif condition.kind!="timeout":
		var fact:=condition.duplicate(true)
		if fact.kind in ["noise","aside","voice"]: fact.spoken=true
		if fact.kind=="aside": fact.refs=[]
		fact.score=1.0
		fact.matched=true
		facts.append(fact)
		if fact.kind=="hand_prop" and fact.get("value")=="present":
			var held:=fact.duplicate(true)
			held.value="held"
			facts.append(held)
func verify(b:Dictionary,trail:Array,ending:String):
	var run=Runner.new(false)
	run.start(b)
	for hop in trail:
		var facts:=[]
		materialize(hop.when,facts)
		# Stand in position before saying the line. To reach the fallback with a ring,
		# satisfy the positive state excluded by the higher priority empty-hand response.
		if hop.when.kind=="voice":
			for rival in S.find(b.acts[0].events,run.event_id).routes:
				if rival.when.kind!="all" or not rival.when.children.any(func(c):return c.kind=="voice" and c.ref==hop.when.ref): continue
				for child in rival.when.children:
					if child.kind=="not": materialize(child.children[0],facts)
		var state:=facts.filter(func(f):return f.kind in ["action","face","hold_prop","hand_prop"])
		if not state.is_empty() and facts.any(func(f):return f.kind=="voice"):
			for sample in 12: run.advance(0.1,state)
		var from:String=run.event_id
		var timeout:=float(hop.when.get("seconds",0.0))
		if hop.when.kind=="timeout" and timeout<=0: timeout=S.find(b.acts[0].events,from).seconds
		if hop.when.kind=="timeout": run.advance(timeout+0.01,[])
		else:
			for tick in 30:
				run.advance(0.1,facts)
				if run.finished or run.event_id!=from:break
		if run.event_id!=hop.to:
			print("UNREACHED ",ending," ",from," expected=",hop.to," got=",run.event_id," via ",hop.when.kind)
			return false
	if run.event_id!=ending: return false
	run.advance(6.0,[])
	return run.finished and run.result=="end" and not run.assisted
func check_all():
	for script_id in ["last_letter","proposal"]:
		var b:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/"+script_id+".json")).book
		var a:Dictionary=b.acts[0]
		var agenda:=[a.entry]
		var paths:={}
		paths[a.entry]=[]
		while not agenda.is_empty():
			var key=agenda.pop_front()
			var cue=S.find(a.events,key)
			for route in cue.routes:
				if route.to.begins_with("@") or paths.has(route.to): continue
				paths[route.to]=paths[key]+[route]
				agenda.append(route.to)
		var completed:=[]
		for cue in a.events:
			if not cue.id.begins_with("end_"): continue
			if paths.has(cue.id) and verify(b,paths[cue.id],cue.id): completed.append(cue.id)
			else: failures+=1
		print(script_id," endings ",completed.size()," ",completed)
		if completed.size()<21: failures+=1
	print("Workshop story paths: ",failures," failures")
	quit(int(failures>0))
