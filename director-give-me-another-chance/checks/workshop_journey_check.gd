extends SceneTree
const Stage=preload("res://theatre/theatre.tscn")
const S=preload("res://workshop/core/schema.gd")
const Exchange=preload("res://workshop/runtime/book_exchange.gd")
var errors:=0
var checks:=0
func _initialize(): run.call_deferred()
func expect(value:bool, what:String):
	checks+=1
	if not value:
		errors+=1
		push_error(what)
func wait_frames(n:int):
	for i in n: await process_frame
func lift(body):
	var p:Vector2=body.controls[0]
	body.begin(0,p)
	for i in 24:
		body.aim_drag(p.lerp(Vector2(body.controls[10].x-55,172),(i+1)/24.0))
		await physics_frame
	body.finish()
const Shelf=preload("res://workshop/core/library.gd")
const Doc=preload("res://workshop/core/document.gd")
var desk
var received_id:=""
func click(container,caption:String,skip_summary:=false):
	for button in container.find_children("*","Button",true,false):
		# 选项可能与上方的当前条件同名。点选项，不重复点击当前条件。
		if skip_summary and button.get_parent()==container.get_child(0) and button.get_parent() is HFlowContainer: continue
		if button.text==caption and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			await wait_frames(4)
			return
	expect(false,"button missing: "+caption)
func add_branch(choices:Array):
	await click(desk.graph.cards[desk.key],"＋ 添加分支")
	for caption in choices: await click(desk.props,caption,desk.route_words.field=="target")
func choose(text:String,index:=0):
	for box in desk.props.find_children("*","OptionButton",true,false):
		for item in box.item_count:
			if box.get_item_text(item)!=text: continue
			if index>0: index-=1;break
			box.select(item)
			box.item_selected.emit(item)
			await wait_frames(4)
			return
	expect(false,"choice missing: "+text)
func write_field(field:LineEdit,value:String):
	field.grab_focus()
	field.text=value
	field.text_submitted.emit(value)
	await wait_frames(4)
func workshop(stage,shelf:Shelf):
	root.add_child(stage)
	stage.sound.enabled=false
	stage.workshop_shelf=shelf
	await wait_frames(90)
	var center:Vector2=stage.buttons()["workshop"].get_center()
	stage.pointer.press(2,center)
	stage.pointer.release(2,center)
	for frame in 360:
		if stage.workshop_foyer and not stage.workshop_foyer.opening: break
		await process_frame
	return stage.workshop_foyer
func run():
	var folder:="user://"+S.uid("author")
	var shelf:=Shelf.new(folder)
	var a=Stage.instantiate()
	var foyer=await workshop(a,shelf)
	await click(foyer,"＋ 新建剧本")
	desk=foyer.editor
	await click(desk.outline,"剧本与角色")
	await write_field(desk.props.find_children("*","LineEdit",true,false)[0],"掌声响起时")
	await choose("合作")
	await click(desk.props,"＋ 添加角色")
	var limits=desk.props.find_children("*","SpinBox",true,false)
	limits[1].value=2
	await wait_frames(4)
	expect(desk.doc.book.roles.size()==2 and desk.doc.book.max_players==2 and desk.doc.book.title=="掌声响起时","fresh coop book")
	await click(desk,"开场布置")
	await click(desk.tray,"水杯")
	await click(desk,"剧情连线")
	await click(desk.outline,"素材")
	await click(desk.outline,"＋ 台词")
	for field in desk.props.get_children():
		if field is LineEdit and field.placeholder_text.begins_with("例："):
			await write_field(field,"让 我 来")
			break
	expect(desk.doc.book.assets[0].data.words==["让","我","来"],"line words")
	await author_assets()
	if errors: quit(1);return
	var id:String=desk.doc.book.id
	var lead:String=desk.doc.book.roles[0].id
	var other:String=desk.doc.book.roles[1].id
	await click(desk,"＋ 段落")
	var brow_key:String=desk.key
	await write_field(desk.props.find_children("*","LineEdit",true,false)[0],"挑起左眉")
	await click(desk,"＋ 段落")
	await write_field(desk.props.find_children("*","LineEdit",true,false)[0],"说出让我来")
	await add_branch(["说台词","新台词   让我来","谢幕"])
	desk._locate(brow_key)
	await wait_frames(5)
	await add_branch(["做表情","固定表情","新表情","第一幕  /  说出让我来"])
	desk._locate(desk.doc.book.acts[0].entry)
	await wait_frames(5)
	await add_branch(["做动作","新动作","第一幕  /  挑起左眉"])
	await add_branch(["时间","等几秒","失败"])
	await capture("graph")
	await click(desk,"保存")
	expect(not desk.doc.dirty and desk.doc.path.begins_with(folder),"save inside local library")
	desk.back_requested.emit()
	await wait_frames(6)
	foyer.edit(id)
	await wait_frames(5)
	desk=foyer.editor
	var book:Dictionary=desk.doc.book
	expect(book.acts[0].opening.props.size()==1 and book.assets.size()==3 and book.acts[0].events[0].routes[0].when.get("ref")==book.assets[1].id,"reopen stage and references")
	if errors: quit(1);return
	await click(desk,"试演")
	var preview=desk.show_host
	if not preview: push_error("preview not launched");quit(1);return
	await wait_frames(75)
	expect(preview.play.runner.event_id==book.acts[0].events[0].id and not preview.play.runner.finished,"preview must wait for hand")
	await lift(preview.play.stage.body)
	await wait_frames(78)
	await face_and_voice(preview.play,"preview")
	expect(preview.play.runner.result=="end","preview by hand: "+str(preview.play.scores))
	preview.leave()
	await wait_frames(6)
	desk.back_requested.emit()
	await wait_frames(6)
	var file:=ProjectSettings.globalize_path(folder.path_join("applause.playbook"))
	foyer.sharing.export_from(id)
	await wait_frames(3)
	foyer.sharing.picker.hide()
	foyer.sharing._selected(file)
	if not FileAccess.file_exists(file): push_error("export: "+foyer.notice.text);quit(1);return
	foyer.close()
	await wait_frames(8)
	var b=Stage.instantiate()
	var dest:=Shelf.new("user://"+S.uid("friend"))
	var friend=await workshop(b,dest)
	friend.sharing.imported.connect(func(key):received_id=key)
	friend.sharing.choose()
	friend.sharing.picker.hide()
	friend.sharing._selected(file)
	expect(friend.sharing.review.visible,"review before accepting")
	friend.sharing.review.hide()
	friend.sharing.review.confirmed.emit()
	await wait_frames(6)
	var loaded:=Doc.new()
	if received_id!=id or dest.open(id,loaded)!="": push_error("import: "+friend.notice.text);quit(1);return
	# The package canonicalizes JSON decimals. Check both wire identity and actor-space equality.
	var packer=preload("res://workshop/core/package.gd")
	var exported:=FileAccess.get_file_as_bytes(file)
	var sent:Dictionary=packer.unpack_book(exported)
	var report:Dictionary=packer.Trials.read(book)
	expect(sent.error=="" and sent.manifest.has("trials") and sent.manifest.trials.natural>0,"natural trial was not included in local export")
	var repacked:Dictionary=packer.pack_book(loaded.book,report)
	expect(repacked.error=="" and repacked.bytes==exported,"byte-stable re-export with the same trial report")
	var portable:Dictionary=packer.pack_book(loaded.book)
	expect(portable.error=="" and not portable.manifest.has("trials") and portable.manifest.sha256==sent.manifest.sha256 and portable.bytes==packer.pack_book(book).bytes,"summary-free LAN copy must preserve the complete play")
	var catalog=preload("res://workshop/assets/catalog.gd")
	expect(catalog.unpack(loaded.book.assets[1].data.points)==catalog.unpack(book.assets[1].data.points),"exact runtime joint coordinates")
	expect(loaded.book.assets[0].data.words==book.assets[0].data.words and loaded.book.assets[2].data.parts==book.assets[2].data.parts,"words and expression mask preserved")
	friend.read_program(id)
	await wait_frames(6)
	b.activate("perform")
	await wait_frames(28)
	var formal=friend.program.public_show
	if not formal: push_error("imported performance failed: "+friend.notice.text);quit(1);return
	await wait_frames(60)
	expect(formal.play.runner.event_id==book.acts[0].events[0].id and not formal.play.runner.finished,"imported show must wait for hand")
	await lift(formal.play.stage.body)
	await wait_frames(10)
	await capture("imported")
	await wait_frames(68)
	await face_and_voice(formal.play,"formal")
	expect(not formal.play.preview and formal.play.runner.result=="end","imported performance by hand")
	formal.leave()
	await wait_frames(6)
	friend.close()
	await wait_frames(15)
	expect(a.room.host(),"host")
	expect(b.room.join("127.0.0.1"),"join")
	await wait_frames(135)
	if not a.room.admitted or not b.room.admitted: push_error("join timeout");quit(1);return
	var host:Exchange=a.room.exchange
	var guest:Exchange=b.room.exchange
	var issue:String=host.invite(loaded.book)
	if issue!="": push_error(issue);quit(1);return
	await wait_frames(12)
	guest.accept({})
	await wait_frames(55)
	var remote_lead:=OS.get_cmdline_user_args().has("--guest-lead")
	host.choose(other if remote_lead else lead)
	guest.choose(lead if remote_lead else other)
	await wait_frames(12)
	guest.confirm(true)
	host.confirm(true)
	await wait_frames(14)
	expect(host.can_start(),"ready with transferred scene")
	host.begin()
	await wait_frames(25)
	var h=a.room.workshop.live
	var g=b.room.workshop.live
	if not h or not g or not h.play or not g.play: push_error("stage not ready");quit(1);return
	var performer=g.play if remote_lead else h.play
	var partner=h.play if remote_lead else g.play
	expect(performer.role==lead and partner.role==other,"player role assignment")
	await wait_frames(70)
	for show in [performer,partner]:
		expect(show.runner.event_id==book.acts[0].events[0].id and not show.runner.finished,"each peer must wait for hand")
	await lift(performer.stage.body)
	await wait_frames(105)
	expect(partner.runner.event_id==book.acts[0].events[1].id,"partner sees brow cue")
	await face_and_voice(performer,"guest" if remote_lead else "host")
	await wait_frames(20)
	expect(h.play.runner.result=="end" and g.play.runner.result=="end","shared successful ending")
	host.cancel()
	await wait_frames(18)
	a.room.leave();b.room.leave()
	print("Lead: ","guest" if remote_lead else "host")
	print("Workshop journey: ",checks," checks, ",errors," failures")
	quit(int(errors>0))


var stage
var detail
var pointer
func swipe(a: Vector2, delta: Vector2, id := -1) -> void:
	var p: Vector2 = detail.view.position + a - stage.body.position
	pointer.press(id,p)
	for j in 12:
		pointer.move(id,p+delta*(j+1)/12)
		await physics_frame
	pointer.release(id,p+delta)
	await wait_frames(3)


func tap(word: String) -> void:
	if not detail.visible: expect(false,"speech closed before "+word);return
	var index: int = detail.view.bubbles.find(word)
	expect(index>=0,"missing bubble "+word)
	if index<0: return
	var at: Vector2 = detail.view.position+detail.view.center(index)-stage.body.position
	pointer.press(1,at)
	pointer.release(1,at)
	await wait_frames(2)
func pull(sign_lip: int) -> void:
	if not detail.visible:expect(false,"closed before lip drag");return
	await swipe(detail.view.ANCHOR+Vector2(0,30*sign_lip),Vector2(0,79*sign_lip),2)
func face_and_voice(play,source:String):
	stage=play.stage
	detail=stage.detail
	pointer=stage.pointer
	var cues:Array=play.book.acts[0].events
	var face_id:String=cues[1].id
	var voice_id:String=cues[2].id
	expect(play.runner.event_id==face_id and not play.runner.finished,source+" neutral brow must wait: "+str([play.runner.event_id,play.scores]))
	if play.runner.event_id!=face_id: return
	stage.activate("face")
	await wait_frames(22)
	if not detail.visible: expect(false,source+" open face");return
	var view=detail.view
	expect(view._face_title=="新表情" and view._guide_pose!=null,source+" same face target in mirror and script")
	var parts=view.P
	for part in [parts.BROW_L,parts.BROW_R,parts.UPPER_L,parts.LOWER_L,parts.UPPER_R,parts.LOWER_R,parts.LIP_MID,parts.JAW]:
		expect(view._outlines.has(part),source+" full reference even for brow-only scoring: "+str(part))
	var point:Vector2=view.ORIGIN+view.paint.anchor(view.pose,0)*view.ZOOM
	await swipe(point,Vector2(0,-34),3)
	if source=="formal": await capture("brow")
	if detail.visible: detail.close()
	await wait_frames(55)
	expect(play.runner.event_id==voice_id and not play.runner.finished,source+" brow advances: "+str(play.scores))
	if play.runner.event_id!=voice_id: return
	stage.activate("talk")
	await wait_frames(22)
	if not detail.visible: expect(false,source+" open mouth");return
	for word in ["让","我","来"]: await tap(word)
	if source=="formal": await capture("speech")
	expect(play.runner.event_id==voice_id and not play.runner.finished,source+" selection alone must wait")
	await pull(-1)
	await pull(1)
	expect(not play.runner.finished and detail.visible,source+" last word missing")
	await pull(-1)
	await wait_frames(48)
	expect(not detail.visible and play.runner.result=="end",source+" completed spoken phrase")

const Studio=preload("res://workshop/assets/studio.gd")
var studio:Studio
func capture(label:String):
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var path:="user://journey_"+label+".png"
	expect(root.get_texture().get_image().save_png(path)==OK,"capture "+label)
	print(path)
func author_assets():
	for label in ["＋ 动作","＋ 表情"]:
		await click(desk.outline,label)
		await wait_frames(10)
		studio=null
		for item in root.find_children("*","",true,false):
			if item is Studio and item.is_visible_in_tree(): studio=item;break
		if not studio: push_error("asset studio missing: "+label);errors+=1;return
		if label=="＋ 动作":
			var body=studio.stage.body
			await _drag(body.controls[0],Vector2(body.controls[10].x-55,172),false)
			expect(body.controls[0].y<250,"custom hand drag")
		else:
			var view=studio.stage.mirror
			var pos:Vector2=view.ORIGIN+view.paint.anchor(view.pose,0)*view.ZOOM
			await _drag(pos,pos+Vector2(0,-34),true)
			expect(view.pose.brows[0].y< -0.8,"custom eyebrow via touch")
		studio._capture()
		if label=="＋ 表情":
			for toggle in studio.settings.find_children("*","BaseButton",true,false):
				var idx:int=studio.Catalog.Face.NAMES.find(toggle.text)
				if idx>0 and toggle.button_pressed: toggle.button_pressed=false
			expect(studio.draft.data.parts==[0],"left brow only: "+str(studio.draft.data.parts))
		studio._save()
		await wait_frames(8)
	expect(desk.doc.book.assets.size()==3,"both assets returned to book")
func _press(p: Vector2, down: bool, touch: bool) -> void:
	var e
	if touch:
		e = InputEventScreenTouch.new()
		e.index = 3
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
	e.position = studio.stage.stage.get_global_transform_with_canvas()*p
	e.pressed = down
	root.push_input(e,true)

func _drag(a: Vector2, b: Vector2, touch: bool) -> void:
	_press(a,true,touch)
	for j in 24:
		var e
		if touch:
			e = InputEventScreenDrag.new()
			e.index = 3
		else:
			e = InputEventMouseMotion.new()
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
		e.position = studio.stage.stage.get_global_transform_with_canvas()*a.lerp(b,(j+1)/24.0)
		root.push_input(e,true)
		await physics_frame
	_press(b,false,touch)
	await wait_frames(8)

