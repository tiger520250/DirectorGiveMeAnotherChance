extends RefCounted
## One transfer per room. The offer never contains the book. The receiver
## chooses whether to use an identical local copy or request the bytes.
signal outgoing(packet: Array)
signal changed
const Package=preload("res://workshop/core/package.gd")
const Schema=preload("res://workshop/core/schema.gd")
const CHUNK:=3072
const PROTOCOL:=24
# Legacy clients validate this field before displaying any offer. Never
# downgrade a rehearsal: the invitation must explain the local branch log.
const REHEARSAL_PROTOCOL:=25
var _rehearsal:=false
const RoleLines=preload("res://workshop/runtime/role_lines.gd")
var private_size:=0
var private_digest:=""
const Prompts=preload("res://workshop/core/prompts.gd")
var cast:=["",""]
var prepared:=[false,false]
var revision_id:=0
signal started
var host:=false
var phase:=""
var token:=""
var title:=""
var size:=0
var digest:=""
var book_id:=""
var revision:=0
var reason:=""
var book:={}
var buffer:=PackedByteArray()
var offset:=0
var idle:=0.0
var received_bytes:=0

func _init(authority:=false) -> void:
	host=authority

func reset() -> void:
	_rehearsal=false
	cast=["",""]
	prepared=[false,false]
	revision_id=0
	token=""
	phase=""
	book={}
	buffer=PackedByteArray()
	reason=""
	offset=0
	idle=0
	received_bytes=0
	private_size=0
	private_digest=""

func _transition(next:String) -> void:
	phase=next
	idle=0
	changed.emit()

func _send(verb:String, fields:=[]) -> void:
	outgoing.emit(["workshop",token,verb]+fields)

func cancel(message:="已取消此次邀约") -> void:
	if token!="" and phase not in ["","closed"]: _send("cancel",[message.left(90)])
	_close(message)

func _close(message:String) -> void:
	buffer=PackedByteArray()
	book={}
	reason=message
	_transition("closed")

# A rehearsal is a property of the room invitation, never of an imported book.
func is_rehearsal() -> bool:
	return _rehearsal and phase not in ["","closed"]

func invite(source:Dictionary, rehearsal:=false) -> String:
	if not host or phase not in ["","closed"]: return "请先结束当前邀约"
	var full:=Package.pack_book(source)
	if full.error!="": return full.error
	var verified:=Package.unpack_book(full.bytes)
	if verified.error!="": return verified.error
	var packed:=Package.pack_book(Prompts.public_copy(verified.book))
	if packed.error!="": return packed.error
	if packed.manifest.title.length()>128 or packed.manifest.id.length()>160: return "请缩短剧名或作品编号后再邀请"
	reset()
	book=verified.book
	_rehearsal=rehearsal
	token=Schema.uid("show_trial" if rehearsal else "show")
	buffer=packed.bytes
	book_id=book.id
	title=book.title
	revision=int(book.revision)
	size=buffer.size()
	digest=packed.manifest.sha256
	_transition("waiting")
	_send("offer",[REHEARSAL_PROTOCOL if rehearsal else PROTOCOL,Package.VERSION,Schema.VERSION,book_id,title,revision,size,digest])
	return ""

func accept(local_book:={}) -> void:
	if host or phase!="offer": return
	if local_book.get("id")==book_id:
		var packed:=Package.pack_book(local_book)
		if packed.error=="":
			var normalized:=Package.unpack_book(packed.bytes)
			if normalized.error=="": packed=Package.pack_book(Prompts.public_copy(normalized.book))
		if packed.error=="" and packed.manifest.sha256==digest and packed.bytes.size()==size:
			_verify(packed.bytes)
			return
	_transition("receiving")
	_send("request")

func _verify(bytes:PackedByteArray) -> void:
	var result:=Package.unpack_book(bytes)
	if result.error!="":
		cancel(result.error)
		return
	if bytes.size()!=size or result.manifest.sha256!=digest or result.book.id!=book_id or result.book.title!=title or result.book.revision!=revision:
		cancel("收到的剧本与邀请不一致")
		return
	book=result.book
	buffer=PackedByteArray()
	_transition("verified")
	_send("verified",[digest])

func receive(packet:Array) -> void:
	if packet.size()<3 or packet[0]!="workshop" or not packet[1] is String or not packet[2] is String: return
	var verb:String=packet[2]
	if not host and verb=="offer" and phase in ["","closed"]:
		if packet.size()!=11 or not packet[1].begins_with("show_") or packet[1].length()>64 or packet[1]==token: return
		reset()
		token=packet[1]
		phase="offer"
		if not packet[3] is int or not packet[4] is int or not packet[5] is int or packet[3] not in [PROTOCOL,REHEARSAL_PROTOCOL] or packet[4]!=Package.VERSION or packet[5]!=Schema.VERSION:
			cancel("双方的剧本工坊版本不兼容")
			return
		if not packet[6] is String or not packet[7] is String or not packet[8] is int or not packet[9] is int or packet[9]<1 or packet[9]>Package.MAX_BYTES or not packet[10] is String or packet[10].length()!=64:
			cancel("邀请资料或文件大小无效")
			return
		# Reject an earlier trial client that reused the ordinary offer protocol.
		if (packet[3]==REHEARSAL_PROTOCOL)!=token.begins_with("show_trial_"):
			cancel("试演邀请版本不一致，请双方更新后再试")
			return
		_rehearsal=packet[3]==REHEARSAL_PROTOCOL
		book_id=packet[6]
		title=packet[7]
		revision=packet[8]
		size=packet[9]
		digest=packet[10]
		_transition("offer")
		return
	if token=="" or packet[1]!=token or phase in ["","closed"]: return
	if verb=="cancel":
		var message:String=packet[3].left(90) if packet.size()==4 and packet[3] is String else "对方已取消邀约"
		if host and is_rehearsal() and phase=="waiting" and message=="双方的剧本工坊版本不兼容":
			message="同伴版本不支持同台试演，请更新或改用正式演出"
		_close(message)
	elif host and verb=="request" and phase=="waiting":
		_transition("sending")
	elif not host and verb=="data" and phase=="receiving":
		if packet.size()!=5 or not packet[3] is int or packet[3]!=offset or not packet[4] is PackedByteArray or packet[4].size()!=mini(CHUNK,size-offset):
			cancel("作品包分段不完整，请重新邀请")
			return
		buffer.append_array(packet[4])
		offset=buffer.size()
		received_bytes=offset
		idle=0
		if offset==size: _verify(buffer)
	elif host and verb=="verified" and phase in ["waiting","sent"] and packet.size()==4 and packet[3]==digest:
		buffer=PackedByteArray()
		_transition("ready")
		_send("ready")
	elif not host and verb=="ready" and phase=="verified": _transition("ready")
	elif not host and phase=="role_receiving" and verb=="role_part":
		if packet.size()!=6 or packet[3]!=revision_id or packet[4]!=buffer.size() or not packet[5] is PackedByteArray or packet[5].size()!=mini(CHUNK,private_size-buffer.size()):
			cancel("角色台词接收不完整，请重新邀请")
			return
		buffer.append_array(packet[5])
		idle=0
		if buffer.size()==private_size:
			if not Package._bounded(buffer) or buffer.get_string_from_utf8().sha256_text()!=private_digest:
				cancel("角色台词与开演通知不一致")
				return
			var merged:=RoleLines.restore(book,opening_guest(),buffer,digest)
			buffer=PackedByteArray()
			if merged.is_empty():
				cancel("无法核对当前角色的台词")
				return
			book=merged
			_transition("role_verified")
			_send("role_ok",[revision_id,private_digest])
	elif host and phase=="role_sent" and verb=="role_ok" and packet.size()==5 and packet[3]==revision_id and packet[4]==private_digest:
		_launch()
	elif not host and phase=="role_verified" and verb=="begin" and packet.size()==4 and packet[3]==revision_id:
		_transition("playing")
		started.emit()
	elif phase=="ready":
		if host and verb=="choose" and packet.size()==4 and packet[3] is String: _choose(1,packet[3])
		elif host and verb=="confirm" and packet.size()==5 and packet[3]==cast[1] and packet[4] is bool: _confirm(1,packet[4])
		elif not host and verb=="cast" and packet.size()==8 and packet[3] is int and packet[3]>revision_id:
			if not packet[4] is String or not packet[5] is String or not packet[6] is bool or not packet[7] is bool: return
			if not valid_slot(packet[4]) or not valid_slot(packet[5]) or (packet[4]!="" and packet[4]==packet[5]): return
			revision_id=packet[3]
			cast=[packet[4],packet[5]]
			prepared=[packet[6],packet[7]]
			changed.emit()
		elif not host and verb=="role_start" and packet.size()==7 and packet[3]==revision_id and can_start():
			if packet[4]!=cast[1]:
				cancel("选角已经改变，请重新邀请")
				return
			if not packet[5] is int or packet[5]<=0 or packet[5]>Package.MAX_BYTES or not packet[6] is String or packet[6].length()!=64 or RoleLines.rows(book,opening_guest()).is_empty():
				cancel("角色台词分配无效")
				return
			private_size=packet[5]
			private_digest=packet[6]
			buffer=PackedByteArray()
			_transition("role_receiving")
		elif not host and verb=="begin" and packet.size()==4 and packet[3]==revision_id and can_start():
			if not RoleLines.rows(book,opening_guest()).is_empty():
				cancel("尚未收到角色台词")
				return
			_transition("playing")
			started.emit()

func advance(dt:float) -> void:
	if phase in ["","closed","ready","playing"]: return
	idle+=dt
	if idle>90:
		cancel("本次邀约已超时")
		return
	if phase=="role_sending":
		var at:=offset
		offset=mini(private_size,offset+CHUNK)
		var piece:=buffer.slice(at,offset)
		if offset==private_size:
			buffer=PackedByteArray()
			_transition("role_sent")
		idle=0
		_send("role_part",[revision_id,at,piece])
		return
	if phase!="sending": return
	var start:=offset
	offset=mini(size,offset+CHUNK)
	var chunk:=buffer.slice(start,offset)
	if offset==size: _transition("sent")
	idle=0
	_send("data",[start,chunk])

func valid_slot(key:String) -> bool:
	return key=="" or Schema.find(book.roles,key).get("control")=="player"

func choose(key:String) -> void:
	if phase!="ready": return
	if host: _choose(0,key)
	else: _send("choose",[key])

func _choose(slot:int,key:String) -> void:
	if not valid_slot(key) or (key!="" and key==cast[1-slot]) or prepared[slot]: return
	cast[slot]=key
	_publish()

func confirm(value:bool) -> void:
	if phase!="ready": return
	if host: _confirm(0,value)
	else: _send("confirm",[cast[1],value])

func _confirm(slot:int,value:bool) -> void:
	if cast[slot]=="": return
	prepared[slot]=value
	_publish()

func _publish() -> void:
	revision_id+=1
	_send("cast",[revision_id,cast[0],cast[1],prepared[0],prepared[1]])
	changed.emit()

func can_start() -> bool:
	if phase!="ready" or cast.has("") or prepared.has(false) or book.min_players>2 or book.max_players<2: return false
	if book.get("mode","")=="race": return true
	for role in book.roles:
		if role.control=="player" and not role.substitute and role.id not in cast: return false
	return true

func opening_guest() -> String:
	return preload("res://workshop/core/casting.gd").on_stage(Schema.find(book.acts,book.entry),cast[1])

func begin() -> void:
	if not host or not can_start(): return
	buffer=RoleLines.encode(book,opening_guest())
	if buffer.is_empty():
		_launch()
		return
	private_size=buffer.size()
	private_digest=buffer.get_string_from_utf8().sha256_text()
	offset=0
	_transition("role_sending")
	_send("role_start",[revision_id,cast[1],private_size,private_digest])

func _launch() -> void:
	_send("begin",[revision_id])
	_transition("playing")
	started.emit()
