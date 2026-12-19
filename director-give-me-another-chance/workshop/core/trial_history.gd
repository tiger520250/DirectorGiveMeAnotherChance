@tool
extends RefCounted
## 创作端记录，不属于剧本文本或演出存档。按原稿内容索引，另存与改编有新 ID。
const Practice=preload("res://workshop/core/rehearsal.gd")
const S=preload("res://workshop/core/schema.gd")
const ROOT="user://workshop/trial_history"
const LIMIT=4194304

static func _active(book:Dictionary,rule:Dictionary) -> bool:
	for part in book.acts:
		if rule.get("by_act",{}).get(part.id,rule.to)!="": return true
	return false

static func rows(book:Dictionary) -> Array:
	var result:=[]
	for index in book.rules.size():
		var rule:Dictionary=book.rules[index]
		if not _active(book,rule): continue
		result.append({"id":rule.id,"rule":rule.id,"global_rule":true,"act":"","event":"","label":"全剧规则 %d"%(index+1)})
	for part in book.acts:
		for i in part.rules.size():
			var rule:Dictionary=part.rules[i]
			result.append({"id":rule.id,"rule":rule.id,"act":part.id,"event":"","label":part.name+" · 规则 %d"%(i+1)})
		for cue in part.events:
			for i in cue.routes.size():
				result.append({"id":cue.routes[i].id,"act":part.id,"event":cue.id,"label":part.name+" · "+cue.name+" / 分支 %d"%(i+1)})
	return result

static func tally(book:Dictionary,report:Dictionary) -> Dictionary:
	var count:={"natural":0,"assisted":0,"total":0}
	for row in rows(book):
		count.total+=1
		if report.get("natural",{}).has(row.id): count.natural+=1
		elif report.get("assisted",{}).has(row.id): count.assisted+=1
	return count

static func describe(count:Dictionary) -> String:
	if count.is_empty(): return "未附试演记录"
	if count.total==0: return "没有可统计的分支"
	return "自然触发 %d / %d · 仅辅助 %d · 未试 %d"%[count.natural,count.total,count.assisted,count.total-count.natural-count.assisted]

static func valid_summary(book:Dictionary,value:Variant,allow_legacy:=false) -> bool:
	if not value is Dictionary or value.size()!=3: return false
	for key in ["natural","assisted","total"]:
		if not S.numeric(value.get(key)) or value[key]<0 or value[key]>100000 or int(value[key])!=value[key]: return false
	var active:=rows(book).size()
	var reached:int=value.natural+value.assisted
	if reached>active: return false
	if value.total==active: return true
	# Early v2 manifests counted disabled global rules. Their digest must still
	# be verified against the original counts before accepting the package.
	if not allow_legacy: return false
	var previous:=active
	for rule in book.rules:
		if not _active(book,rule): previous+=1
	return value.total==previous

static func _path(book:Dictionary) -> String:
	return ROOT.path_join(Practice.fingerprint(book)+".json")

static func read(book:Dictionary, fingerprint:="") -> Dictionary:
	if fingerprint.is_empty(): fingerprint=Practice.fingerprint(book)
	if fingerprint.length()!=64 or not fingerprint.is_valid_hex_number(false): return {}
	var path:=ROOT.path_join(fingerprint+".json")
	if not FileAccess.file_exists(path): return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>LIMIT: return {}
	var data=JSON.parse_string(file.get_as_text())
	if not data is Dictionary or data.get("key")!=fingerprint: return {}
	var report:={}
	for mode in ["natural","assisted"]:
		if not data.get(mode) is Dictionary: return {}
		report[mode]={}
		for key in data[mode]:
			var n=data[mode][key]
			if not S.numeric(n) or n<=0 or n>2147483647 or int(n)!=n: return {}
			report[mode][key]=int(n)
	return report

const WriteGuard=preload("res://workshop/core/write_guard.gd")

static func _acquire(path:String,guard:WriteGuard) -> Error:
	var err:=DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err!=OK: return err
	return guard.acquire(path)

static func accumulate(book:Dictionary,delta:Dictionary,out:Dictionary) -> Error:
	var key:=Practice.fingerprint(book)
	var path:=ProjectSettings.globalize_path(ROOT.path_join(key+".json"))
	var guard:=WriteGuard.new()
	var err:=_acquire(path,guard)
	var previous:=read(book,key)
	var unreadable:=previous.is_empty() and FileAccess.file_exists(path)
	out.clear()
	for mode in ["natural","assisted"]:
		out[mode]=previous.get(mode,{})
		for id in delta.get(mode,{}):
			out[mode][id]=clampi(int(out[mode].get(id,0))+int(delta[mode][id]),0,2147483647)
	if err!=OK: return err
	err=ERR_FILE_CORRUPT if unreadable else _store(book,out,path,key)
	guard.release()
	return err

static func _store(book:Dictionary,report:Dictionary,path:String,key:String) -> Error:
	var err:=OK
	var data:={"key":key,"natural":{},"assisted":{}}
	for row in rows(book):
		for mode in ["natural","assisted"]:
			var n=report.get(mode,{}).get(row.id,0)
			if S.numeric(n) and n>0: data[mode][row.id]=clampi(int(n),1,2147483647)
	var bytes:=JSON.stringify(data).to_utf8_buffer()
	if bytes.size()>LIMIT: return ERR_OUT_OF_MEMORY
	var temp:=path+"."+S.uid("write")
	var file:=FileAccess.open(temp,FileAccess.WRITE)
	if not file: return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.flush()
	err=file.get_error()
	file.close()
	if err==OK: err=DirAccess.rename_absolute(temp,path)
	if err!=OK: DirAccess.remove_absolute(temp)
	return err

static func clear(book:Dictionary) -> Error:
	var path:=ProjectSettings.globalize_path(_path(book))
	var guard:=WriteGuard.new()
	var err:=_acquire(path,guard)
	if err!=OK: return err
	if FileAccess.file_exists(path): err=DirAccess.remove_absolute(path)
	guard.release()
	return err
