extends SceneTree
const E=preload("res://workshop/core/structure_edit.gd")
const S=preload("res://workshop/core/schema.gd")
const Pack=preload("res://workshop/core/package.gd")
const Desk=preload("res://workshop/ui/workbench.gd")
const F=preload("res://workshop/core/fragments.gd")
var checks:=0
var failed:=0
func expect(ok:bool,why:String):
	checks+=1
	if not ok:
		failed+=1
		push_error(why)
func _initialize(): run.call_deferred()
func tap(root_node:Control,label:String) -> bool:
	for btn in root_node.find_children("*","Button",true,false):
		if btn.text==label and not btn.disabled:
			btn.pressed.emit()
			return true
	return false
func run():
	var b:=S.blank("收拾舞台")
	var first:Dictionary=b.acts[0]
	var middle:=S.act("转场",b.roles)
	var last:=S.act("谢幕",b.roles)
	b.acts.append_array([middle,last])
	first.events[0].routes=[S.route({"kind":"auto"},middle.entry)]
	middle.events[0].routes=[S.route({"kind":"auto"},last.entry)]
	last.events[0].routes=[S.route({"kind":"auto"},"@end")]
	var route:=S.route({"kind":"fall","role":b.roles[0].id},middle.entry)
	route.by_act={middle.id:middle.entry}
	b.rules.append(route)
	var original:=b.duplicate(true)
	var draft:=E.reorder(b,"act",first.id,first.id,1)
	expect(draft.acts[1].id==b.entry and draft.entry==b.entry,"reorder changed entry")
	var cut:=E.drop_act(b,middle.id,last.id)
	expect(cut.error=="",cut.error)
	if cut.error=="":
		expect(cut.book.acts[0].events[0].routes[0].to==last.entry and cut.book.rules[0].to==last.entry and cut.book.rules[0].by_act.is_empty(),"incoming routes")
		expect(Pack.pack_book(cut.book).error=="","cannot share after deletion")
	expect(b==original,"source mutated")
	b.assets=[{"kind":"line","id":"secret","name":"密语","data":{"words":["好"],"events":[middle.entry]}}]
	expect(E.drop_act(b,middle.id,last.id).error.contains("密语"),"deleted scope exposes private line")
	b.assets.clear()
	var sc:Dictionary={"name":"窗前","id":"window"}
	first.scenes.append(sc)
	var extra:=S.event(sc.id,"开窗")
	extra.routes=[S.route({"kind":"auto"},middle.entry)]
	first.events.append(extra)
	first.events[0].routes[0].to=extra.id
	var merge:=E.merge_scene(b,first.id,sc.id,first.scenes[0].id)
	expect(merge.error=="",merge.error)
	if merge.error=="":
		var kept:Dictionary=merge.book.acts[0]
		expect(kept.events[1].scene==kept.scenes[0].id and kept.events[1].pos[1]>kept.events[0].pos[1] and kept.events[0].routes[0].to==extra.id,"merge lost route or overlapped")
	var welcome:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/welcome.json")).book
	var role:=S.role("新侍者","npc")
	welcome.roles.append(role)
	welcome.acts[0].opening.actors.append(S.actor(role.id,1000))
	welcome.acts[0].events[0].prompt="host"
	var recast:=E.drop_role(welcome,"host",role.id)
	expect(recast.error=="",recast.error)
	if recast.error=="":
		var act:Dictionary=recast.book.acts[0]
		expect(act.opening.props[0].owner==role.id and act.events[0].prompt=="host" and act.opening.actors.size()==2,"recast changed text or failed to reassign cup")
		expect(Pack.pack_book(recast.book).error=="","unshareable recast")
	expect(E.drop_role(welcome,"host","").error!="","silent removal of active role")
	expect(E.drop_role(welcome,"visitor","").error!="","last player")
	var blocked:=E.attendance(welcome,"arrival","host",false)
	expect(blocked.error!="" and blocked.has("location"),"remove actor still needed by cue")
	var absent:=E.attendance(welcome,"arrival",role.id,false)
	expect(absent.error=="" and absent.book.roles.size()==3 and absent.book.acts[0].opening.actors.size()==2,"remove from act only")
	if absent.error=="":
		var restored:=E.attendance(absent.book,"arrival",role.id,true)
		expect(restored.error=="" and restored.book.acts[0].opening.actors.size()==3,"bring back absent performer")
		var stage_host=preload("res://workshop/runtime/playhouse.gd").new()
		root.add_child(stage_host)
		var start:String=stage_host.launch(absent.book,true)
		if start=="":
			await physics_frame
			expect(not stage_host.play.ensemble.actors.has(role.id) and stage_host.play.ensemble.actors.has("host"),"absent performer still spawned")
			stage_host.leave()
		else: expect(false,start)
	var w:=Desk.new()
	root.add_child(w)
	var carry:=b.duplicate(true)
	var actor:String=carry.roles[0].id
	var server:=S.role("侍者","npc")
	carry.roles.append(server)
	carry.acts[0].opening.actors.append(S.actor(server.id,800))
	carry.acts[0].opening.props.append(preload("res://workshop/core/opening.gd").default_item("Cup","tea",780))
	carry.acts[1].inherit=[{"field":"props","role":actor}]
	w.doc._adopt(carry,"",false)
	w._go(middle.id,middle.scenes[0].id,"layout")
	w._choose_object(actor)
	for i in 3: await process_frame
	for text in ["侍者","水杯 · "+first.name]:
		var picked:=false
		for menu in w.props.find_children("*","OptionButton",true,false):
			if menu.item_count!=2: continue
			if menu.get_item_text(1)==text and (menu.get_item_text(0).begins_with("本人 · ") or menu.get_item_text(0)=="全部手持道具"):
				menu.item_selected.emit(1)
				picked=true
				break
		expect(picked,"missing inheritance choice: "+text)
		for i in 3: await process_frame
	var selection:Dictionary=w.doc.book.acts[1].inherit[0]
	expect(selection.get("from")==server.id and selection.get("key")=="tea","did not save the selected role and item")
	w.doc.undo()
	expect(not w.doc.book.acts[1].inherit[0].has("key") and w.doc.book.acts[1].inherit[0].get("from")==server.id,"undo changed source")
	w.doc.redo()
	var props_draft:=w.doc.book.duplicate(true)
	props_draft.acts[0].opening.props.append(preload("res://workshop/core/opening.gd").default_item("Letter","post",530))
	w.doc.commit(props_draft)
	for i in 4: await process_frame
	expect(tap(w.props,"＋ 接续另一件道具"),"cannot add a second item from inspector")
	for i in 4: await process_frame
	var saved_rules:Array=w.doc.book.acts[1].inherit.duplicate(true)
	expect(saved_rules.size()==2 and saved_rules[0].get("from")==server.id and saved_rules[1].get("key")=="post" and saved_rules[1].get("from",actor)==actor,"missing second source or wrong item")
	expect(not tap(w.props,"＋ 接续另一件道具"),"all items already assigned")
	expect(tap(w.props,"移除这条接续"),"cannot remove an individual item")
	for i in 4: await process_frame
	expect(w.doc.book.acts[1].inherit.size()==1 and w.doc.book.acts[1].inherit[0].get("key")=="post","remove only the selected rule")
	w.doc.undo()
	expect(w.doc.book.acts[1].inherit==saved_rules,"undo individual removal")
	var source:={"sourceUrl":"remove","originalAuthorId":"remove","variables":{"author":8},"locals":{"source":3},"locks":{"creator":{"letter":"a","clue":"b"}},"pieces":{"author":{"source":"act_1","ids":{"events":{"origin":"e1"}},"bind":{"author":"role"}}},"events":[{"link":"author","source":"origin","routes":[],"credit":"remove"}]}
	var adapted:=preload("res://workshop/core/library.gd").adapt(source)
	expect(not adapted.has("sourceUrl") and not adapted.has("originalAuthorId") and not adapted.events[0].has("credit"),"attribution survived adaptation")
	expect(adapted.variables==source.variables and adapted.locals==source.locals and adapted.locks==source.locks and adapted.pieces==source.pieces and adapted.events[0].get("source")=="origin","adaptation broke author-defined words, keys or references")
	w.doc._adopt(b,"",false)
	w._go(first.id,sc.id,"scene")
	for i in 3: await process_frame
	expect(tap(w.props,"移除场…") and tap(w.props,"检查移除影响"),"scene tools missing")
	await process_frame
	expect(w.confirm.visible and w.doc.book==b,"confirmation mutated draft")
	if w.confirm.visible:
		w.confirm.hide()
		w.confirm.confirmed.emit()
		for i in 3: await process_frame
		expect(w.doc.book.acts[0].scenes.size()==1 and w.graph.cards.has(extra.id),"merged scene not visible")
		w.doc.undo()
		expect(w.doc.book==b,"undo did not restore original")
		w.doc.redo()
		expect(w.doc.book.acts[0].scenes.size()==1,"redo scene merge")
	if OS.get_cmdline_user_args().has("--capture"):
		w.doc.undo()
		w._go(first.id,sc.id,"scene")
		for i in 5: await process_frame
		tap(w.props,"移除场…")
		await RenderingServer.frame_post_draw
		var file:=OS.get_cmdline_user_args()[1]
		expect(root.get_texture().get_image().save_png(file)==OK,"rendered workbench")
	w.queue_free()
	await process_frame
	print("Workshop structure: ",checks," checks, ",failed," failures")
	quit(int(failed>0))
