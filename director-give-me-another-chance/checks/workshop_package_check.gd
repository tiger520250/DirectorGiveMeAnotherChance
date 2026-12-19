extends SceneTree
## godot --headless --path director-give-me-another-chance --script res://checks/workshop_package_check.gd
const Package = preload("res://workshop/core/package.gd")
const Schema = preload("res://workshop/core/schema.gd")
const Library = preload("res://checks/support/fixture_library.gd")
const Catalog = preload("res://workshop/assets/catalog.gd")
const Runner = preload("res://workshop/runtime/runner.gd")
var count := 0
var failures := 0

func expect(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failures += 1
		push_error(label)

func reject(bytes: PackedByteArray, label: String) -> void:
	var result := Package.unpack_book(bytes)
	expect(result.has_all(["error","manifest","book"]) and result.error != "" and result.manifest.is_empty() and result.book.is_empty(), label)

func block(book: Dictionary, label: String) -> void:
	var result := Package.pack_book(book)
	expect(result.has_all(["error","manifest","bytes"]) and result.error != "" and result.manifest.is_empty() and result.bytes.is_empty(), label)

func round_trip(book: Dictionary) -> Dictionary:
	var packed := Package.pack_book(book)
	expect(packed.error == "", book.title+" 导出："+packed.error)
	if packed.error != "": return {}
	var received := Package.unpack_book(packed.bytes)
	expect(received.error == "", book.title+" 接收："+received.error)
	if received.error != "": return {}
	expect(received.manifest == packed.manifest, "清单一致")
	expect(Package.pack_book(received.book).bytes == packed.bytes, "重新打包字节一致")
	return received

func example(path: String) -> Dictionary:
	var decoded := Schema.decode(FileAccess.get_file_as_string(path))
	expect(decoded.error == "", path+decoded.error)
	return decoded.book

func examples() -> void:
	for path in Library.BUILTINS:
		var source := example(path)
		var received := round_trip(source)
		if received.is_empty(): continue
		var m: Dictionary = received.manifest
		var b: Dictionary = received.book
		print("%s: %s bytes (book), %d dependencies, %s" % [b.id,m.size,m.dependencies.size(),m.sha256])
		expect(m.id == source.id and m.revision == source.revision and m.title == source.title,"保留作品身份")
		var ids := []
		for dep in m.dependencies:
			ids.append(dep.id)
			if dep.storage == "embedded":
				var data := JSON.stringify(Schema.find(b.assets,dep.id),"",true,true)
				expect(dep.size == data.to_utf8_buffer().size() and dep.sha256 == data.sha256_text(),"核对素材摘要和字节数")
		source.clear()
		var run := Runner.new()
		run.start(b)
		if b.id == "last_cup":
			expect(ids.size()==4 and ids.has("hand") and ids.has("raise") and ids.count("Cup")==1 and ids.has("Desk"),"组合条件、内置动作、跨幕去重")
			run.advance(0.1,[{"kind":"take_prop","ref":"water","role":"lead"}])
			expect(run.act_id == "cheers","换幕")
			run.advance(0.6,[{"kind":"hold_prop","ref":"water","role":"lead"},{"kind":"action","ref":"hand","role":"lead"}])
			expect(run.event_id == "happy","命中举杯分支")
		elif b.id == "station_message":
			expect(ids.has("Letter") and ids.has("warn") and ids.has("delay") and b.assets[0].data.locks["车站"].letter == "note","信件解锁与台词")
			run.advance(0.1,[{"kind":"detail","ref":"note","role":"lead","value":"opened"}])
			run.advance(0.1,[{"kind":"read","ref":"note","role":"lead"}])
			run.advance(0.1,[{"kind":"voice","ref":"warn","role":"lead"}])
			expect(run.event_id == "stopped","命中报信分支")
		else: continue
		run.advance(3.0,[])
		expect(run.result == "end" and not run.assisted,"无需原剧本，运行器自然谢幕")

func adaptation() -> void:
	var original := example(Library.BUILTINS[0])
	original.authorId = "HIDDEN"
	original.assets[0].data.credits = ["HIDDEN"]
	original.acts[0].source_link = "HIDDEN"
	original.variables = {"author":"作者写的词"}
	original.acts[0].events[0].prompt = '作者："[]\\" / res://手写台词' + "[".repeat(90)
	var packed := Package.pack_book(original)
	expect(packed.error == "" and not packed.bytes.get_string_from_utf8().contains("HIDDEN"), "包中没有署名与来源")
	expect(original.has("authorId") and original.assets[0].data.has("credits"),"导出不改原稿")
	var copy := Library.adapt(original)
	var received := round_trip(copy)
	if received.is_empty(): return
	expect(received.book.id != original.id and received.book.revision == 0,"改编独立编号")
	expect(received.book.variables == original.variables and received.book.acts[0].events[0].prompt == original.acts[0].events[0].prompt,"变量名和手写文字保留")
	original.clear()
	copy.clear()
	expect(received.book.assets[0].data.builtin == "raise", "副本依赖独立")

func custom() -> void:
	var book := Schema.blank()
	book.acts[0].bill_action="抬起一只脚"
	book.acts[0].bill_line="请看！"
	var actor: Dictionary = book.acts[0].opening.actors[0]
	for kind in ["action","face"]:
		var data := Catalog.official(kind, "raise" if kind == "action" else "smile")
		book.assets.append({"kind":kind,"data":data,"id":kind,"name":"参考"})
		actor[kind] = kind
	book.acts[0].events[0].timeline = [{"at":0.125,"effect":{"kind":"music","value":"practice"}}]
	for point in book.assets[0].data.points:
		point[0] += float(Vector2(1,1).normalized().x)
	book.variables = {"坐标":0.1,"时长":1.234567890123,"分值":35.925,"比例":0.3333333333333333}
	var received := round_trip(book)
	if not received.is_empty():
		expect(received.book.acts[0].bill_action=="抬起一只脚" and received.book.acts[0].bill_line=="请看！","戏单随作品包保留")
		expect(absf(received.book.assets[0].data.points[0][0]-book.assets[0].data.points[0][0]) < 1e-8,"采样坐标精度")
		expect(received.manifest.dependencies.size()==3,"自制动作、表情、时间轴音乐；无出口只警告")

func fragments() -> void:
	const F = preload("res://workshop/core/fragments.gd")
	var book := Schema.blank()
	var act: Dictionary = book.acts[0]
	var first: Dictionary = act.events[0]
	var last := Schema.event(first.scene,"检查片段局部值")
	act.events.append(last)
	book.variables = {"author":0,"source":false,"link":"文本"}
	book.assets.append({"id":"speech","kind":"line","name":"欢迎","data":{"words":["欢迎"]}})
	first.effects = [{"kind":"add","ref":"author","value":1}]
	first.routes = [Schema.route({"kind":"voice","ref":"speech"},last.id)]
	last.routes = [Schema.route({"kind":"variable","ref":"author","value":1},"@end")]
	var piece := F.capture(book,act.id,[first.id,last.id],"同本引用")
	var placed := F.place(book,act.id,first.scene,piece,{"variable:author":F.LOCAL},true)
	expect(placed.error == "","同本关联：" + placed.error)
	if placed.error != "": return
	var linked: Dictionary = placed.book
	linked.acts[0].entry = placed.entry
	var record: Dictionary = linked.pieces[placed.link]
	record.error = "需重新绑定"
	block(linked,"拒绝未修复的关联")
	record.error = ""
	var before := linked.duplicate(true)
	var received := round_trip(linked)
	expect(linked == before and linked.assets.back().has("link"),"导出不改原始关联和素材")
	if received.is_empty(): return
	var clean: Dictionary = received.book
	var entry := Schema.find(clean.acts[0].events,placed.entry)
	expect(not clean.has("pieces") and not entry.has("source") and not entry.has("link") and not clean.assets.back().has("link"),"展开为普通事件和素材")
	expect(entry.scope == placed.ids.scope and entry.locals == {"author":0} and clean.variables == book.variables,"保留局部作用域和数据键")
	linked.clear()
	var run := Runner.new()
	run.start(clean)
	run.advance(0.1,[{"kind":"voice","ref":entry.routes[0].when.ref}])
	run.advance(0.1,[])
	expect(run.result == "end" and run.variables.author == 0,"局部计数跨事件生效且不改全局")
	entry.locals = {"source":false,"credits":"剧情","link":2}
	var again := round_trip(clean)
	if not again.is_empty(): expect(Schema.find(again.book.acts[0].events,entry.id).locals == entry.locals,"变量名不是署名或关联信息")
	entry.locals = {"author":[]}
	block(clean,"不允许复合局部值")
	entry.locals = []
	block(clean,"局部变量表必须是字典")
	entry.locals = {}
	entry.scope = 8
	block(clean,"作用域必须是字符串")

func invalid_packets() -> void:
	var good := Package.pack_book(example(Library.BUILTINS[0]))
	if good.error != "":
		expect(false,good.error)
		return
	var text: String = good.bytes.get_string_from_utf8()
	reject(PackedByteArray(),"空包")
	reject(PackedByteArray([255,255]),"非法 UTF-8")
	reject(PackedByteArray([34,237,160,128,34]),"UTF-8 代理码")
	reject(good.bytes.slice(0,-1),"截断")
	reject((text+"\u0001").to_utf8_buffer(),"尾随数据")
	reject(("[".repeat(2000)+"]".repeat(2000)).to_utf8_buffer(),"解析前阻断深嵌套")
	reject(("["+"0,".repeat(230000)+"0]").to_utf8_buffer(),"解析前阻断超量项")
	var huge := PackedByteArray()
	huge.resize(Package.MAX_BYTES+1)
	reject(huge,"超大文件")
	reject(text.replace('"revision":1','"revision":1,"revision":1').to_utf8_buffer(),"重复键")
	reject(text.replace('"last_cup"','"other"').to_utf8_buffer(),"同步改作品编号但未更新摘要")
	var envelope := {"book":Package.unpack_book(good.bytes).book,"manifest":good.manifest}
	for key in ["package_version","schema_version","revision","size","sha256","format","dependencies"]:
		var wrong := envelope.duplicate(true)
		wrong.manifest[key] = [] if key=="dependencies" else 99
		reject(JSON.stringify(wrong,"",true,true).to_utf8_buffer(),"拒绝不一致清单："+key)
	var altered := envelope.duplicate(true)
	altered.manifest.dependencies[0].sha256 = "0".repeat(64)
	reject(JSON.stringify(altered,"",true,true).to_utf8_buffer(),"替换依赖摘要")
	for field in ["author","pieces","script","path","files"]:
		var wrong := envelope.duplicate(true)
		wrong.book[field] = {} if field == "pieces" else "res://payload.gd"
		var data := JSON.stringify(wrong.book,"",true,true)
		wrong.manifest.sha256 = data.sha256_text()
		wrong.manifest.size = data.to_utf8_buffer().size()
		reject(JSON.stringify(wrong,"",true,true).to_utf8_buffer(),"重算摘要仍拒绝："+field)

func invalid_books() -> void:
	var book := example(Library.BUILTINS[0])
	for field in [{"version":"2"},{"version":1},{"version":3},{"revision":-1},{"revision":0.1},{"id":"../book"},
		{"dependencies":["user://payload.tscn"]},{"cover":"https://host/file"},{"extra":NodePath("/root")},
		{"variables":{"x":INF}},{"variables":{"x":NAN}},{"variables":{"x":Vector2.ZERO}},
		{"pieces":{"id":1}},{"rules":[{"when":{}}]},{"title":"文".repeat(65537)}]:
		var bad := book.duplicate(true)
		bad.merge(field,true)
		block(bad,"非法字段："+str(field.keys()))
	var bad_asset: Dictionary = book.assets[0]
	for data in [{"builtin":"../raise"},{"builtin":"res://a.gd"},{"builtin":"missing"},{"builtin":"raise","script":"a.gd"},
		{"builtin":"raise","points":[]},{"builtin":"raise","required":[90]}]:
		bad_asset.data = data
		block(book,"非法动作："+str(data))
	bad_asset.kind = "script"
	block(book,"不支持的素材类型")
	book.assets.clear()
	block(book,"缺少实际引用的动作")
	book = example(Library.BUILTINS[1])
	book.assets[0].data.locks["车站"].letter = "other"
	block(book,"缺信件")
	book = example(Library.BUILTINS[0])
	var act: Dictionary = book.acts[0]
	var prop: Dictionary = act.opening.props[0]
	prop.grips = [{}]
	block(book,"畸形握持点")
	prop.erase("grips")
	prop.kind = "res://Cup.tscn"
	block(book,"道具路径")
	prop.kind = "Cup"
	act.opening.actors[0].skin = "C:/payload.png"
	block(book,"外部皮肤")
	act.opening.actors[0].skin = ""
	act.events[0].timeline = [{"at":1,"effect":{"kind":"music","value":"../a.ogg"}}]
	block(book,"外部音乐")
	act.events[0].timeline = []
	act.events[0].routes[0].to = "missing"
	block(book,"失效连线")
	var cyclic := Schema.blank()
	cyclic.variables.loop = cyclic
	block(cyclic,"循环引用")
	cyclic.variables.clear()
	var big := Schema.blank()
	var chunk := "文".repeat(65536)
	for i in 45: big.variables[str(i)] = chunk
	block(big,"导出按 UTF-8 字节限额")

func _init() -> void:
	invalid_packets()
	invalid_books()
	fragments()
	examples()
	adaptation()
	custom()
	print("workshop_package_check: %d checks, %d failures" % [count,failures])
	quit(1 if failures else 0)
