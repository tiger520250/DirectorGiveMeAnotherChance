extends SceneTree
const S=preload("res://workshop/core/schema.gd")
const Pack=preload("res://workshop/core/package.gd")
const Host=preload("res://workshop/runtime/playhouse.tscn")
const Decor=preload("res://workshop/core/scenery.gd")
var checks:=0
var errors:=0
func expect(value:bool,what:String):
	checks+=1
	if not value:
		errors+=1
		push_error(what)
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n: await physics_frame
func run():
	var b:=S.blank("换景排练")
	var first:Dictionary=b.acts[0]
	var next:=S.act("旧舞台",b.roles)
	b.acts.append(next)
	first.opening.pages=2
	first.opening.light="blue"
	Decor.set_flat(first.opening,1,"town")
	var copy:Dictionary=first.opening.duplicate(true)
	Decor.resize_plan(copy,1)
	expect(not copy.has("scenery"),"shortening restores original stage")
	Decor.set_flat(first.opening,0,"town")
	first.events[0].routes=[S.route({"kind":"timeout","seconds":1.5},next.entry)]
	next.events[0].routes=[S.route({"kind":"timeout","seconds":10},"@end")]
	var package:=Pack.pack_book(b)
	if package.error!="": push_error(package.error);quit(1);return
	var imported:=Pack.unpack_book(package.bytes)
	if imported.error!="": push_error(imported.error);quit(1);return
	var rows=JSON.parse_string(package.bytes.get_string_from_utf8()).manifest.dependencies
	expect(rows.filter(func(d):return d.kind=="scenery" and d.id=="town").size()==1,"one scenery dependency across two pages")
	var house=Host.instantiate()
	root.add_child(house)
	var issue:String=house.launch(imported.book,true)
	if issue!="":push_error(issue);quit(1);return
	var p=house.play
	p.stage.sound.enabled=false
	await frames(15)
	var flats=p.scenery
	var wings=p.stage.get_node("Wings")
	expect(flats.visible and not wings.visible and flats.modulate!=Color.WHITE,"opening night light")
	if OS.get_cmdline_user_args().has("--capture") and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png("user://scenery_town.png")==OK,"capture town")
	house._retry()
	await frames(4)
	expect(p.scenery==flats and p.runner.act_id==first.id and flats.visible,"retry reuses original layer")
	await frames(98)
	expect(p.runner.act_id==next.id and not flats.visible and wings.visible and flats.modulate==Color.WHITE and not p.long_stage,"next act restores legacy stage and lights")
	expect(p.stage.find_children("WorkshopScenery*","",false,false).size()==1,"no stale layers")
	house.leave()
	await frames(6)
	print("Workshop scenery: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
