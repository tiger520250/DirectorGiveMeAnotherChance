extends SceneTree
const Desk=preload("res://workshop/ui/workbench.gd")
const S=preload("res://workshop/core/schema.gd")
const Pack=preload("res://workshop/core/package.gd")
var failed:=0
func check(ok:bool,why:String):
	if not ok:
		failed+=1
		push_error(why)
func _initialize(): run.call_deferred()
func run():
	var desk:=Desk.new()
	root.add_child(desk)
	await process_frame
	var book:=S.blank()
	var first:Dictionary=book.acts[0]
	var second:=S.act("第二幕",book.roles)
	book.acts.append(second)
	book.cover="rose"
	first.events[0].routes=[S.route({"kind":"auto"},second.entry)]
	second.events[0].routes=[S.route({"kind":"auto"},"@end")]
	var pack:=Pack.pack_book(book)
	check(pack.error=="",str(pack.error))
	if pack.error=="": check(Pack.unpack_book(pack.bytes).book.get("cover")=="rose","lost cover")
	book.cover="outside"
	check(Pack.pack_book(book).error!="","unknown cover accepted")
	book.cover="star"
	first.opening.light="blue"
	first.opening.actors[0].action="pose"
	book.assets=[{"id":"pose","kind":"action","name":"挥手","data":{"builtin":"raise"}}]
	second.events[0].routes[0].when={"kind":"all","children":[{"kind":"action","role":book.roles[0].id,"ref":"pose"}]}
	desk.doc.commit(book)
	await process_frame
	desk._duplicate_opening(first.id,second.id)
	await process_frame
	check(desk.doc.book.acts[1].opening.light=="blue" and desk.doc.book.acts[1].events[0].id==second.entry,"opening copy clobbered story")
	desk._inspect("media:pose")
	var rows:=Desk.AssetUses.collect(desk.doc.book,"pose")
	check(rows.size()==3,"expected two openings and nested route")
	desk._remove_media("pose")
	check(desk.doc.book.assets.size()==1,"in-use asset deleted")
	if rows.size()==3:
		desk._visit_media(rows[1])
		await process_frame
		check(desk.layout_key==book.roles[0].id and desk.act_id==second.id,"not on actor")
		desk._visit_media(rows[2])
		await process_frame
		check(desk.key==second.entry,"not on event")
	desk.doc.undo()
	await process_frame
	check(desk.doc.book.acts[1].opening.light=="warm","opening undo")
	desk.queue_free()
	await process_frame
	print("Workshop author tools: ",failed," failures")
	quit(int(failed>0))
