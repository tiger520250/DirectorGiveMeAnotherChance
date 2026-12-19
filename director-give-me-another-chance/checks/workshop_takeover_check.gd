extends SceneTree
const House=preload("res://workshop/runtime/playhouse.tscn")
const S=preload("res://workshop/core/schema.gd")
var checks:=0
var failures:=0
func _initialize(): run.call_deferred()
func expect(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func settle(n:=5):
	for i in n: await physics_frame
func choose(h,key:String):
	var picker=h.moves.picker
	for i in picker.item_count:
		if picker.get_item_metadata(i)==[true,key]:
			picker.select(i)
			picker.item_selected.emit(i)
			return
	push_error("missing actor: "+key)
	failures+=1
func run():
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json")).book
	var h=House.instantiate()
	root.add_child(h)
	var error:String=h.launch(book,true)
	if error!="": push_error(error);quit(1);return
	var p=h.play
	var cast=p.ensemble
	p.stage.sound.enabled=false
	await settle(15)
	h._pause()
	await settle()
	var elapsed:float=p.runner.elapsed
	var item=p.items.glass
	var hand:int=item.guest_hand
	choose(h,"host")
	expect(h.moves.note.text.contains("递出") and h.moves.note.text.contains("打断"),"cannot anticipate interrupted delivery")
	expect(cast.jobs.has("host") and cast.notices.is_empty(),"selecting the role must not cancel a job")
	h.moves.direct.pressed.emit()
	await settle()
	expect(cast.manual=="host" and cast.jobs.is_empty() and p.stage.pointer.body==cast.actors.host,"manual host owns actor")
	expect(cast.notices.size()==1 and cast.notices[0].status=="interrupted" and cast.notices[0].ref=="glass","exactly one interruption for cup request")
	expect(p.runner.elapsed==elapsed and p.runner.event_id=="serve" and cast.owner(item)=="host" and item.guest_hand==hand,"pause keeps event and hand")
	h._pause()
	await settle()
	expect(p.runner.event_id=="leave" and not p.runner.finished,"interruption should dispatch on resume")
	expect(cast.manual=="host" and cast.owner(item)=="host" and not p.stage.props.offered_items.has(item),"stale offer survived switching actors")
	h._pause()
	# The lead can be borrowed by a recording while the user handles the NPC.
	var lead=cast.actors.visitor
	var clip={"duration":2.0,"rows":[[0.0,0,0,-100,500],[1.9,3,0]]}
	var partner=cast.actors.host
	var point:Vector2=partner.controls[1]
	p.stage.pointer.press(1,point)
	p.stage.pointer.move(1,point+Vector2(15,-40))
	expect(partner.held==1,"takeover drag was not established")
	cast.play_clip({"kind":"recording","role":"visitor","ref":"wave","request_id":600,"act_epoch":p.runner.act_epoch},clip)
	cast.tick(0.02)
	expect(cast.performances.has("visitor") and lead.held==0,"lead playback acquired hand")
	expect(partner.held==1,"lead recording stole the NPC drag")
	p.stage.pointer.release(1,point+Vector2(15,-40),false)
	choose(h,"visitor")
	expect(h.moves.note.text.contains("录制") and h.moves.note.text.contains("打断"),"cannot anticipate interrupted recording")
	h.moves.direct.pressed.emit()
	expect(not cast.performances.has("visitor") and lead.held<0 and p.stage.pointer.body==lead,"returning to lead left clip dragging the hand")
	expect(cast.notices.filter(func(row):return row.get("request_id")==600 and row.status=="interrupted").size()==1,"clip receipt missing")
	h._retry()
	await settle()
	expect(p.runner.event_id=="serve" and cast.jobs.has("host") and cast.manual=="" and cast.notices.is_empty(),"retry must start fresh")
	h.leave()
	await settle(14)
	# A single-actor show has no other role to switch to. A playing clip
	# must nevertheless be interruptible through the same preview controls.
	var solo:=S.blank("独角戏")
	var lead_id:String=solo.roles[0].id
	solo.assets=[{"id":"wave","kind":"recording","name":"招手","data":clip}]
	var first:Dictionary=solo.acts[0].events[0]
	first.effects=[{"kind":"recording","role":lead_id,"ref":"wave"}]
	first.routes=[S.route({"kind":"result","role":lead_id,"ref":"wave","value":"interrupted"},"@end"),S.route({"kind":"timeout","seconds":4},"@fail")]
	h=House.instantiate()
	root.add_child(h)
	error=h.launch(solo,true)
	if error!="": push_error(error);quit(1);return
	p=h.play
	p.stage.sound.enabled=false
	await settle(8)
	h._pause()
	h.debug_panel.show()
	await settle()
	var frozen:float=p.ensemble.performances[lead_id].time
	await settle(8)
	expect(p.ensemble.performances[lead_id].time==frozen and p.stage.body.held==0,"pause released the actor or advanced the clip")
	h._pause()
	await settle(6)
	expect(p.ensemble.performances[lead_id].time>frozen and p.stage.body.held==0,"playback lost grip on resume")
	h._pause()
	expect(h.moves.direct.is_visible_in_tree() and not h.moves.direct.disabled and p.stage.body.held==0,"solo recording cannot be taken over")
	h.moves.direct.pressed.emit()
	expect(p.stage.body.held<0 and p.ensemble.performances.is_empty() and p.runner.paused,"solo takeover did not release hand")
	h._pause()
	await settle()
	expect(p.runner.result=="end" and p.runner.assisted,"solo interruption branch was not evaluated on resume")
	h.leave()
	await settle(14)
	var mixed=book.duplicate(true)
	mixed.assets=solo.assets.duplicate(true)
	mixed.acts[0].events[0].effects=[{"kind":"recording","role":"visitor","ref":"wave"}]
	mixed.acts[0].events[0].routes=[S.route({"kind":"result","role":"visitor","ref":"wave","value":"success"},"@end"),S.route({"kind":"timeout","seconds":4},"@fail")]
	h=House.instantiate()
	root.add_child(h)
	error=h.launch(mixed,true)
	if error!="": push_error(error);quit(1);return
	p=h.play
	p.stage.sound.enabled=false
	await settle(8)
	h._pause()
	choose(h,"host")
	h.moves.direct.pressed.emit()
	expect(p.stage.body.held==0 and p.input_role()=="host","selecting NPC released unrelated lead recording")
	h._pause()
	await settle(132)
	expect(p.runner.result=="end" and p.stage.body.held<0 and p.ensemble.performances.is_empty(),"lead failed to finish naturally during takeover")
	h.leave()
	await settle(14)
	print("Workshop takeover: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
