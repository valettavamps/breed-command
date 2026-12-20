extends RefCounted
## Atomic user:// save with backup. Never wipes a previous good file.
## Corrupt loads quarantine the bad bytes and leave save_v1.json.bak untouched.

const SAVE_PATH := "user://save_v1.json"
const BAK_PATH := "user://save_v1.json.bak"
const TMP_PATH := "user://save_v1.json.tmp"


static func exists() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func backup_exists() -> bool:
	return FileAccess.file_exists(BAK_PATH)


static func write_atomic(body: String) -> bool:
	var tmp := FileAccess.open(TMP_PATH, FileAccess.WRITE)
	if tmp == null:
		return false
	tmp.store_string(body)
	tmp.flush()
	tmp.close()
	if FileAccess.file_exists(SAVE_PATH):
		_copy_file(SAVE_PATH, BAK_PATH)
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if FileAccess.file_exists(SAVE_PATH):
		dir.remove(SAVE_PATH)
	var err := dir.rename(TMP_PATH, SAVE_PATH)
	return err == OK


static func read_body() -> String:
	if not FileAccess.file_exists(SAVE_PATH):
		return ""
	return FileAccess.get_file_as_string(SAVE_PATH)


static func read_backup() -> String:
	if not FileAccess.file_exists(BAK_PATH):
		return ""
	return FileAccess.get_file_as_string(BAK_PATH)


static func backup_corrupt(reason: String) -> String:
	var dest := _unique_quarantine_path()
	if FileAccess.file_exists(SAVE_PATH):
		_copy_file(SAVE_PATH, dest)
	print("SAVE_BACKUP ", dest, " ", reason)
	return dest


static func restore_backup() -> bool:
	if not FileAccess.file_exists(BAK_PATH):
		return false
	var body := read_backup()
	if body.strip_edges() == "":
		return false
	var tmp := FileAccess.open(TMP_PATH, FileAccess.WRITE)
	if tmp == null:
		return false
	tmp.store_string(body)
	tmp.flush()
	tmp.close()
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if FileAccess.file_exists(SAVE_PATH):
		dir.remove(SAVE_PATH)
	return dir.rename(TMP_PATH, SAVE_PATH) == OK


static func _unique_quarantine_path() -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var ms := Time.get_ticks_msec()
	var dest := "user://save_v1.json.%s_%d.corrupt" % [stamp, ms]
	var n := 0
	while FileAccess.file_exists(dest):
		n += 1
		dest = "user://save_v1.json.%s_%d_%d.corrupt" % [stamp, ms, n]
	return dest


static func _copy_file(src: String, dst: String) -> void:
	if not FileAccess.file_exists(src):
		return
	var body := FileAccess.get_file_as_string(src)
	var out := FileAccess.open(dst, FileAccess.WRITE)
	if out == null:
		return
	out.store_string(body)
	out.flush()
	out.close()
