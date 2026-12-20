extends Node
## Session, art, navigation, and disk persistence for the playable loop.

const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")
const LaunchFlags = preload("res://scripts/launch_flags.gd")
const ArtLib = preload("res://viewer/art_lib.gd")
const SaveStore = preload("res://game/save_store.gd")
const HashUtil = preload("res://scripts/hash_util.gd")

signal screen_changed(name: String)
signal save_notice(text: String)

var data
var officers
var breeding
var session
var art
var screen := "title"
var notice := ""
var save_error := ""
var selected_officer := ""
var battle_index := -1
var battle_replay := false
var qa_build := false
var flags: Dictionary = {}
var army_officer := ""
var breed_left := ""
var breed_right := ""
var last_skirmish: Dictionary = {}
var pending_watch := false


func _ready() -> void:
	if _harness_script():
		return
	flags = LaunchFlags.player_flags()
	qa_build = LaunchFlags.qa_enabled()
	if bool(flags.get("ignored_public_flags", false)):
		print("PUBLIC_FLAGS_IGNORED scope-id clock local-clock net-state")
	art = ArtLib.new()
	if not art.load_all():
		push_error("art pack failed to load")
	data = BalanceData.create()
	if data == null:
		push_error("balance data failed to load")
		return
	officers = OfficerRecord.new(data)
	breeding = Breeding.new(data, officers)
	session = Session.new(data, breeding, officers)
	_try_load_save()
	AudioBank.play_menu_music()


func _harness_script() -> bool:
	for a in OS.get_cmdline_args():
		if str(a) == "--script":
			return true
	return false


func has_save() -> bool:
	return SaveStore.exists() and save_error == ""


func _try_load_save() -> void:
	save_error = ""
	if not SaveStore.exists():
		return
	var body := SaveStore.read_body()
	var probe = Session.new(data, breeding, officers)
	if body.strip_edges() == "" or not probe.read_text(body):
		var bak := SaveStore.backup_corrupt("unreadable or old-version save")
		save_error = "The barracks save could not be read. A backup was kept at %s. Start a new barracks or restore the backup." % bak
		notice = save_error
		save_notice.emit(save_error)
		print("SAVE_NOTICE ", save_error)
		return
	print("SAVE_FOUND bytes ", body.length())


func new_barracks(house_name: String = "Hawthorne") -> void:
	var scope := "local-house"
	if qa_build and str(flags.get("scope_id", "")) != "":
		scope = str(flags["scope_id"])
	session = Session.new(data, breeding, officers)
	session.new_game(scope, house_name)
	_apply_clock()
	selected_officer = str(session.living_ids()[0])
	army_officer = selected_officer
	persist()
	goto("barracks")


func continue_barracks() -> bool:
	if not SaveStore.exists():
		notice = "No saved barracks yet."
		save_notice.emit(notice)
		return false
	var body := SaveStore.read_body()
	var next = Session.new(data, breeding, officers)
	if not next.read_text(body):
		var bak := SaveStore.backup_corrupt("continue rejected save")
		save_error = "The barracks save could not be read. A backup was kept at %s." % bak
		notice = save_error
		save_notice.emit(save_error)
		return false
	session = next
	if session.living_ids().is_empty():
		notice = "The saved barracks has no living officers."
		return false
	selected_officer = str(session.living_ids()[0])
	army_officer = selected_officer
	save_error = ""
	goto("barracks")
	return true


func persist() -> void:
	if session == null or str(session.scope_id) == "":
		return
	var body: String = session.text()
	if not SaveStore.write_atomic(body):
		push_error("save write failed")
		return
	print("SAVE_WRITE ", body.length())


func goto(name: String) -> void:
	screen = name
	screen_changed.emit(name)
	if name == "battle":
		AudioBank.play_battle_bed()
	else:
		AudioBank.stop_battle_bed()
		AudioBank.play_menu_music()


func train_selected(skill_id: String) -> Dictionary:
	var step: Dictionary = session.train(selected_officer, skill_id)
	if bool(step.get("ok", false)):
		persist()
	return step


func take_assignment(option_id: String) -> Dictionary:
	var step: Dictionary = session.take_assignment(selected_officer, option_id)
	if bool(step.get("ok", false)):
		battle_index = int(step.get("archive_index", -1))
		battle_replay = false
		pending_watch = true
		persist()
	return step


func send_messenger() -> Dictionary:
	var tick := 1
	if battle_index >= 0:
		tick = 1
	var step: Dictionary = session.send_messenger(battle_index, tick)
	if bool(step.get("ok", false)):
		persist()
	return step


func finish_watch() -> void:
	if battle_index >= 0:
		session.finish_watch(battle_index)
		persist()
	pending_watch = false


func next_day() -> void:
	session.advance_day()
	persist()
	goto("campaign")


func _apply_clock() -> void:
	if qa_build and str(flags.get("clock", "")) != "":
		session.use_clock(str(flags["clock"]))
		return
	session.sync_system_clock()


func heraldry_color(id: String) -> Color:
	match id:
		"navy":
			return Color(0.16, 0.28, 0.55)
		"crimson":
			return Color(0.55, 0.18, 0.16)
		"gold":
			return Color(0.83, 0.69, 0.33)
		"forest":
			return Color(0.18, 0.38, 0.24)
		"ivory":
			return Color(0.93, 0.89, 0.78)
		"sable":
			return Color(0.12, 0.10, 0.08)
		_:
			return Color(0.16, 0.28, 0.55)
