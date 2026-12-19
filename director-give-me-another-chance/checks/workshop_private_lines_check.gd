extends SceneTree
const Deal=preload("res://workshop/runtime/book_exchange.gd")
const S=preload("res://workshop/core/schema.gd")
var checks:=0
var errors:=0
func expect(value:bool,label:String):
	checks+=1
	if not value:
		errors+=1
		push_error(label)
func _initialize(): call_deferred("run")
func run():
	var book:Dictionary=S.decode(FileAccess.get_file_as_string("res://checks/support/fixtures/telegram.json")).book
	for i in 60:
		book.assets.append({"id":"private_"+str(i),"kind":"line","name":"蓝天暗号"+str(i),"data":{"role":"lead","words":["晚霞","落下"]}})
	book.assets.append({"id":"other_1","kind":"line","name":"背面密语","data":{"role":"keeper","words":["风铃","蓝莓"]}})
	book.assets.append({"id":"common_1","kind":"line","name":"两人都能说","data":{"words":["一起","回家"]}})
	for mode in ["regular","local","swap","cancel","wrong_order","altered","wrong_role"]:
		verify(book,mode)
	print("Workshop private lines: ",checks," checks, ",errors," failures")
	quit(int(errors>0))
func verify(book:Dictionary,mode:String):
	var host=Deal.new(true)
	var guest=Deal.new(false)
	var parts:=[]
	var errors_before:=errors
	guest.outgoing.connect(host.receive)
	host.outgoing.connect(func(msg):
		if msg[2]=="role_part":
			parts.append(msg[5].duplicate())
			if mode=="wrong_order": msg[4]+=1
			if mode=="altered": msg[5][0]=32
		if msg[2]=="role_start" and mode=="wrong_role": msg[4]="keeper"
		guest.receive(msg))
	var problem:String=host.invite(book)
	expect(problem=="",mode+" invite: "+problem)
	if errors!=errors_before: return
	var wire:String=host.buffer.get_string_from_utf8()
	expect(not wire.contains("蓝天暗号") and not wire.contains("晚霞") and not wire.contains("蓝莓") and wire.contains("一起"),"public package without personal names and words")
	var local=book.duplicate(true)
	S.find(local.assets,"private_0").data.words=["错误的台词"]
	guest.accept(local if mode=="local" else {})
	for i in 120: host.advance(0.016)
	expect(host.phase=="ready" and guest.phase=="ready" and parts.is_empty(),mode+" transfer ready")
	if mode=="local": expect(guest.received_bytes==0,"same public script can be reused")
	guest.choose("lead")
	if mode=="swap":
		guest.choose("keeper")
		host.choose("lead")
	else: host.choose("keeper")
	guest.confirm(true)
	host.confirm(true)
	expect(guest.can_start() and parts.is_empty() and not JSON.stringify(guest.book).contains("蓝天暗号"),mode+" no early release")
	host.begin()
	host.advance(0.016)
	if mode=="cancel": guest.cancel()
	for i in 120: host.advance(0.016)
	if mode in ["cancel","wrong_order","altered","wrong_role"]:
		expect(guest.phase=="closed" and host.phase=="closed" and guest.book.is_empty() and guest.buffer.is_empty(),mode+" must not launch")
	else:
		expect(guest.phase=="playing" and host.phase=="playing",mode+" launched")
		var text=JSON.stringify(guest.book)
		expect(text.contains("晚霞")== (mode!="swap") and text.contains("蓝莓")== (mode=="swap") and not text.contains("错误的台词"),mode+" only assigned content")
		if mode!="swap": expect(parts.size()>1,mode+" segmented")
		expect(JSON.stringify(book).contains("背面密语") and JSON.stringify(book).contains("蓝天暗号"),mode+" original intact")
	host.outgoing.disconnect(host.outgoing.get_connections()[0].callable)
	guest.outgoing.disconnect(host.receive)
