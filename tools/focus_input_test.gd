extends Node
## Headless focus and keyboard/gamepad activation across the playable screens.
## Uses real InputEventJoypadButton A/B events, never synthetic ui_accept.

const InputBoot = preload("res://game/input_boot.gd")
const SaveStore = preload("res://game/save_store.gd")

const SCREENS := [
	"title",
	"barracks",
	"breeding",
	"army",
	"campaign",
	"battle",
	"archive",
	"heraldry",
	"settings",
]


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	InputBoot.ensure()
	var game = get_node_or_null("/root/Game")
	if game == null or game.session == null:
		print("FOCUS Game autoload missing")
		get_tree().quit(1)
		return
	var packed: PackedScene = load("res://game/main.tscn")
	var main: Control = packed.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var ok := true
	if not InputBoot.has_joy_accept() or not InputBoot.has_joy_cancel():
		print("FOCUS InputMap missing Joy A/B")
		ok = false
	ok = await _title_new_or_continue(game) and ok
	ok = await _back_with_b(game, "barracks", "title") and ok
	ok = await _save_wipe_guard(game) and ok
	ok = await _battle_end_continue(game, false, "campaign") and ok
	ok = await _battle_end_continue(game, true, "archive") and ok
	ok = await _heraldry_lineedit(game) and ok
	for name in SCREENS:
		if name == "title":
			game.goto("title")
		elif name == "battle":
			_ensure_battle(game)
			game.battle_replay = true
			game.goto("battle")
		else:
			if str(game.session.scope_id) == "":
				game.new_barracks("Hawthorne")
			game.goto(name)
		await get_tree().process_frame
		await get_tree().process_frame
		var owner := get_viewport().gui_get_focus_owner()
		if owner == null:
			print("FOCUS none on ", name)
			ok = false
		else:
			print("FOCUS ", name, " ", owner.get_class())
		if not _has_focusable(main):
			print("FOCUS no focusable on ", name)
			ok = false
		if name != "title" and name != "battle":
			var dest := "barracks"
			if name == "barracks":
				dest = "title"
			ok = await _back_with_b(game, name, dest) and ok
	var bank = get_node_or_null("/root/AudioBank")
	if bank != null and bank.has_method("shutdown"):
		bank.shutdown()
	for _i in "abcdefgh".length():
		await get_tree().process_frame
	await get_tree().create_timer(1).timeout
	print("FOCUS_INPUT pass=", ok)
	get_tree().quit(0 if ok else 1)


func _title_new_or_continue(game) -> bool:
	game.goto("title")
	await _frames()
	var title_focus := get_viewport().gui_get_focus_owner()
	if title_focus == null:
		print("FOCUS none on title before gamepad")
		return false
	if game.has_save():
		var focused_continue := title_focus is Button and str((title_focus as Button).text) == "Continue"
		if not focused_continue:
			print("FOCUS title with save did not focus Continue, owner=", title_focus)
			return false
	await _joy(JOY_BUTTON_A)
	if str(game.screen) != "barracks":
		print("FOCUS gamepad A did not open barracks, screen=", game.screen)
		return false
	print("FOCUS gamepad A opened barracks")
	return true


func _save_wipe_guard(game) -> bool:
	if str(game.session.scope_id) == "":
		game.new_barracks("Hawthorne")
		await _frames()
	var before := SaveStore.read_body()
	game.goto("title")
	await _frames()
	var title = _screen(game)
	if title == null or title.get("new_btn") == null:
		print("FOCUS title missing New barracks")
		return false
	(title.get("new_btn") as Button).grab_focus()
	await _frames()
	await _joy(JOY_BUTTON_A)
	var layer = title.get("confirm_layer")
	if layer == null or not bool(layer.visible):
		print("FOCUS New barracks skipped confirmation")
		return false
	var no_btn = title.get("confirm_no")
	if no_btn == null or get_viewport().gui_get_focus_owner() != no_btn:
		print("FOCUS confirmation did not default to No")
		return false
	await _joy(JOY_BUTTON_B)
	if str(game.screen) != "title":
		print("FOCUS B did not cancel new-barracks confirm, screen=", game.screen)
		return false
	if SaveStore.read_body() != before:
		print("FOCUS confirmation cancel still changed the save")
		return false
	print("FOCUS save-wipe guard held")
	return true


func _battle_end_continue(game, replay: bool, expect: String) -> bool:
	if str(game.session.scope_id) == "":
		game.new_barracks("Hawthorne")
	_ensure_battle(game)
	game.battle_replay = replay
	game.goto("battle")
	await _frames()
	var battle = _screen(game)
	if battle == null or not battle.has_method("_step"):
		print("FOCUS battle screen missing")
		return false
	var guard := 0
	while guard < "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz".length() and not bool(battle.get("ended")):
		battle._step(1)
		guard += 1
	await _frames()
	if not bool(battle.get("ended")):
		print("FOCUS battle did not reach Continue")
		return false
	var btn = battle.get("continue_btn")
	if btn == null or get_viewport().gui_get_focus_owner() != btn:
		print("FOCUS battle-end Continue not focused")
		return false
	await _joy(JOY_BUTTON_A)
	if str(game.screen) != expect:
		print("FOCUS battle-end A went to ", game.screen, " expected ", expect)
		return false
	print("FOCUS battle-end A -> ", expect, " replay=", replay)
	# B should also leave a finished battle. A fresh live watch needs a new assignment
	# because the previous viewing is no longer "first".
	if not replay:
		if not _take_fresh_battle(game):
			print("FOCUS could not open a second live battle for B")
			return false
	game.battle_replay = replay
	game.goto("battle")
	await _frames()
	battle = _screen(game)
	guard = 0
	while guard < "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz".length() and battle != null and not bool(battle.get("ended")):
		battle._step(1)
		guard += 1
	await _frames()
	await _joy(JOY_BUTTON_B)
	if str(game.screen) != expect:
		print("FOCUS battle-end B went to ", game.screen, " expected ", expect)
		return false
	print("FOCUS battle-end B -> ", expect, " replay=", replay)
	return true


func _back_with_b(game, from_screen: String, expect: String) -> bool:
	if from_screen != "title" and str(game.session.scope_id) == "":
		game.new_barracks("Hawthorne")
	game.goto(from_screen)
	await _frames()
	await _joy(JOY_BUTTON_B)
	if str(game.screen) != expect:
		print("FOCUS B on ", from_screen, " went to ", game.screen, " expected ", expect)
		return false
	print("FOCUS B ", from_screen, " -> ", expect)
	return true


func _heraldry_lineedit(game) -> bool:
	if str(game.session.scope_id) == "":
		game.new_barracks("Hawthorne")
	game.goto("heraldry")
	await _frames()
	var screen = _screen(game)
	if screen == null or screen.get("name_edit") == null:
		print("FOCUS heraldry name field missing")
		return false
	var edit: LineEdit = screen.get("name_edit")
	edit.grab_focus()
	await _frames()
	var down := InputEventKey.new()
	down.physical_keycode = KEY_DOWN
	down.pressed = true
	Input.parse_input_event(down)
	await _frames()
	down.pressed = false
	Input.parse_input_event(down)
	await _frames()
	if edit.has_focus():
		print("FOCUS Down did not leave heraldry LineEdit")
		return false
	edit.grab_focus()
	await _frames()
	await _joy(JOY_BUTTON_B)
	if edit.has_focus():
		print("FOCUS B did not leave heraldry LineEdit")
		return false
	if str(game.screen) != "heraldry":
		print("FOCUS B left heraldry screen while escaping the name field")
		return false
	print("FOCUS heraldry LineEdit released")
	return true


func _joy(button: int) -> void:
	var press := InputEventJoypadButton.new()
	press.button_index = button
	press.pressed = true
	press.device = 0
	Input.parse_input_event(press)
	await _frames()
	var release := InputEventJoypadButton.new()
	release.button_index = button
	release.pressed = false
	release.device = 0
	Input.parse_input_event(release)
	await _frames()


func _frames() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame


func _screen(game):
	var main := get_child(get_child_count() - 1)
	if main == null:
		return null
	var host = main.get("host")
	if host != null and host.get_child_count() > 0:
		return host.get_child(0)
	return null


func _ensure_battle(game) -> void:
	if game.session.archive.size() > 0:
		game.battle_index = 0
		return
	_take_fresh_battle(game)


func _take_fresh_battle(game) -> bool:
	game.session.use_clock("2027-01-11T00:05:00Z")
	var oid := str(game.session.living_ids()[0])
	game.selected_officer = oid
	game.session.set_army(oid, game.session.suggest_army(oid), str(game.data.stance_ids[0]))
	var opened: Dictionary = game.session.open_assignments()
	var rank := str(game.session.living(oid).get("rank_id", ""))
	for row in opened.get("options", []):
		var opt: Dictionary = row
		var allowed: Array = opt.get("eligible_ranks", [])
		if allowed.has(rank) and str(opt.get("status", "")) == "open":
			game.take_assignment(str(opt.get("option_id", "")))
			return game.battle_index >= 0
	if game.battle_index < 0 and game.session.archive.size() > 0:
		game.battle_index = 0
	return game.battle_index >= 0


func _has_focusable(node: Node) -> bool:
	if node is Control:
		var c := node as Control
		if c.focus_mode != Control.FOCUS_NONE and c.is_visible_in_tree():
			if not (c is Button and (c as Button).disabled):
				return true
	for child in node.get_children():
		if _has_focusable(child):
			return true
	return false
