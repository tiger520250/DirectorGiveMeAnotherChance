extends SceneTree
const Wire=preload("res://workshop/runtime/opening_transfer.gd")
const Open=preload("res://workshop/core/opening.gd")
const S=preload("res://workshop/core/schema.gd")
const Catalog=preload("res://workshop/assets/catalog.gd")
var failures:=0
var checks:=0
func expect(value:bool,why:String):
	checks+=1
	if not value:
		failures+=1
		push_error(why)
func collect(packet:PackedByteArray):
	var wire=Wire.new()
	for offset in range(0,packet.size(),Wire.CHUNK):
		expect(wire.append(offset,packet.slice(offset,offset+Wire.CHUNK)),"chunk missing")
	return wire
func _initialize():
	var book:=S.blank()
	book.roles=[S.role("甲"),S.role("乙")]
	book.roles[0].id="a"
	book.roles[1].id="b"
	var earlier:=S.act("第一幕",book.roles)
	var part:=S.act("第二幕",book.roles)
	book.acts=[earlier,part]
	var cup:=Open.default_item("Cup","cup",520)
	cup.personal=true
	cup.owner="b"
	cup.hand=0
	var letter:=Open.default_item("Letter","mail",460)
	var shared:=Open.default_item("Cup","shared",800)
	earlier.opening.props=[cup,letter,shared]
	part.opening.props=[cup.duplicate(true)]
	for field in ["action","face","words","props"]: part.inherit.append({"field":field,"role":"b"})
	var old:Dictionary=earlier.opening.duplicate(true)
	old.props=[shared.duplicate(true)]
	old.props[0].owner="b"
	old.props[0].hand=1
	old.actors[0].words={"mail":{"private_a":true}}
	old.actors[1].words={"mail":{}}
	for n in 460: old.actors[1].words.mail["线索"+str(n)]=true
	old.actors[1].face=Catalog.official("face","smile").face
	var motion:=Catalog.defaults("action")
	motion.points=[]
	for i in 15: motion.points.append([i*3,470+i])
	motion.ends=[0.1,0.2,0.3,0.4]
	motion.kneeling=1
	old.actors[1].action=motion
	part.inherit.append({"field":"words","role":"a"})
	var original:=book.duplicate(true)
	var report:=Open.resolve_for(part,old,"b")
	var bytes:=Wire.encode(report,"b")
	var digest:=bytes.get_string_from_utf8().sha256_text()
	expect(bytes.size()>Wire.CHUNK and not bytes.get_string_from_utf8().contains("private_a"),"another seat's private reading escaped")
	var missing:=Wire.new()
	expect(not missing.append(1,bytes.slice(0,1)),"accepted missing first chunk")
	expect(missing.append(0,bytes.slice(0,55)) and missing.take(digest,book,part,"b").is_empty(),"accepted partial opening")
	expect(collect(bytes).take(digest,book,part,"a").is_empty(),"wrong seat accepted")
	var result:Dictionary=collect(bytes).take(digest,book,part,"b")
	expect(not result.is_empty(),"opening rejected")
	if not result.is_empty():
		var local:Dictionary=Open._actors(result.stage).b
		expect(local.words.mail.size()==460 and local.face==old.actors[1].face,"lost clues or expression")
		expect(local.action.points.size()==15 and local.action.kneeling==1 and local.action.ends==motion.ends,"lost gesture or angles")
		expect(not Open._actors(result.stage).a.has("words"),"private words applied to other role")
		expect(result.stage.props.size()==2 and result.stage.props[0].owner=="" and result.stage.props[1].owner=="b" and result.stage.props[1].hand==1,"empty grip or carried shared prop not restored")
	var conflict:Dictionary=JSON.parse_string(bytes.get_string_from_utf8())
	conflict.props.cup[2]=[{"role":"b","hand":1}]
	var text:=JSON.stringify(conflict)
	expect(collect(text.to_utf8_buffer()).take(text.sha256_text(),book,part,"b").is_empty(),"two props in one hand")
	for invalid in [0.5,-1,2,true,"0"]:
		conflict.props.cup[2]=[{"role":"b","hand":invalid}]
		text=JSON.stringify(conflict)
		expect(collect(text.to_utf8_buffer()).take(text.sha256_text(),book,part,"b").is_empty(),"invalid hand accepted: "+str(invalid))
	expect(book==original,"changed the default stage on failed or successful exchange")
	print("Workshop opening transfer: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
