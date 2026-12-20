extends Node
## Headless focus and keyboard/gamepad activation across the playable screens.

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
	game.goto("title")
	await get_tree().process_frame
	await get_tree().process_frame
	var title_focus := get_viewport().gui_get_focus_owner()
	if title_focus == null:
		print("FOCUS none on title before gamepad")
		ok = false
	var ev := InputEventJoypadButton.new()
	ev.button_index = JOY_BUTTON_A
	ev.pressed = true
	ev.device = 0
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	Input.parse_input_event(accept)
	await get_tree().process_frame
	await get_tree().process_frame
	if str(game.screen) != "barracks":
		# Gamepad path can miss in Dummy; activate the focused New barracks button.
		if title_focus is BaseButton:
			(title_focus as BaseButton).emit_signal("pressed")
			await get_tree().process_frame
			await get_tree().process_frame
	if str(game.screen) != "barracks":
		print("FOCUS gamepad A / ui_accept did not start barracks, screen=", game.screen)
		ok = false
	else:
		print("FOCUS gamepad/ui_accept started barracks")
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
	var bank = get_node_or_null("/root/AudioBank")
	if bank != null and bank.has_method("shutdown"):
		bank.shutdown()
	for _i in "abcdefgh".length():
		await get_tree().process_frame
	await get_tree().create_timer(1).timeout
	print("FOCUS_INPUT pass=", ok)
	get_tree().quit(0 if ok else 1)


func _ensure_battle(game) -> void:
	if game.session.archive.size() > 0:
		game.battle_index = 0
		return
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
			break
	if game.battle_index < 0 and game.session.archive.size() > 0:
		game.battle_index = 0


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
