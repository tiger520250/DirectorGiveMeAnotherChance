@tool
extends RefCounted
## Cross-process guard for local writing. A new owner always has a different
## marker, so two observers of a dead writer cannot remove a successor.
var _dir:=""
var _marker:=""
var _lease:FileAccess

func acquire(path:String) -> Error:
	if not _dir.is_empty(): return ERR_ALREADY_IN_USE
	var target:=path+".lock"
	var tag:="writer_%d_%s"%[OS.get_process_id(),Crypto.new().generate_random_bytes(10).hex_encode()]
	var until:=Time.get_ticks_msec()+200
	while true:
		var error:=DirAccess.make_dir_absolute(target)
		if error==OK:
			var marker:=target.path_join(tag)
			_lease=FileAccess.open(marker,FileAccess.WRITE)
			if not _lease:
				error=FileAccess.get_open_error()
				DirAccess.remove_absolute(target)
				return error
			_dir=target
			_marker=marker
			return OK
		# Another owner can release between mkdir() and the existence check.
		# A missing target now is an opportunity to retry, not a write failure.
		if not DirAccess.dir_exists_absolute(target):
			if not DirAccess.dir_exists_absolute(path.get_base_dir()) or FileAccess.file_exists(target): return error
			if Time.get_ticks_msec()>=until: return error
			OS.delay_msec(1)
			continue
		if Time.get_ticks_msec()>=until: return ERR_BUSY
		if Time.get_ticks_msec() < until-75 or not _recover(target): OS.delay_msec(2)
	return ERR_BUSY

static func _recover(target:String) -> bool:
	# Only platforms on which we can check an unrelated process. Empty,
	# unknown and older locks are never stolen just because time has passed.
	# Windows keeps the marker undeletable until the writer closes its
	# handle or exits. is_process_running alone cannot identify siblings.
	if OS.get_name()!="Windows": return false
	var folder:=DirAccess.open(target.get_base_dir())
	if not folder or folder.is_link(target.get_file()): return false
	var handle:=DirAccess.open(target)
	if not handle or not handle.get_directories().is_empty(): return false
	var entries:=handle.get_files()
	if entries.size()!=1 or handle.is_link(entries[0]): return false
	var parts:=entries[0].split("_")
	if parts.size()!=3 or parts[0]!="writer" or parts[2].length()!=20 or not parts[2].is_valid_hex_number(false): return false
	var pid:=parts[1].to_int()
	if pid<=0 or pid>2147483647 or str(pid)!=parts[1] or pid==OS.get_process_id() or OS.is_process_running(pid): return false
	handle=null
	if DirAccess.remove_absolute(target.path_join(entries[0]))!=OK: return false
	return DirAccess.remove_absolute(target)==OK

func release() -> void:
	if _lease:
		_lease.close()
		_lease=null
	if _marker!="" and DirAccess.remove_absolute(_marker)==OK:
		DirAccess.remove_absolute(_dir)
	_marker=""
	_dir=""
