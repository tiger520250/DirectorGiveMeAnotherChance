@tool
extends RefCounted
## One advance = one simultaneous sample. Entry effects run immediately, but new
## events never consume the sample that activated them (including auto cycles).
const Condition = preload("res://workshop/runtime/conditions.gd")
const MAX_LANES := 64
const MAX_DEPTH := 32
const MAX_TRACE := 1024

signal effect_requested(effect: Dictionary)
signal act_changed(act_id: String)
signal ended(result: String)

var act_id := ""
var event_id := ""
var elapsed := 0.0
var total_elapsed := 0.0
var show_limit := 0.0
var _entry_elapsed := 0.0
var time_up := false

func seconds_left() -> float:
	return maxf(0.0,show_limit-total_elapsed)
# -1 表示本幕未启用。重试保留入幕时的值，而非失败时的值。
var patience := -1.0
var _entry_patience := -1.0
var entering_from_act := false
var act_epoch := 0
var finished := true
var result := ""
var winners := []
var trace := []
var variables := {}
var paused := false
# The host waits for the final pose; a local show waits for the curtain.
var before_transition := Callable()
var _transition := {}

func resume_transition() -> void:
	if _transition.is_empty() or finished or _busy: return
	var next:=_transition
	_transition={}
	paused=false
	_open(next.act,next.event,next.carry)
var assisted := false
var coverage := {}
var assisted_routes := {}

var _preview: bool
var _busy := false
# Collect only actor-control requests for this tick. Non-actor effects and the
# existing branch semantics (including same-tick applause) keep their order.
var _collect_actor_jobs:=false
var _actor_jobs:Array[Dictionary]=[]
var _book: Dictionary
var _roles := {}
var _acts := {}
var _events := {}
var _owners := {}
var _observers := {}
var terminal_route := ""
var _initial := {}
var _pending := {}
var _serial := 0
var _rules: Dictionary
# Each lane owns a stack of activations. Lane 0 is the main performance.
var _lanes := {}

func _init(preview := false) -> void:
	_preview = preview

func start(book: Dictionary, act_id := "", event_id := "") -> void:
	if _busy: return
	_busy = true
	_dispose()
	_book = book.duplicate(true)
	_observers.clear()
	_roles.clear()
	_acts.clear()
	_events.clear()
	_owners.clear()
	self.act_id = ""
	self.event_id = ""
	elapsed = 0.0
	total_elapsed = 0.0
	show_limit = float(book.get("show_seconds",0))
	time_up = false
	finished = false
	assisted = false
	paused = false
	_transition={}
	result = ""
	terminal_route = ""
	winners=[]
	trace = []
	coverage = {}
	assisted_routes = {}
	variables = {}
	for role in _book.get("roles", []): _roles[role.id] = true
	for part in _book.get("acts", []):
		_acts[part.id] = part
		for cue in part.events:
			_events[cue.id] = cue
			_owners[cue.id] = part.id
	if act_id == "": act_id = _owners.get(event_id, _book.get("entry", ""))
	if event_id == "": event_id = _acts.get(act_id, {}).get("entry", "")
	if not _acts.has(act_id) or _owners.get(event_id) != act_id:
		_log("invalid_entry", {"target":event_id})
		_finish("fail")
	else:
		_open(act_id, event_id, {})
	_busy = false

func _open(key: String, target: String, carry: Dictionary, retry := false) -> void:
	if retry: total_elapsed=_entry_elapsed
	else: _entry_elapsed=total_elapsed
	time_up=false
	entering_from_act = act_id!="" and act_id!=key
	_dispose()
	terminal_route = ""
	act_epoch += 1
	act_id = key
	event_id = target
	elapsed = 0.0
	_observers.clear()
	variables = _book.get("variables", {}).duplicate(true)
	variables.merge(carry.duplicate(true), true)
	_initial = carry
	var part: Dictionary = _acts[key]
	if not retry:
		var initial := float(part.get("opening",{}).get("patience",0))
		_entry_patience = initial if initial>0 else -1.0
		if entering_from_act and patience>=0:
			for rule in part.get("inherit",[]):
				if rule.get("field")=="patience": _entry_patience=patience
	patience=_entry_patience
	var active_rules:Array=part.get("rules",[]).duplicate()
	for base in _book.get("rules",[]):
		if not base is Dictionary or not base.get("by_act",{}) is Dictionary or not base.get("to") is String: continue
		var dest=base.get("by_act",{}).get(key,base.to)
		if not dest is String: continue
		if dest=="": continue
		var local:Dictionary=base.duplicate(false)
		local.to=dest
		active_rules.append(local)
	for cue in part.events:
		for route in cue.get("routes", []):
			if _early(route):
				_observers[cue.id] = _branches(cue)
				break
	_rules = _frame({"id":"@rules", "routes":active_rules})
	_lanes[0] = []
	_log("act", {"inherited":carry.keys()})
	act_changed.emit(key)
	_enter(0, target)

func _early(route: Variant) -> bool:
	return route is Dictionary and route.get("when") is Dictionary and route.get("early", route.when.get("early", false))

func _branches(cue: Dictionary) -> Array:
	var branches := []
	for route in cue.get("routes", []):
		if not route is Dictionary or not route.has_all(["id", "to", "when"]) or not route.when is Dictionary:
			_log("invalid_rule")
			continue
		var condition := Condition.new(route.when, _roles)
		branches.append({"route":route, "test":condition, "count":0, "latched":false,
			"ready_at":0.0, "blocked":"", "order":branches.size()})
	return branches

func _frame(cue: Dictionary) -> Dictionary:
	_serial += 1
	var branches := _branches(cue)
	if _observers.has(cue.id):
		for branch in branches:
			if _early(branch.route): branch.test.seed_from(_observers[cue.id][branch.order].test)
	var tracks := []
	for item in cue.get("timeline", []):
		if item is Dictionary and item.get("effect", item) is Dictionary and item.get("effect", item).has("kind"):
			tracks.append({"at":item.get("at", 0.0), "effect":item.get("effect", item), "order":tracks.size()})
	tracks.sort_custom(func(a, b): return a.order < b.order if a.at == b.at else a.at < b.at)
	return {"id":cue.id, "instance":_serial, "time":0.0, "seconds":cue.get("seconds", 0.0),
		"branches":branches, "tracks":tracks, "index":0, "receipts":[]}

func _enter(lane: int, key: String, previous := {}, fork := false, priority:=0.0, origin:=0, order:=0) -> void:
	var cue: Dictionary = _events[key]
	var frame := _frame(cue)
	frame.priority=priority
	frame.origin=origin
	frame.route_order=order
	frame.scope = cue.get("scope", "")
	frame.locals = cue.get("locals", {}).duplicate()
	if frame.scope != "" and previous.get("scope") == frame.scope:
		frame.locals = previous.locals.duplicate() if fork else previous.locals
	_lanes[lane].append(frame)
	_sync()
	_log("enter", {"lane":lane, "source":key, "instance":frame.instance})
	for effect in cue.get("effects", []): _effect(frame, effect)
	_timeline(frame)

var remote_events: Array = []
func active_events() -> Array:
	if not remote_events.is_empty(): return remote_events.duplicate()
	var result := []
	for stack in _lanes.values():
		if not stack.is_empty(): result.append(stack.back().id)
	return result

# 只读当前正在演的事件。被插入剧情挂起的主线、全局旁观规则不指挥演员。
func directions(role:String,guide:=false) -> Dictionary:
	var result:={}
	if finished: return result
	for stack in _lanes.values():
		if stack.is_empty(): continue
		var frame:Dictionary=stack.back()
		var priority:=-INF
		var selected:=[]
		for branch in frame.branches:
			var r:Dictionary=branch.route
			if r.to=="@fail" or branch.latched or frame.time<branch.ready_at: continue
			if r.get("limit",1)>0 and branch.count>=r.get("limit",1): continue
			if r.get("priority",0)<=priority: continue
			var rows:Array=branch.test.directions(role,guide)
			if rows.is_empty(): continue
			selected=rows
			priority=r.get("priority",0)
		for spec in selected:
			if not result.has(spec.kind):
				result[spec.kind]={"id":spec.get("ref",""),"instance":frame.instance,"step":spec.step}
				if spec.has("game"): result[spec.kind].game=spec.game
	return result

func personal_progress(role:String) -> Vector2i:
	if finished or not _lanes.has(0) or _lanes[0].is_empty(): return Vector2i.ZERO
	var frame:Dictionary=_lanes[0].back()
	# Alternative branches do not form one checklist. Show only a single explicit group.
	var progress:=Vector2i.ZERO
	for branch in frame.branches:
		if branch.test.spec.kind!="each": continue
		var tally:=Vector2i.ZERO
		for test in branch.test.children:
			if test.spec.get("role","")!=role: continue
			tally.y+=1
			if test.matched: tally.x+=1
		if tally.y==0: continue
		if progress.y!=0: return Vector2i.ZERO
		progress=tally
	return progress

func _sync() -> void:
	var top: Dictionary = _lanes[0].back()
	event_id = top.id
	elapsed = top.time

func advance(dt: float, facts: Array, real_dt: float = -1.0, race_result:Dictionary = {}) -> void:
	if _busy or finished or not _transition.is_empty() or (_preview and paused) or dt < 0 or not is_finite(dt): return
	_busy = true
	# 演员和事件可以在特写中放慢，整场限时按实际演出秒数计算。
	var clock_step:=real_dt if real_dt>=0.0 and is_finite(real_dt) and show_limit>0 else dt
	if show_limit>0 and clock_step>seconds_left():
		dt*=seconds_left()/clock_step
		clock_step=seconds_left()
	total_elapsed += clock_step
	var expired:=Condition.deadline_reached(total_elapsed,show_limit)
	if expired: total_elapsed=show_limit
	if not race_result.is_empty():
		time_up=expired and race_result.result=="fail"
		_finish(race_result.result,race_result.winners)
		_busy=false
		return
	var sample := _sample(facts)
	var parallel := []
	var choices := {}
	var active := []
	for lane in _lanes:
		var frame: Dictionary = _lanes[lane].back()
		var before:float=frame.time
		frame.time += dt
		if lane==0 and patience>0:
			var limit:=float(frame.seconds)
			if Condition.deadline_reached(frame.time,limit):
				if not frame.get("charged",false):
					frame.charged=true
					patience=maxf(0,patience-12.0)
					_log("late",{"patience":patience})
				patience=maxf(0,patience-4.0*maxf(0.0,frame.time-maxf(before,limit)))
		active.append(frame)
		# A callback belongs to one activation, even while an insert suspends it.
		var local := sample
		if not frame.receipts.is_empty():
			local = sample.duplicate()
			local["result"] = sample.get("result", []) + frame.receipts
			frame.receipts.clear()
		_evaluate(frame, lane, local, dt, parallel, choices)
	_rules.time += dt
	_evaluate(_rules, 0, sample, dt, parallel, choices)
	_sync()
	# All guards observed the same variables; effects become visible next tick.
	_collect_actor_jobs=true
	for frame in active: _timeline(frame)
	if not _observers.is_empty(): _remember(sample, dt)
	var epoch := act_epoch
	parallel.sort_custom(_before)
	for pick in parallel:
		_commit(pick)
		if finished or act_epoch != epoch: break
	for lane in choices:
		if finished or act_epoch != epoch or not _transition.is_empty(): break
		_commit(choices[lane])
	if not finished and expired:
		time_up=true
		_log("show_timeout")
		_finish("fail")
	if not finished and patience==0:
		_log("director_cut")
		_finish("fail")
	_collect_actor_jobs=false
	_dispatch_actor_jobs()
	_busy = false

func _evaluate(frame: Dictionary, lane: int, sample: Dictionary, dt: float, parallel: Array, choices: Dictionary) -> void:
	var visible := variables
	if not frame.get("locals",{}).is_empty():
		visible = variables.duplicate()
		visible.merge(frame.locals,true)
	var ctx := {"facts":sample, "branches":frame.branches, "variables":visible,
		"elapsed":frame.time, "seconds":frame.seconds, "expired":Condition.deadline_reached(total_elapsed,show_limit)}
	for branch in frame.branches:
		var r: Dictionary = branch.route
		var limit := int(r.get("limit", 1))
		if limit > 0 and branch.count >= limit:
			branch.blocked = "limit"
			continue
		ctx.early = _early(r) and branch.count == 0
		var ok: bool = branch.test.evaluate(ctx, dt)
		branch.blocked = ""
		if not ok:
			branch.latched = false
			continue
		if branch.latched or frame.time + Condition.EPS < branch.ready_at:
			branch.blocked = "held" if branch.latched else "cooldown"
			continue
		var pick := {"branch":branch, "frame":frame, "lane":lane, "order":frame.instance,
			"priority":r.get("priority", 0), "timeout":branch.test.deadline}
		if r.get("mode", "jump") == "parallel":
			parallel.append(pick)
		elif not choices.has(lane) or _before(pick, choices[lane]):
			choices[lane] = pick

func _before(a: Dictionary, b: Dictionary) -> bool:
	if a.priority != b.priority: return a.priority > b.priority
	if a.timeout != b.timeout: return b.timeout
	if a.order != b.order: return a.order > b.order
	return a.branch.order < b.branch.order

func _commit(pick: Dictionary, forced := false) -> void:
	var branch: Dictionary = pick.branch
	var r: Dictionary = branch.route
	var lane: int = pick.lane
	var target: String = r.to
	var mode: String = r.get("mode", "jump")
	branch.latched = true
	branch.count += 1
	branch.ready_at = pick.frame.time + maxf(0.0, r.get("cooldown", 0.0))
	_log("route", {"source":pick.frame.id, "lane":lane, "id":r.id, "to":target,
		"mode":mode, "forced":forced, "priority":r.get("priority", 0)})
	if not assisted: coverage[r.id] = coverage.get(r.id, 0) + 1
	else: assisted_routes[r.id] = assisted_routes.get(r.id, 0) + 1
	if target in ["@end", "@fail", "@return"]:
		if mode == "parallel": return
		if target == "@return" and _lanes[lane].size() > 1:
			_release(_lanes[lane].pop_back())
			_sync()
			_log("resume", {"lane":lane, "source":_lanes[lane].back().id})
		elif lane != 0:
			for frame in _lanes[lane]: _release(frame)
			_lanes.erase(lane)
		else:
			terminal_route = r.id
			_finish("fail" if target == "@fail" else "end", r.get("winners",[]))
		return
	if not _events.has(target) or mode not in ["jump", "insert", "parallel"]:
		_log("invalid_route", {"id":r.id})
		_finish("fail")
		return
	var dest: String = _owners[target]
	if dest != act_id:
		if mode != "jump" or lane != 0:
			_log("invalid_cross_act", {"id":r.id})
			return
		var carry := {}
		for field in _acts[dest].get("inherit", []):
			if field is Dictionary and field.get("field") == "variable" and variables.has(field.get("key")):
				carry[field.key] = variables[field.key]
		if not forced and before_transition.is_valid() and before_transition.call(_acts[dest]):
			_transition={"act":dest,"event":target,"carry":carry}
			paused=true
			_actor_jobs.clear()
			return
		_open(dest, target, carry)
		return
	if mode == "parallel":
		if _lanes.size() >= MAX_LANES:
			_log("lane_limit")
			return
		_serial += 1
		lane = _serial
		_lanes[lane] = []
	elif mode == "insert":
		if _lanes[lane].size() >= MAX_DEPTH:
			_log("insert_limit")
			return
	else:
		_release(_lanes[lane].pop_back())
	_enter(lane, target, pick.frame, mode != "jump",float(r.get("priority",0)),pick.frame.instance,branch.order)

# Untagged facts are synchronous observations. Deferred callbacks must echo
# request_id (or at least act_epoch for external observations).
func _sample(facts: Array) -> Dictionary:
	var sample := {}
	for raw in facts:
		if not raw is Dictionary or not raw.get("kind") is String: continue
		if raw.get("act_id", act_id) != act_id or raw.get("act_epoch", act_epoch) != act_epoch:
			_log("stale_fact")
			continue
		var kind: String = raw.kind
		if not raw.get("matched", true): continue
		if kind in Condition.MOMENTS and raw.get("opening", false): continue
		if kind in ["aside","noise"] and (not raw.get("spoken",false) or not raw.get("role") is String): continue
		if kind=="aside" and not raw.get("refs") is Array: continue
		if kind == "voice" and (not raw.get("spoken", true) or raw.get("status", "spoken") != "spoken"): continue
		if kind == "take_prop" and not raw.get("taken", true): continue
		var f: Dictionary = raw
		if raw.has("request_id"):
			var token = raw.request_id
			var request: Dictionary = _pending.get(token, {}).get("effect", {})
			if request.is_empty() or raw.get("event_id", request.event_id) != request.event_id:
				_log("stale_request", {"request_id":token})
				continue
			f = raw.duplicate(true)
			for key in ["role", "ref"]:
				if request.has(key) and not f.has(key): f[key] = request[key]
			if kind == "result":
				var status = f.get("status", f.get("value"))
				if status in ["started", "pending", "running"]: continue
				var owner:Dictionary=_pending[token].owner
				owner.receipts.append(f)
				owner.last_task={"role":request.get("role",""),"status":status,"target":request.get("target_role","")}
				_pending.erase(token)
				_log("receipt", {"request_id":token, "status":status})
				continue
		elif raw.has("event_id") and raw.event_id != event_id:
			continue
		if not sample.has(kind): sample[kind] = []
		sample[kind].append(f)
	return sample

# Keep bounded per-condition progress, not a growing replay of the whole act.
func _remember(sample: Dictionary, dt: float) -> void:
	var pulses := {}
	for kind in sample:
		if kind not in Condition.MOMENTS: continue
		for f in sample[kind]:
			if f.has("request_id"): continue
			if not pulses.has(kind): pulses[kind] = []
			pulses[kind].append(f)
	for branches in _observers.values():
		var ctx := {"facts":pulses, "branches":branches, "observing":true}
		for branch in branches:
			if _early(branch.route): branch.test.observe(ctx, dt)

func _effect(frame: Dictionary, raw: Dictionary) -> void:
	var effect := raw.duplicate(true)
	if effect.kind in ["set", "add"]:
		var key: String = effect.get("ref", effect.get("key", ""))
		var value = effect.get("value")
		if key == "":
			_log("missing_variable")
			return
		if effect.kind == "add":
			var old = frame.locals.get(key, variables.get(key, 0))
			if not (old is float or old is int) or not (value is float or value is int):
				_log("invalid_add", {"ref":key})
				return
			value += old
		if frame.locals.has(key): frame.locals[key] = value
		else: variables[key] = value
		_log("variable", {"ref":key, "source":frame.id})
		return
	_serial += 1
	effect.act_epoch = act_epoch
	effect.act_id = act_id
	effect.event_id = frame.id
	effect.instance = frame.instance
	effect.request_id = _serial
	if effect.kind in ["npc", "recording"] or effect.get("wait", false):
		_pending[_serial] = {"effect":effect.duplicate(true), "owner":frame}
	if _collect_actor_jobs and effect.kind in ["npc","recording"]:
		_pending[_serial].queued=true
		_actor_jobs.append({"token":_serial,"priority":frame.priority,"origin":frame.origin,"order":frame.route_order})
		return
	_emit_effect(effect)

func _emit_effect(effect:Dictionary) -> void:
	_log("effect", {"effect":effect.kind, "source":effect.event_id, "request_id":effect.request_id})
	effect_requested.emit(effect)

func _dispatch_actor_jobs() -> void:
	if _actor_jobs.is_empty(): return
	_actor_jobs.sort_custom(func(a,b):
		if a.priority!=b.priority: return a.priority>b.priority
		if a.origin!=b.origin: return a.origin<b.origin
		if a.order!=b.order: return a.order<b.order
		return a.token<b.token)
	for job in _actor_jobs:
		# Exiting an event on its last timeline beat removes the pending token.
		if not _pending.has(job.token): continue
		var record:Dictionary=_pending[job.token]
		record.erase("queued")
		_emit_effect(record.effect.duplicate(true))
	_actor_jobs.clear()

# Timeline rows: {at: seconds, effect: {...}} or {at: seconds, kind: ...}.
func _timeline(frame: Dictionary) -> void:
	while frame.index < frame.tracks.size():
		var item: Dictionary = frame.tracks[frame.index]
		if item.get("at", 0.0) > frame.time + Condition.EPS: break
		frame.index += 1
		_effect(frame, item.effect)

func _release(frame: Dictionary) -> void:
	for token in _pending.keys():
		var task: Dictionary = _pending[token].effect
		if task.instance != frame.instance: continue
		var queued:bool=_pending[token].get("queued",false)
		_pending.erase(token)
		if queued: continue
		_log("cancel", {"source":frame.id, "request_id":token})
		task.kind = "cancel"
		effect_requested.emit(task)

func _dispose() -> void:
	for stack in _lanes.values():
		for frame in stack: _release(frame)
	_lanes.clear()

func _finish(outcome: String, recipients: Array = []) -> void:
	winners=recipients.duplicate() if outcome=="end" else []
	finished = true
	result = outcome
	_dispose()
	_log("ended", {"result":result, "winners":winners.duplicate(), "assisted":assisted})
	ended.emit(result)

func _log(kind: String, fields := {}) -> void:
	var row := {"kind":kind, "act_id":act_id, "act_epoch":act_epoch, "event_id":event_id, "time":total_elapsed}
	row.merge(fields)
	if trace.size() >= MAX_TRACE: trace.pop_front()
	trace.append(row)

func retry_act() -> void:
	if _busy or not _acts.has(act_id): return
	_busy = true
	finished = false
	result = ""
	winners=[]
	_open(act_id, _acts[act_id].entry, _initial, true)
	_busy = false

# Debug commands are opt-in at construction, never enabled by book data.
func inspect_frames() -> Array:
	if _busy: return []
	var frames := []
	if not finished:
		for lane in _lanes:
			for frame in _lanes[lane]:
				frames.append(_describe(frame, lane, frame.instance != _lanes[lane].back().instance))
		frames.append(_describe(_rules, 0, false))
	return frames

func debug_state() -> Dictionary:
	if not _preview or _busy: return {}
	var frames := inspect_frames()
	return {"frames":frames, "variables":variables.duplicate(true), "assisted":assisted,
		"show_limit":show_limit,"time_up":time_up,"patience":patience, "paused":paused, "coverage":coverage.duplicate(), "total_elapsed":total_elapsed}

func _describe(frame: Dictionary, lane: int, suspended: bool) -> Dictionary:
	var rows := []
	for branch in frame.branches:
		rows.append({"id":branch.route.id, "count":branch.count, "blocked":branch.blocked,
			"cooldown":maxf(0, branch.ready_at - frame.time), "test":branch.test.explain()})
	return {"event_id":frame.id, "lane":lane, "elapsed":frame.time, "suspended":suspended, "routes":rows,
		"priority":frame.get("priority",0),"last_task":frame.get("last_task",{}).duplicate()}

func debug_set(key: String, value: Variant) -> bool:
	if not _preview or finished or _busy or not variables.has(key): return false
	variables[key] = value
	assisted = true
	_log("override", {"ref":key})
	return true

func force_route(id: String) -> bool:
	if not _preview or finished or _busy: return false
	for lane in _lanes.keys():
		var frames := [_lanes[lane].back()]
		if lane == 0: frames.append(_rules)
		for frame in frames:
			for branch in frame.branches:
				if branch.route.id == id:
					_busy = true
					assisted = true
					_commit({"branch":branch, "frame":frame, "lane":lane}, true)
					_busy = false
					return true
	return false
