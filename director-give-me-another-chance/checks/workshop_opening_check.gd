extends SceneTree
const Open = preload("res://workshop/core/opening.gd")
const Schema = preload("res://workshop/core/schema.gd")
var failed := 0
func verify(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		failed += 1
func _initialize() -> void:
	var b := Schema.blank()
	b.roles.append(Schema.role("侍者","npc"))
	var a: String = b.roles[0].id
	var p: String = b.roles[1].id
	var part := Schema.act("第二幕",b.roles)
	var cup := Open.default_item("Cup","blue",539)
	var other := Open.default_item("Cup","red",880)
	part.opening.props = [cup,other]
	var last: Dictionary = part.opening.duplicate(true)
	last.props[0].owner = a
	last.props[0].x = 1349
	last.actors[0].face = "joy"
	last.patience = 0
	var split:=part.duplicate(true)
	for row in split.opening.props: row.personal=true
	var first:=cup.duplicate(true)
	var second:=other.duplicate(true)
	first.personal=true
	second.personal=true
	Open._set_grips(first,[{"role":a,"hand":0}])
	Open._set_grips(second,[{"role":p,"hand":1}])
	var distractor:=other.duplicate(true)
	distractor.personal=true
	Open._set_grips(distractor,[{"role":a,"hand":0}])
	var past:={"actors":last.actors,"props":[],"private_items":{a:[first,distractor],p:[second]}}
	var copy:=past.duplicate(true)
	for dest in [a,p]:
		split.inherit=[{"role":dest,"field":"props","key":"blue","from":a},{"role":dest,"field":"props","key":"red","from":p}]
		for i in 2:
			var merged:=Open.resolve_for(split,past,dest)
			verify(merged.warnings.is_empty() and merged.stage.props[0].owner==dest and merged.stage.props[1].owner==dest and merged.stage.props[1].hand==1,"combined personal grips "+str(merged))
			var plan:=preload("res://workshop/runtime/understudy_items.gd").new().plan(split,past)
			verify(plan[dest].blue.owner==dest and plan[dest].red.owner==dest and plan[dest].red.hand==1,"substitute must use the same source selection")
			split.inherit.reverse()
		split.inherit.append({"role":dest,"field":"props","key":"red","from":a})
		var conflict:=Open.resolve_for(split,past,dest)
		verify(not conflict.warnings.is_empty() and conflict.stage.props==split.opening.props,"conflicting sources must restore defaults")
	verify(past==copy,"consumed or rewrote another actor's inventory")
	var out := Open.resolve(part,last)
	verify(out.stage.props[0].owner=="", "carried without permission")
	part.inherit = [{"field":"props","role":a},{"field":"face","role":a},{"field":"patience"}]
	out = Open.resolve(part,last)
	verify(out.stage.props.size()==2 and out.stage.props[0].owner==a and out.stage.props[0].x==539 and out.stage.props[1].owner=="", "duplicate cup or inherited old coordinates")
	verify(out.stage.actors[0].face=="joy" and out.stage.patience==0,"missing face or zero")
	cup.owner = a
	last.props[0].owner = ""
	verify(Open.resolve(part,last).stage.props[0].owner=="","forgot empty hand")
	verify(Open.resolve(part).stage.props[0].owner==a,"direct start changed default")
	cup.owner = ""
	last.props = [{"kind":"Crate","id":"case","grips":[{"role":a,"hand":0},{"role":p,"hand":1}]}]
	out = Open.resolve(part,last)
	verify(out.stage.props.size()==2 and not out.warnings.is_empty(),"partial carry accepted")
	part.inherit.append({"field":"props","role":p})
	out = Open.resolve(part,last)
	verify(out.stage.props.size()==3 and out.stage.props[2].grips.size()==2 and out.warnings.is_empty(),"shared item missing")
	verify(part.opening.props.size()==2 and part.opening.actors[0].face=="","template mutated")
	last.props=[cup.duplicate(true),other.duplicate(true)]
	last.props[0].owner=p
	last.props[1].owner=p
	last.props[1].hand=1
	part.inherit=[{"field":"props","role":a,"from":p,"key":"blue"},{"field":"props","role":p,"key":"red"}]
	out=Open.resolve(part,last)
	verify(out.stage.props[0].owner==a and out.stage.props[1].owner==p and out.stage.props[1].hand==1,"split items from a single actor")
	part.inherit[1].erase("key")
	out=Open.resolve(part,last)
	verify(out.stage.props[0].owner=="" and not out.warnings.is_empty(),"duplicate cross-actor inheritance")
	other.owner=a
	cup.owner=a
	verify(not Open.resolve(part).errors.is_empty(),"hand allocation conflict missed")
	print("Workshop opening: %d failures" % failed)
	quit(failed)
