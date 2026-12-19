extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const F=preload("res://workshop/core/fragments.gd")
const D=preload("res://workshop/core/document.gd")
const O=preload("res://workshop/core/opening.gd")
const R=preload("res://workshop/runtime/runner.gd")
const W=preload("res://workshop/ui/workbench.gd")
const Check=preload("res://workshop/core/diagnostics.gd")
var fails:=0
var count:=0
func check(ok: bool, msg: String) -> void:
	count+=1
	if not ok:
		fails+=1
		print("FAIL ",msg)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var src:=S.blank()
	var a: Dictionary=src.acts[0]
	var first: Dictionary=a.events[0]
	var last:=S.event(first.scene,"说完",Vector2(400,60))
	var exit:=S.event(first.scene,"出口",Vector2(860,60))
	a.events.append_array([last,exit])
	a.opening.props.append(O.default_item("Letter","paper",400))
	src.variables["次数"]=0
	var role: String=src.roles[0].id
	src.assets.append({"kind":"line","id":"speech","name":"通知","data":{"words":["车站"],"match":"exact","role":role,"events":[first.id],"locks":{"车站":{"letter":"paper","clue":"车站"}}}})
	first.timeline.append({"at":0.0,"effect":{"kind":"add","ref":"次数","value":1}})
	first.routes.append(S.route({"kind":"all","children":[{"kind":"voice","role":role,"ref":"speech"},{"kind":"variable","ref":"次数","value":1}]},last.id))
	last.routes.append(S.route({"kind":"variable","ref":"次数","value":1},exit.id))
	exit.routes.append(S.route({"kind":"auto"},"@end"))
	var piece:=F.capture(src,a.id,[first.id,last.id],"欢迎客人")
	check(piece.error=="" and piece.slots.size()==4,"discover timeline, role, letter, exit")
	var folder: String="user://"+S.uid("piece_test")
	check(F.save_piece(piece,folder)=="","save")
	var copies:=F.library(folder)
	check(copies.size()==1,"load")
	var dst:=S.blank()
	var act: Dictionary=dst.acts[0]
	var scene: String=act.scenes[0].id
	act.opening.props.append(O.default_item("Letter","unused",350))
	act.opening.props.append(O.default_item("Letter","mine",540))
	act.opening.props.append(O.default_item("Cup","cup",770))
	dst.variables["次数"]=100
	var before:=dst.duplicate(true)
	var bind:={"role:"+role:dst.roles[0].id,"variable:次数":F.LOCAL,"exit:"+exit.id:"@end"}
	check(F.place(dst,act.id,scene,piece,bind).get("slot")=="prop:paper","missing slot")
	bind["prop:paper"]="cup"
	check(F.place(dst,act.id,scene,piece,bind).error!="" and dst==before,"wrong prop cannot mutate target")
	bind["prop:paper"]="mine"
	check(F.place(dst,act.id,scene,piece,bind,true).error!="","reject external reference")
	var result:=F.place(dst,act.id,scene,copies[0],bind)
	check(result.error=="" and dst==before,"pure until commit")
	var b: Dictionary=result.book
	b.acts[0].entry=result.entry
	var line: Dictionary=b.assets[0]
	var cue: Dictionary=b.acts[0].events[1]
	check(line.data.locks["车站"].letter=="mine" and line.data.events==[cue.id] and line.data.role==dst.roles[0].id,"rebind scopes and selected letter")
	check(line.id!="speech" and cue.id!=first.id and first.routes[0].id!=cue.routes[0].id and cue.routes[0].to==b.acts[0].events[2].id,"new ids and wires")
	var decoded:=S.decode(JSON.stringify(b))
	check(decoded.error=="","save and reload")
	var diagnostics:=Check.new()
	var rows:=diagnostics.scan(decoded.book)
	check(diagnostics.errors==0,str(rows))
	var runbook:=R.new()
	runbook.start(decoded.book)
	runbook.advance(0.05,[{"kind":"voice","ref":line.id,"role":dst.roles[0].id}])
	check(runbook.event_id==b.acts[0].events[2].id,"voice → next")
	runbook.advance(0.05,[])
	check(runbook.finished and runbook.result=="end" and runbook.variables["次数"]==100,"local state follows branch without leaking")
	# Rescue an independent fragment in another book, even with a same-name global.
	var ids: Array = [cue.id,b.acts[0].events[2].id]
	var rescued := F.capture(b,act.id,ids,"二次复用")
	check(rescued.get("slots",{}).get("variable:次数",{}).get("initial")==piece.slots["variable:次数"].initial,"local value is not taken from the host book")
	var solo := b.duplicate(true)
	solo.variables.clear()
	var standalone := F.capture(solo,act.id,ids,"独立计数")
	check(standalone.error=="","a local variable does not need a book-wide declaration: "+standalone.error)
	if standalone.error=="":
		var again := {"role:"+dst.roles[0].id:role,"prop:mine":"paper","variable:次数":"次数"}
		var third := F.place(src,a.id,first.scene,standalone,again)
		check(third.error=="","third book rebind: "+third.error)
		if third.error=="":
			var imported := S.find(third.book.acts[0].events,third.entry)
			check(not imported.get("locals",{}).has("次数") and not imported.has("scope"),"old local scope must not shadow new global binding")
			check(third.book.assets.back().data.role==role and third.book.assets.back().data.locks["车站"].letter=="paper","line and prop rebound on second copy")
			var replay := R.new()
			third.book.acts[0].entry=third.entry
			replay.start(S.decode(JSON.stringify(third.book)).book)
			replay.advance(0.05,[{"kind":"voice","ref":third.book.assets.back().id,"role":role}])
			replay.advance(0.05,[])
			check(replay.finished and replay.result=="end" and replay.variables["次数"]==1,"restored timeline writes to the rebound book variable and reaches exit")
	var other := b.duplicate(true)
	var global: Dictionary=other.acts[0].events[0]
	global.routes=[S.route({"kind":"variable","ref":"次数","value":100},"@end")]
	check(F.capture(other,act.id,[global.id,cue.id],"混合").error.contains("同名变量"),"no silent mixing of distinct counters")
	var own:={}
	for slot in piece.slots: own[slot]=piece.slots[slot].id
	var link:=F.place(src,a.id,first.scene,piece,own,true)
	var doc:=D.new()
	doc.commit(link.book)
	var draft:=doc.book.duplicate(true)
	draft.acts[0].events[0].name="改名"
	doc.commit(draft)
	check(S.find(doc.book.acts[0].events,link.entry).name=="改名" and F.impact(doc.book,first.id).has(link.entry),"live link and impact")
	doc.undo()
	check(S.find(doc.book.acts[0].events,link.entry).name==first.name,"undo propagation")
	doc.redo()
	check(S.find(doc.book.acts[0].events,link.entry).name=="改名","redo propagation")
	check(F.capture(doc.book,a.id,[link.entry],"cycle").error!="","no recursive capture")
	F.detach(doc.book,link.link)
	check(F.impact(doc.book,first.id).is_empty(),"detach")
	var ui:=W.new()
	ui.pieces.folder=folder
	root.add_child(ui)
	ui.doc.commit(src)
	await process_frame
	ui._locate(first.id)
	ui._inspect("pieces")
	ui.pieces.pick(ui,piece,true)
	var buttons:=ui.props.find_children("*","Button",false,false)
	for btn in buttons:
		if btn.text=="放入当前场": btn.pressed.emit()
	await process_frame
	check(ui.doc.book.acts[0].events.size()==5,"UI bind and place")
	ui.doc.undo()
	await process_frame
	check(ui.doc.book.acts[0].events.size()==3 and ui.doc.book.assets.size()==1,"UI undo insertion and dependencies")
	ui.queue_free()
	await process_frame
	var abs_path:=ProjectSettings.globalize_path(folder)
	for file in DirAccess.get_files_at(abs_path): DirAccess.remove_absolute(abs_path.path_join(file))
	DirAccess.remove_absolute(abs_path)
	print("Workshop fragments: ",count," checks, ",fails," failures")
	quit(1 if fails else 0)
