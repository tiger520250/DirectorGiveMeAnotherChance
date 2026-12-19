extends SceneTree
## godot --headless --path director-give-me-another-chance --script res://checks/workshop_runner_check.gd
const Runner = preload("res://workshop/runtime/runner.gd")
const Schema = preload("res://workshop/core/schema.gd")
var checks := 0
var errors := 0
var effects := []
var endings := []
var acts := []

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func play(book: Dictionary, preview := false) -> Runner:
	effects.clear()
	endings.clear()
	acts.clear()
	var run := Runner.new(preview)
	run.effect_requested.connect(func(e): effects.append(e))
	run.ended.connect(func(outcome): endings.append(outcome))
	run.act_changed.connect(func(key): acts.append(key))
	run.start(book)
	return run

func cue(part: Dictionary, key: String, routes := [], fx := []) -> Dictionary:
	var row := Schema.event(part.scenes[0].id, key)
	row.id = key
	row.routes = routes
	row.effects = fx
	part.events.append(row)
	return row

func route(kind: String, target := "@end", mode := "jump", ref := "") -> Dictionary:
	var guard := {"kind":kind}
	if ref != "": guard.ref = ref
	return Schema.route(guard, target, mode)

func _water() -> void:
	var b := Schema.blank()
	var a: Dictionary = b.acts[0]
	var second := Schema.act("下幕", b.roles)
	b.acts.append(second)
	b.variables = {"score":7, "hidden":false}
	second.inherit = [{"field":"variable", "key":"score"}]
	a.events[0].effects = [{"kind":"set", "ref":"score", "value":0}, {"kind":"set", "ref":"hidden", "value":true}]
	a.events[0].routes = [route("take_prop", second.entry, "jump", "cup")]
	var wait: Dictionary = second.events[0]
	wait.seconds = 2
	wait.routes = [route("timeout", "sad"), route("action", "happy", "jump", "raise")]
	wait.routes[1].when.role = b.roles[0].id
	cue(second, "happy", [route("auto")], [{"kind":"applause"}])
	cue(second, "sad", [route("auto", "@fail")], [{"kind":"sigh"}])
	var original := b.duplicate(true)
	var r := play(b)
	var other := Runner.new()
	other.start(b)
	r.advance(50, [{"kind":"hold_prop","ref":"cup"}, {"kind":"take_prop","ref":"cup","opening":true}])
	expect(r.act_id == a.id and effects.is_empty(), "opening is not a pickup")
	r.advance(0, [{"kind":"take_prop","ref":"cup"}])
	expect(acts == [a.id,second.id] and r.elapsed == 0 and r.variables == {"score":0,"hidden":false}, "inherit only selected zero")
	expect(other.act_id == a.id and other.variables.hidden, "two rooms")
	r.variables.score = 33
	r.retry_act()
	expect(r.variables.score == 0, "retry takes the original input")
	r.advance(0.5, [{"kind":"action","role":b.roles[0].id,"ref":"raise","matched":false}])
	expect(r.event_id == wait.id, "negative sample")
	r.advance(1.5, [{"kind":"action","role":b.roles[0].id,"ref":"raise","matched":true}])
	expect(r.event_id == "happy" and effects.size() == 1 and effects[0].kind == "applause", "deadline success")
	r.advance(0, [])
	r.advance(20, [])
	expect(endings == ["end"] and r.finished, "one ending")
	r.start(b, second.id)
	expect(r.variables.score == 7, "direct act defaults")
	r.advance(2, [])
	expect(r.event_id == "sad" and effects.back().kind == "sigh", "timeout sigh")
	r.advance(0, [])
	expect(endings == ["end", "fail"] and b == original, "failure, definition immutable")
	r.start(b, "", "happy")
	expect(r.act_id == second.id and r.event_id == "happy", "local preview")
	r.start(b, a.id, "happy")
	expect(r.finished and r.result == "fail", "invalid entry")

func _arbitration() -> void:
	var b := Schema.blank()
	var a: Dictionary = b.acts[0]
	var w: Dictionary = a.events[0]
	w.effects = [{"kind":"npc", "ref":"give"}]
	w.seconds = 1
	w.routes = [route("timeout", "@fail"), route("result", "first", "jump", "give"),
		route("result", "second", "jump", "give"), route("action", "clap", "parallel", "flip")]
	cue(a, "first")
	cue(a, "second")
	cue(a, "clap", [route("auto","@end")], [{"kind":"applause"}])
	var r := play(b)
	var token = effects[0].request_id
	r.advance(0.5, [{"kind":"animation_finished", "ref":"give"}, {"kind":"result","ref":"give","status":"busy"}])
	expect(r.event_id == w.id, "animation and busy do not deliver")
	r.advance(0.5, [{"kind":"action","ref":"flip"}, {"kind":"result","request_id":token,"status":"success"}])
	expect(r.event_id == "first" and effects.size() == 2 and effects.back().kind == "applause", "delivery, parallel, stable tie")
	r.advance(0.1, [])
	expect(not r.finished and r.event_id == "first", "parallel end is local")
	w.routes[0].priority = 2
	r.start(b)
	r.advance(1, [{"kind":"result","ref":"give","status":"success"}])
	expect(r.result == "fail", "explicit priority beats deadline")

func _interrupt() -> void:
	var b := Schema.blank()
	var a: Dictionary = b.acts[0]
	var w: Dictionary = a.events[0]
	w.seconds = 3
	w.routes = [route("fall", "aside", "insert"),route("timeout", "@fail"),route("face", "clap", "parallel")]
	w.timeline = [{"at":2, "effect":{"kind":"light"}}]
	cue(a, "aside", [route("auto", "@return")], [{"kind":"say"}])
	cue(a, "clap", [route("auto", "@end")], [{"kind":"applause"}])
	var r := play(b, true)
	r.advance(1, [{"kind":"fall"},{"kind":"face"}])
	expect(r.event_id == "aside" and r.debug_state().frames[0].suspended, "insert pauses")
	r.advance(10, [])
	expect(r.elapsed == 1 and r.total_elapsed == 11 and effects.size() == 2, "local clock frozen, total continued")
	r.advance(1, [{"kind":"face"}])
	expect(effects.size() == 3 and effects.back().kind == "light", "timeline resumes, one clap")
	r.advance(1, [])
	expect(r.result == "fail", "remaining timeout")

func _conditions() -> void:
	var b := Schema.blank()
	b.roles.append(Schema.role("B"))
	var a = b.roles[0].id
	var z = b.roles[1].id
	var w: Dictionary = b.acts[0].events[0]
	w.routes = [Schema.route({"kind":"all", "children":[
		{"kind":"any", "children":[{"kind":"read"},{"kind":"detail"}]},
		{"kind":"not", "children":[{"kind":"fall"}]},
		{"kind":"action", "ref":"lift", "seconds":1}]}, "@end")]
	var r := play(b, true)
	var one := {"kind":"action", "role":a, "ref":"lift"}
	var two := {"kind":"action", "role":z, "ref":"lift"}
	r.advance(0.5,[one,one,{"kind":"read"}])
	expect(not r.finished and r.debug_state().frames[0].routes[0].test.children[2].holds[a] == 0.5, "duplicate samples")
	r.advance(0.5,[two,{"kind":"detail"}])
	expect(not r.finished, "two actors cannot share hold")
	r.advance(0.5,[two,{"kind":"read"},{"kind":"fall"}])
	expect(not r.finished, "not blocks")
	r.advance(0,[two,{"kind":"detail","status":"cancelled"}])
	expect(not r.finished, "cancel is not completion")
	r.advance(0,[two,{"kind":"read"}])
	expect(r.finished, "all, any, not, hold")
	w.routes = [Schema.route({"kind":"sequence","seconds":1,"children":[{"kind":"face"},{"kind":"voice"}]}, "@end")]
	r.start(b)
	r.advance(0, [{"kind":"face"},{"kind":"voice"}])
	r.advance(2, [{"kind":"voice"}])
	expect(not r.finished, "sequence step timeout")
	r.advance(0, [{"kind":"face"}])
	r.advance(0, [{"kind":"voice","spoken":false}])
	expect(not r.finished, "selection is not speech")
	r.advance(1, [{"kind":"voice","spoken":true}])
	expect(r.finished, "sequence retry")

func _stale() -> void:
	var b := Schema.blank()
	var w: Dictionary = b.acts[0].events[0]
	var second := Schema.act("B",b.roles)
	b.acts.append(second)
	w.effects = [{"kind":"recording","ref":"clip"}]
	w.routes = [route("auto",second.entry)]
	second.events[0].routes = [route("result","@end","jump","clip")]
	var r := play(b)
	var old := r.act_epoch
	var req = effects[0].request_id
	r.advance(0,[])
	expect(effects.back().kind == "cancel" and effects.back().request_id == req, "release old task")
	r.advance(1,[{"kind":"result","request_id":req,"ref":"clip"},{"kind":"result","act_epoch":old,"ref":"clip"}])
	expect(not r.finished, "reject old epoch and token")
	var before := r.act_epoch
	r.retry_act()
	r.advance(1,[{"kind":"result","act_epoch":before,"ref":"clip"}])
	expect(not r.finished, "same act, different generation")
	r.advance(1,[{"kind":"result","act_epoch":r.act_epoch,"ref":"clip","value":"success"}])
	expect(r.finished, "new feedback")

func _suspended_receipt() -> void:
	var b := Schema.blank()
	var part: Dictionary = b.acts[0]
	var w: Dictionary = part.events[0]
	w.effects = [{"kind":"npc", "ref":"pass"}]
	w.routes = [route("fall","aside","insert"),route("result","@end","jump","pass")]
	cue(part, "aside", [route("result","@fail","jump","pass"), route("face","@return")])
	var r := play(b)
	var receipt := {"kind":"result", "status":"success", "request_id":effects[0].request_id}
	r.advance(0.1,[{"kind":"fall"}])
	r.advance(5,[receipt])
	expect(not r.finished and r.event_id == "aside", "insert cannot consume suspended task")
	r.advance(1,[{"kind":"face"}])
	expect(r.event_id == w.id and r.elapsed == 0.1 and effects.size() == 1, "resume without duplicate requests")
	r.advance(0,[])
	expect(r.finished and r.result == "end", "owner receives completion after resume")

func _rules() -> void:
	var b := Schema.blank()
	var part: Dictionary = b.acts[0]
	b.variables = {"score":0}
	var rule := route("face", "count", "parallel")
	rule.limit = 2
	rule.cooldown = 2
	b.rules = [rule]
	cue(part,"count",[route("auto","@return")],[{"kind":"add","ref":"score","value":1}])
	part.events[0].routes = [Schema.route({"kind":"variable","ref":"score","op":">=","value":2}, "done")]
	cue(part,"done")
	var r := play(b)
	var face := [{"kind":"face"}]
	r.advance(0,face)
	r.advance(2,face)
	expect(r.variables.score == 1, "must leave before repeat")
	r.start(b)
	r.advance(0,face)
	r.advance(0.2,[])
	r.advance(0.1,face)
	expect(r.variables.score == 1, "cooldown")
	r.advance(1.7,face)
	expect(r.variables.score == 2 and r.event_id == part.entry, "same-tick snapshot")
	r.advance(1,[])
	r.advance(5,face)
	expect(r.event_id == "done" and r.variables.score == 2, "act registration survives jumps and honors limit")
	var goal := route("read")
	part.events[0].routes = [route("auto","done")]
	part.events.back().routes = [goal]
	r.start(b)
	r.advance(0,[{"kind":"read"}])
	r.advance(0,[])
	expect(not r.finished, "no historical pulse by default")
	goal.early = true
	r.start(b)
	r.advance(0,[{"kind":"read"}])
	r.advance(0,[])
	expect(r.finished, "explicit early completion")

func _debug() -> void:
	var b := Schema.blank()
	var goal := route("voice")
	b.variables = {"count":0}
	b.acts[0].events[0].routes = [goal]
	var r := play(b)
	expect(not r.force_route(goal.id) and not r.debug_set("count",2) and r.debug_state().is_empty(), "no production debug")
	r = play(b,true)
	r.paused = true
	r.advance(5,[{"kind":"voice"}])
	expect(not r.finished and r.elapsed == 0, "pause")
	expect(r.debug_set("count",2) and b.variables.count == 0, "temporary only")
	expect(r.force_route(goal.id) and r.assisted and r.coverage.is_empty() and r.trace.back().assisted, "forced not natural")
	r.start(b)
	r.advance(0,[{"kind":"voice"}])
	expect(not r.assisted and r.coverage.get(goal.id) == 1 and r.variables.count == 0, "clean restart")

func _director() -> void:
	var b:=Schema.blank()
	var first:Dictionary=b.acts[0]
	var other:=Schema.act("下幕",b.roles)
	b.acts.append(other)
	first.opening.patience=60
	other.opening.patience=90
	other.inherit=[{"field":"patience"}]
	var main:Dictionary=Schema.find(first.events,first.entry)
	main.seconds=2
	main.routes=[route("voice",other.entry)]
	var next:Dictionary=Schema.find(other.events,other.entry)
	next.seconds=1
	next.routes=[]
	var run:=play(b,true)
	run.advance(2.0-0.0000001,[])
	expect(run.patience==48,"deadline uses the same tolerance as timeout routes")
	run.advance(0.5000001,[])
	expect(is_equal_approx(run.patience,46.0),"one late penalty plus half second overdue")
	run.paused=true
	run.advance(30,[])
	expect(run.patience==46,"pause director")
	run.paused=false
	run.advance(0.5,[{"kind":"voice"}])
	expect(run.act_id==other.id and run.patience==44,"inherit remaining patience")
	run.advance(10,[])
	expect(run.finished and run.result=="fail" and run.patience==0,"director calls cut")
	run.retry_act()
	expect(not run.finished and run.patience==44,"retry restores opening balance")
	run.start(b,other.id)
	expect(run.patience==90,"direct rehearsal uses default")
	other.opening.erase("patience")
	run.start(b,other.id)
	run.advance(300,[])
	expect(not run.finished and run.patience<0,"legacy play does not opt in")

func _early_order() -> void:
	var b := Schema.blank()
	b.roles.append(Schema.role("B"))
	var a:Dictionary = b.acts[0]
	var first := {"kind":"voice","ref":"one","role":b.roles[0].id}
	var second := {"kind":"voice","ref":"two","role":b.roles[1].id}
	var go := {"kind":"door"}
	var ordered := {"kind":"sequence","seconds":1.0,"children":[first,second]}
	var goal := Schema.route(ordered,"@end")
	goal.early = true
	a.events[0].routes = [route("door","listen")]
	cue(a,"listen",[goal])
	var r := play(b,true)
	r.advance(0.1,[second])
	r.advance(0.1,[first,go])
	r.advance(0.1,[])
	r.advance(0.1,[])
	expect(not r.finished,"reverse order cannot advance on idle frames")
	r.advance(0.1,[second])
	expect(r.finished,"live second line continues early first line")
	r.start(b)
	r.advance(0.1,[first])
	r.advance(0.2,[second,go])
	r.advance(0,[])
	expect(r.finished,"complete early sequence ready on activation")
	r.start(b)
	r.advance(0.1,[first,second,go])
	r.advance(0.1,[])
	r.advance(0.1,[])
	expect(not r.finished,"simultaneous lines are not ordered")
	r.start(b)
	r.advance(0.1,[first])
	r.advance(1.1,[second,go])
	r.advance(0.1,[])
	r.advance(0.1,[])
	expect(not r.finished,"expired sequence cannot replay old lines")
	r.advance(0.1,[first])
	r.advance(1.0,[second])
	expect(r.finished,"retry boundary is inclusive")
	r.start(b)
	r.advance(0.1,[first])
	r.advance(0.8,[go])
	r.advance(0.3,[second])
	r.advance(0,[])
	expect(not r.finished,"idle time before entry counts")
	r.start(b)
	r.advance(0.1,[first])
	r.retry_act()
	r.advance(0.1,[go])
	r.advance(0.1,[second])
	expect(not r.finished,"retry discards partial early steps")
	goal.early = false
	r.start(b)
	r.advance(0.1,[first,go])
	r.advance(0.1,[second])
	expect(not r.finished,"early progress is opt-in")
	goal.early = true
	goal.when = {"kind":"sequence","children":[first,first]}
	r.start(b)
	r.advance(0.1,[first,go])
	r.advance(0.1,[])
	r.advance(0.1,[])
	expect(not r.finished,"same utterance cannot count twice")
	r.start(b)
	r.advance(0.1,[first])
	r.advance(0.1,[first,go])
	r.advance(0.1,[])
	expect(r.finished,"two equal utterances on separate ticks count")
	goal.when = {"kind":"all","children":[ordered,{"kind":"face"}]}
	r.start(b)
	r.advance(0.1,[first,{"kind":"face"}])
	r.advance(0.1,[second,go])
	r.advance(0.1,[])
	expect(not r.finished,"old face is not a live state")
	r.advance(0.1,[])
	r.advance(0.1,[{"kind":"face"}])
	expect(r.finished,"early ordered goal survives until live face")

func _early_isolation() -> void:
	var b := Schema.blank()
	b.roles.append(Schema.role("B"))
	var a:Dictionary = b.acts[0]
	var first := {"kind":"read","ref":"letter"}
	var second := {"kind":"voice","ref":"go","role":b.roles[1].id}
	var go := {"kind":"door"}
	var ordered := {"kind":"sequence","seconds":1.0,"children":[first,second]}
	var goal := Schema.route(ordered,"@end")
	goal.early = true
	a.events[0].routes = [route("door","listen")]
	var listen := cue(a,"listen",[goal,route("fall","aside","insert")])
	cue(a,"aside",[route("auto","@return")])
	var r := play(b,true)
	r.advance(0.1,[first,go])
	r.advance(0.1,[{"kind":"fall"}])
	r.advance(0.1,[second])
	r.advance(0.1,[])
	expect(not r.finished and r.event_id=="listen","insert pulses do not leak into main")
	r.advance(0.1,[{"kind":"voice","ref":"go","role":b.roles[0].id}])
	expect(not r.finished,"different actor cannot finish early sequence")
	r.advance(0.1,[second])
	expect(r.finished,"main retains own partial progress")
	var side := Schema.route(ordered,"applaud")
	side.early = true
	cue(a,"parallel",[side])
	cue(a,"applaud",[route("auto","@return")],[{"kind":"applause"}])
	a.events[0].routes.append(route("door","parallel","parallel"))
	listen.routes = [Schema.route({"kind":"each","children":[ordered,{"kind":"not","children":[{"kind":"face"}]}]},"@end")]
	listen.routes[0].early = true
	r.start(b)
	r.advance(0.1,[first,go])
	r.advance(0.1,[second,{"kind":"face"}])
	expect(not r.finished and effects.size()==1,"parallel lane advances without consuming main step")
	r.advance(0.1,[])
	expect(r.finished,"each keeps its sequence while live negation changes")
	var act2 := Schema.act("B",b.roles)
	b.acts.append(act2)
	act2.events[0].routes = [goal]
	a.events[0].routes = [route("door",act2.entry)]
	r.start(b)
	r.advance(0.1,[first])
	r.advance(0.1,[second,go])
	r.advance(0.1,[])
	expect(not r.finished and r.act_id==act2.id,"new act discards completed history")
	r.advance(0.1,[first])
	r.advance(0.1,[second])
	expect(r.finished,"new act accepts its own steps")

func _initialize() -> void:
	_early_isolation()
	_early_order()
	_director()
	_water()
	_arbitration()
	_interrupt()
	_conditions()
	_stale()
	_suspended_receipt()
	_rules()
	_debug()
	print("workshop_runner_check: %d checks, %d failures" % [checks, errors])
	quit(1 if errors else 0)
