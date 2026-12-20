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
	var loaded := SaveStore.read_body()
	if loaded != body:
		print("disk bytes differ")
		ok = false
	var again = Session.new(data, breeding, officers)
	if not again.read_text(loaded) or again.text() != body:
		print("continue reload not identical")
		ok = false
	# Corrupt save keeps a backup and does not crash.
	var bad := FileAccess.open(SaveStore.SAVE_PATH, FileAccess.WRITE)
	bad.store_string("{not json")
	bad.close()
	var probe = Session.new(data, breeding, officers)
	var rejected := not probe.read_text(SaveStore.read_body())
	var bak := SaveStore.backup_corrupt("test corrupt")
	if not rejected:
		print("corrupt accepted")
		ok = false
	if not FileAccess.file_exists(SaveStore.BAK_PATH) and not FileAccess.file_exists(bak):
		print("backup missing")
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
	print("SAVE_DISK pass=", ok)
	quit(0 if ok else 1)


func _wipe_user_saves() -> bool:
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	for name in [SaveStore.SAVE_PATH, SaveStore.BAK_PATH, SaveStore.TMP_PATH]:
		var leaf := str(name).get_file()
		if dir.file_exists(leaf):
			dir.remove(leaf)
	return true
