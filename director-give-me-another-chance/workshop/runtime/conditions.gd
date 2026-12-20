@tool
extends RefCounted
## One instance per route (and per child). No mutable state is stored in the book.
const STATES := ["hand_prop", "close_to", "support", "area", "action", "face", "hold_prop", "lift_prop"]
const MOMENTS := ["bag","door","voice","noise","aside", "read", "detail", "take_prop", "fall", "result"]
const EPS := 0.000001

static func deadline_reached(elapsed:float,limit:float) -> bool:
	return limit>0 and elapsed+EPS>=limit

var spec: Dictionary
var children := []
var matched := false
var reason := "pending"
var deadline := false
var valid := true
var _holds := {}
var _step := 0
var _waiting := 0.0
var _misses := 0
var _locked := false
var _active_states:Dictionary={}
var _failure:=""
var _failed_step:=0
var _earned := false

func _init(condition: Dictionary, roles: Dictionary, depth := 0) -> void:
	spec = condition
	var kind: String = spec.get("kind", "")
	var role: String = spec.get("role", "")
	if role != "" and not roles.has(role):
		valid = false
		reason = "unbound_role"
	elif kind in ["all", "any", "not", "sequence", "each"]:
		var parts = spec.get("children", [])
		if depth >= 32 or not parts is Array or parts.is_empty() or (kind == "not" and parts.size() != 1):
			valid = false
			reason = "invalid_children"
			return
		for part in parts:
			if not part is Dictionary or not part.get("kind") is String:
				valid = false
				reason = "invalid_child"
				return
			var child = get_script().new(part, roles, depth + 1)
			children.append(child)
			if not child.valid:
				valid = false
				reason = child.reason
	elif kind not in STATES and kind not in MOMENTS and kind not in ["auto", "timeout", "show_timeout", "variable"]:
		valid = false
		reason = "unknown_condition"

# Before activation only instantaneous facts count. A sequence consumes each
# tick once, including gaps; its individual steps never replay prior pulses.
func observe(ctx: Dictionary, dt: float) -> void:
	if not valid or _earned: return
	if spec.kind in MOMENTS or spec.kind == "sequence":
		_earned = evaluate(ctx, dt)
	else:
		for child in children: child.observe(ctx, dt)

# A fresh lane owns its progress. Inserts cannot update a suspended lane.
func seed_from(source) -> void:
	_earned = source._earned
	_step = source._step
	_waiting = source._waiting
	_misses = source._misses
	_locked = source._locked
	_active_states = source._active_states.duplicate()
	_failure = source._failure
	_failed_step = source._failed_step
	matched = source.matched
	for i in children.size(): children[i].seed_from(source.children[i])

func evaluate(ctx: Dictionary, dt: float) -> bool:
	if not valid: return false
	deadline = false
	reason = "waiting"
	if _earned and ctx.get("early", false):
		matched = true
		reason = "matched"
		return true
	if ctx.get("observing", false) and spec.kind not in MOMENTS and spec.kind not in ["sequence", "all", "each", "any"]:
		matched = false
		return false
	var seconds := float(spec.get("seconds", 0.0))
	match spec.kind:
		"auto": matched = true
		"show_timeout":
			deadline = true
			matched = ctx.get("expired",false)
			reason = "show_timer"
		"timeout":
			deadline = true
			if seconds <= 0: seconds = ctx.seconds
			matched = deadline_reached(ctx.elapsed,seconds)
			reason = "timer" if seconds > 0 else "unlimited"
		"variable":
			var key = spec.get("ref", spec.get("key", ""))
			matched = ctx.variables.has(key) and _compare(ctx.variables[key], spec.get("value", true))
			reason = "comparison" if ctx.variables.has(key) else "missing_variable"
		"sequence": matched = _sequence(ctx, dt, seconds)
		"each":
			# Each child keeps its own completed result for this activation only.
			matched=true
			for child in children:
				if not child.matched: child.evaluate(ctx,dt)
				if not child.matched: matched=false
				if child.deadline: deadline=true
			if not matched: reason="pending_goals"
		"all", "any", "not":
			# Always tick every child, even when an earlier sibling is false.
			var count := 0
			var timed := 0
			for child in children:
				if child.evaluate(ctx, dt):
					count += 1
					if child.deadline: timed += 1
			match spec.kind:
				"not": matched = count == 0
				"all": matched = count == children.size()
				"any": matched = count > 0
			deadline = timed > 0 and (spec.kind == "all" or timed == count)
		_: matched = _facts(ctx, dt, seconds)
	if matched: reason = "matched"
	return matched

func _compare(actual: Variant, expected: Variant) -> bool:
	var op = spec.get("op", "==")
	var numeric := (actual is float or actual is int) and (expected is float or expected is int)
	if op in ["==", "!="]:
		var equal: bool = (numeric or typeof(actual) == typeof(expected)) and actual == expected
		return equal if op == "==" else not equal
	if not numeric: return false
	match op:
		">": return actual > expected
		">=": return actual >= expected
		"<": return actual < expected
		"<=": return actual <= expected
	return false

func _accept(f: Dictionary) -> bool:
	for field in ["role", "ref", "target_role"]:
		if spec.get(field, "") != "" and spec[field] != f.get(field): return false
	if spec.has("value") and not (spec.kind=="read" and spec.value==""):
		return _compare(f.get("value", f.get("status")), spec.value)
	if spec.kind in ["bag","door", "result", "detail", "read"]:
		return f.get("status", f.get("value", "success")) in [true, "success", "completed", "done", "ok"]
	return true

# 同一句可以匹配多个素材；本事件已有专门接法时不走兜底。
func accepts_phrase(actor:String, refs:Array) -> bool:
	if spec.kind=="voice" and spec.get("role","") in ["",actor]:
		return spec.get("ref","")=="" or spec.ref in refs
	if spec.kind!="not":
		for child in children:
			if child.accepts_phrase(actor,refs): return true
	return false

func _facts(ctx: Dictionary, dt: float, seconds: float) -> bool:
	var rows: Array = ctx.facts.get(spec.kind, [])
	var next := {}
	var ready := false
	for f in rows:
		if not _accept(f): continue
		if spec.kind=="aside" and ctx.get("branches",[]).any(func(branch): return branch.test.accepts_phrase(f.role,f.refs)): continue
		if seconds <= 0 or spec.kind not in STATES: return true
		# Duplicate samples in a tick never add extra time. Missing actors reset.
		var actor = f.get("role", "")
		next[actor] = _holds.get(actor, 0.0) + dt
		if next[actor] + EPS >= seconds: ready = true
	_holds = next
	if not next.is_empty(): reason = "holding"
	return ready

# At most one step per sample; seconds bounds the gap between steps.
# Optional mistakes counts wrong references of the expected kind and actor.
func _sequence(ctx: Dictionary, dt: float, seconds: float) -> bool:
	if _locked:
		reason = "sequence_failed"
		return false
	if _step > 0:
		_waiting += dt
		if seconds > 0 and _waiting > seconds + EPS:
			_restart("step_timeout")
			reason = "step_timeout"
			if _locked: return false
	var child = children[_step]
	var wrong:=false
	if spec.has("mistakes"):
		# Only a newly entered state can cost an attempt. Remember poses even
		# before step one so holding the previous correct pose isn't a miss.
		var current:={}
		var correct:=false
		for kind in STATES:
			for fact in ctx.facts.get(kind,[]):
				var key:=[kind,fact.get("role",""),fact.get("ref",""),fact.get("target_role",""),fact.get("value",null)]
				current[key]=true
				if kind!=child.spec.kind or child.spec.get("role","") not in ["",fact.get("role")]: continue
				if child._accept(fact): correct=true
				elif not _active_states.has(key): wrong=true
		_active_states=current
		if correct: wrong=false
		if child.spec.kind in MOMENTS:
			for fact in ctx.facts.get(child.spec.kind,[]):
				if child.spec.get("role","") in ["",fact.get("role")] and not child._accept(fact):
					wrong=true
					break
	if child.evaluate(ctx, dt):
		_failure=""
		_step += 1
		_waiting = 0.0
		if _step == children.size():
			# Reset clears both the sequence and its children. Preserve this tick's tie-break classification.
			var timed: bool = child.deadline
			_reset()
			deadline = timed
			return true
	elif _step > 0 and wrong:
		_misses += 1
		if _misses > int(spec.mistakes): _restart("mistakes")
	return false

func _restart(cause:String) -> void:
	var at:=_step
	_reset()
	_failure=cause
	_failed_step=at
	_locked = not spec.get("retry", true)

func _reset() -> void:
	matched = false
	deadline = false
	reason = "pending"
	_step = 0
	_waiting = 0.0
	_misses = 0
	_locked = false
	_active_states.clear()
	_failure=""
	_failed_step=0
	_holds.clear()
	for child in children: child._reset()

# 只暴露当前可执行的正向目标；替演不能推进步骤或写入达标计时。
func directions(role:String,guide:=false) -> Array:
	if _locked: return []
	match spec.kind:
		"sequence": return children[_step].directions(role,guide) if _step<children.size() else []
		"not": return []
		"all","each","any":
			var rows:=[]
			for child in children:
				if spec.kind=="each" and child.matched: continue
				var next:Array=child.directions(role,guide)
				rows.append_array(next)
				if spec.kind=="any" and not next.is_empty(): break
			return rows
	if spec.kind in ["door","bag","detail"] and spec.get("value","completed")=="cancelled": return []
	if (spec.get("role","")==role or (guide and spec.kind=="face" and spec.get("role","")=="")) and spec.kind in ["door","bag","detail","area","action","face","voice","read","lift_prop","hold_prop","take_prop"]:
		var row := {"kind":spec.kind,"ref":spec.get("ref",""),"step":get_instance_id()}
		if spec.has("game"): row.game=spec.game
		return [row]
	return []

func explain() -> Dictionary:
	var info := {"condition": spec.duplicate(true), "matched": matched, "reason": reason}
	if not _holds.is_empty(): info.holds = _holds.duplicate()
	if spec.get("kind") == "sequence":
		info.step = _step
		info.waiting = _waiting
		info.misses = _misses
		info.locked = _locked
		info.failure = _failure
		info.failed_step = _failed_step
	if not children.is_empty():
		info.children = []
		for child in children: info.children.append(child.explain())
	return info
