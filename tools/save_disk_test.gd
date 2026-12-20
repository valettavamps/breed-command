extends SceneTree
## On-disk user:// save, continue identity, and corrupt-backup handling.

const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")
const SaveStore = preload("res://game/save_store.gd")


func _init() -> void:
	var data = BalanceData.create()
	if data == null:
		push_error("data load failed")
		quit(1)
		return
	var officers = OfficerRecord.new(data)
	var breeding = Breeding.new(data, officers)
	var session = Session.new(data, breeding, officers)
	session.new_game("local-house", "Hawthorne")
	session.train(str(session.living_ids()[0]), str(data.skill_ids[0]))
	var body: String = session.text()
	var ok := true
	ok = _wipe_user_saves() and ok
	ok = SaveStore.write_atomic(body) and ok
	session.train(str(session.living_ids()[0]), str(data.skill_ids[0]))
	var body2: String = session.text()
	ok = SaveStore.write_atomic(body2) and ok
	var loaded := SaveStore.read_body()
	if loaded != body2:
		print("disk bytes differ")
		ok = false
	var bak_before := SaveStore.read_backup()
	if bak_before != body:
		print("bak is not last good save")
		ok = false
	var again = Session.new(data, breeding, officers)
	if not again.read_text(loaded) or again.text() != body2:
		print("continue reload not identical")
		ok = false
	# Corrupt save keeps the last good .bak and quarantines unique bytes.
	var bad := FileAccess.open(SaveStore.SAVE_PATH, FileAccess.WRITE)
	bad.store_string("{not json")
	bad.close()
	var probe = Session.new(data, breeding, officers)
	var rejected := not probe.read_text(SaveStore.read_body())
	var bak := SaveStore.backup_corrupt("test corrupt")
	if not rejected:
		print("corrupt accepted")
		ok = false
	if SaveStore.read_backup() != body:
		print("corrupt handler overwrote last good bak")
		ok = false
	if not FileAccess.file_exists(bak) or FileAccess.get_file_as_string(bak) != "{not json":
		print("quarantine missing")
		ok = false
	var bak2 := SaveStore.backup_corrupt("test corrupt again")
	if bak2 == bak:
		print("quarantine names collided")
		ok = false
	if not SaveStore.restore_backup() or SaveStore.read_body() != body:
		print("restore backup failed")
		ok = false
	# Old version rejected.
	var old := FileAccess.open(SaveStore.SAVE_PATH, FileAccess.WRITE)
	old.store_string("{\"v\":0}")
	old.close()
	var old_probe = Session.new(data, breeding, officers)
	if old_probe.read_text(SaveStore.read_body()):
		print("old version accepted")
		ok = false
	SaveStore.backup_corrupt("test old version")
	if SaveStore.read_backup() != body:
		print("old-version handler overwrote bak")
		ok = false
	print("SAVE_DISK pass=", ok)
	quit(0 if ok else 1)


func _wipe_user_saves() -> bool:
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("save_v1.json"):
			dir.remove(name)
		name = dir.get_next()
	dir.list_dir_end()
	return true
