extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const Condition=preload("res://workshop/runtime/conditions.gd")
const Pack=preload("res://workshop/core/package.gd")
const Host=preload("res://workshop/runtime/playhouse.tscn")
const Desk=preload("res://workshop/ui/workbench.gd")
var checks:=0
var errors:=0
func expect(ok:bool,why:String):
	checks+=1
	if not ok:
		push_error(why)
		errors+=1
func _initialize(): go.call_deferred()
func sample(c,rows:Array,dt:=0.016) -> bool:
	return c.evaluate({"facts":{"action":rows}},dt)
func settle():
	for i in 6: await process_frame
func go():
	var first:={"role":"a","ref":"one"}
	var target:={"role":"a","ref":"two"}
	var wrong:={"role":"a","ref":"other"}
	var partner:={"role":"b","ref":"other"}
	var spec:={"kind":"sequence","mistakes":1,"retry":false,"seconds":5.0,"children":[{"kind":"action","role":"a","ref":"one"},{"kind":"action","role":"a","ref":"two","seconds":0.25}]}
	var c=Condition.new(spec,{"a":true,"b":true})
	sample(c,[first])
	for i in 60: sample(c,[first,partner])
	expect(c.explain().step==1 and c.explain().misses==0,"holding previous pose or partner cost a mistake")
	for i in 60: sample(c,[wrong,wrong])
	expect(c.explain().step==1 and c.explain().misses==1,"held wrong state should count only once")
	sample(c,[target,wrong],0.15)
	expect(sample(c,[target,wrong],0.1),"valid target hold did not win")
	sample(c,[first]);sample(c,[wrong]);sample(c,[]);sample(c,[wrong])
	var loss:Dictionary=c.explain()
	expect(loss.locked and loss.failure=="mistakes" and loss.failed_step==1,"leaving and re-entering wrong pose did not lock")
	expect(not sample(c,[first]) and not sample(c,[target],0.5) and c.directions("a").is_empty(),"lock bypassed")
	var again:Dictionary=spec.duplicate(true)
	again.retry=true
	var d=Condition.new(again,{"a":true})
	sample(d,[first]);sample(d,[],5.01)
	expect(d.explain().failure=="step_timeout" and d.explain().step==0 and not d.explain().locked,"timeout retry state")
	sample(d,[first]);expect(sample(d,[target],5.0),"exact deadline rejected")
	var book:=S.blank()
	var part:Dictionary=book.acts[0]
	var event:Dictionary=part.events[0]
	var lead:String=book.roles[0].id
	var pair:={"kind":"sequence","children":[{"kind":"noise","role":lead},{"kind":"fall","role":lead}],"seconds":1.5,"mistakes":1,"retry":false}
	event.routes=[S.route(pair,"@end")]
	var loaded=S.decode(JSON.stringify(book))
	expect(loaded.has("book"),"reopen")
	var packed=Pack.pack_book(loaded.book)
	expect(packed.error=="","pack: "+packed.error)
	if packed.error!="": quit(1);return
	var restored=Pack.unpack_book(packed.bytes)
	expect(restored.error=="","unpack: "+restored.error)
	if restored.error!="": quit(1);return
	for n in [-1,2.2,1000,"2",true]:
		var bad:Dictionary=book.duplicate(true)
		bad.acts[0].events[0].routes[0].when.mistakes=n
		expect(Pack.pack_book(bad).error!="","accepted invalid count "+str(n))
		expect(not S.decode(JSON.stringify(bad)).has("book"),"opened malformed count "+str(n))
	var stage=Host.instantiate()
	root.add_child(stage)
	var err:String=stage.launch(restored.book,true)
	if err!="": push_error(err);quit(1);return
	stage.play.stage.sound.enabled=false
	stage.debug_panel.show()
	var runner=stage.play.runner
	runner.advance(0.01,[{"kind":"noise","role":lead,"spoken":true}])
	stage._process(0.3)
	expect(stage.info.text.contains("第2/2步") and stage.info.text.contains("剩 1.5 秒"),"missing live step: "+stage.info.text)
	runner.advance(1.51,[])
	stage._process(0.3)
	expect(stage.info.text.contains("第2步超时，本次不能重试"),"missing reason: "+stage.info.text)
	expect(stage._describe(loss).contains("第2步失误过多，本次不能重试"),"wrong lock explanation")
	runner.retry_act()
	runner.advance(0.01,[{"kind":"noise","role":lead,"spoken":true}]);runner.advance(0.2,[{"kind":"fall","role":lead}])
	expect(runner.finished,"retry act should reset locked attempts")
	stage.queue_free()
	await settle()
	var w=Desk.new()
	root.add_child(w)
	await settle()
	w.doc.commit(book.duplicate(true))
	await settle()
	w._clear(w.props)
	var draft:Dictionary=w.doc.book.duplicate(true)
	var selected:Dictionary=draft.acts[0].events[0]
	w._condition(draft,selected,selected.routes[0],selected.routes[0].when,0)
	var seen:=false
	for option in w.props.find_children("*","OptionButton",false,false):
		if option.get_item_text(0)=="从第一步重来":
			seen=true
			expect(option.selected==1,"did not restore retry choice")
			option.item_selected.emit(0)
			break
	expect(seen and w.doc.book.acts[0].events[0].routes[0].when.get("retry",true),"editing retry did not reach document")
	w.doc.undo()
	expect(not w.doc.book.acts[0].events[0].routes.is_empty() and not w.doc.book.acts[0].events[0].routes[0].when.get("retry",true),"cannot undo retry setting")
	w.queue_free()
	await settle()
	print("Sequence ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)
