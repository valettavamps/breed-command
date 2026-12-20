extends Control
## Capture playable V1 screenshots without a public --v1-shots flag.

const UI = preload("res://game/ui_kit.gd")

var shot_dir := ""


func _ready() -> void:
	shot_dir = ProjectSettings.globalize_path("res://docs/qa/v1-playable")
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = OS.get_cmdline_args()
	for i in args.size():
		if str(args[i]) == "--out-dir" and i + 1 < args.size():
			shot_dir = str(args[i + 1])
	DirAccess.make_dir_recursive_absolute(shot_dir)
	await _run()


func _run() -> void:
	await _shot_title()
	Game.new_barracks("Hawthorne")
	Game.session.pad_living(Game.session.roster_cap())
	Game.session.release_officer(str(Game.session.living_ids()[0]))
	Game.session.pad_living(Game.session.roster_cap())
	Game.persist()
	await _shot_goto("barracks", "barracks_20cap.png")
	var ids: Array = Game.session.living_ids()
	Game.breed_left = str(ids[0])
	Game.breed_right = str(ids[1])
	await _shot_goto("breeding", "breeding.png")
	await _shot_goto("army", "army.png")
	Game.session.set_heraldry({"primary": "crimson", "secondary": "gold", "pattern": "saltire", "emblem": "eagle", "house": "Hawthorne"})
	Game.persist()
	await _shot_goto("heraldry", "heraldry.png")
	await _shot_goto("settings", "settings.png")
	Game.session.use_clock("2026-11-23T00:05:00Z")
	Game.session.open_assignments()
	await _shot_goto("campaign", "campaign_map.png")
	Game.selected_officer = str(Game.session.living_ids()[0])
	Game.session.set_army(Game.selected_officer, {"infantry": "abcde".length(), "cavalry": 1, "cannon": 1}, str(Game.data.stance_ids[0]))
	var opened: Dictionary = Game.session.open_assignments()
	var rank := str(Game.session.living(Game.selected_officer).get("rank_id", ""))
	for row in opened.get("options", []):
		var opt: Dictionary = row
		var allowed: Array = opt.get("eligible_ranks", [])
		if allowed.has(rank) and str(opt.get("status", "")) == "open":
			Game.take_assignment(str(opt.get("option_id", "")))
			break
	Game.battle_replay = false
	Game.goto("battle")
	await get_tree().process_frame
	await get_tree().process_frame
	var live_battle = _battle_node()
	if live_battle != null and live_battle.has_method("_step"):
		for _i in "abcd".length():
			live_battle._step(1)
	await get_tree().create_timer(1).timeout
	await RenderingServer.frame_post_draw
	_save("battle_live_10slots.png")
	if Game.battle_index >= 0:
		var battle = _battle_node()
		if battle != null and battle.has_method("_step"):
			var guard := 0
			while guard < 48 and not bool(battle.get("ended")):
				battle._step(1)
				guard += 1
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save("battle_end.png")
		Game.session.finish_watch(Game.battle_index)
		Game.persist()
	await _shot_goto("archive", "replay_archive.png")
	Game.battle_replay = true
	await _shot_goto("battle", "replay_playback.png", 1)
	print("V1_SHOTS_OK ", shot_dir)
	get_tree().quit(0)


func _shot_title() -> void:
	Game.goto("title")
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save("title.png")


func _shot_goto(name: String, file_name: String, wait := 1) -> void:
	Game.goto(name)
	await get_tree().process_frame
	await get_tree().process_frame
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	_save(file_name)


func _battle_node():
	var main := get_node_or_null("Main")
	if main == null:
		return null
	var host = main.get("host")
	if host != null and host.get_child_count() > 0:
		return host.get_child(0)
	return null


func _save(file_name: String) -> void:
	var path := shot_dir.path_join(file_name)
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("V1_SHOT ", path, " ", img.get_width(), "x", img.get_height(), " err ", err)
