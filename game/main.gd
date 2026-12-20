extends Control
## Interactive Title-to-loop host. Screenshot capture can drive screens via --v1-shots.

const UI = preload("res://game/ui_kit.gd")
const TitleScreen = preload("res://game/screens/title_screen.gd")
const BarracksScreen = preload("res://game/screens/barracks_screen.gd")
const BreedingScreen = preload("res://game/screens/breeding_screen.gd")
const ArmyScreen = preload("res://game/screens/army_screen.gd")
const CampaignScreen = preload("res://game/screens/campaign_screen.gd")
const BattleScreen = preload("res://game/screens/battle_screen.gd")
const ArchiveScreen = preload("res://game/screens/archive_screen.gd")
const HeraldryScreen = preload("res://game/screens/heraldry_screen.gd")
const SettingsScreen = preload("res://game/screens/settings_screen.gd")

var host: Control
var shot_mode := ""
var shot_dir := ""


func _ready() -> void:
	UI.full_rect(self)
	host = Control.new()
	UI.full_rect(host)
	add_child(host)
	Game.screen_changed.connect(_on_screen)
	_read_shot_args()
	_on_screen(Game.screen)
	if shot_mode != "":
		call_deferred("_run_shots")


func _on_screen(name: String) -> void:
	for child in host.get_children():
		child.queue_free()
	var screen: Control
	match name:
		"title":
			screen = TitleScreen.new()
		"barracks":
			screen = BarracksScreen.new()
		"breeding":
			screen = BreedingScreen.new()
		"army":
			screen = ArmyScreen.new()
		"campaign":
			screen = CampaignScreen.new()
		"battle":
			screen = BattleScreen.new()
		"archive":
			screen = ArchiveScreen.new()
		"heraldry":
			screen = HeraldryScreen.new()
		"settings":
			screen = SettingsScreen.new()
		_:
			screen = TitleScreen.new()
	UI.full_rect(screen)
	host.add_child(screen)
	print("SCREEN ", name)


func _read_shot_args() -> void:
	if not OS.has_feature("qa_build"):
		return
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = OS.get_cmdline_args()
	var i := 0
	while i < args.size():
		if str(args[i]) == "--v1-shots":
			shot_mode = "all"
			if i + 1 < args.size() and not str(args[i + 1]).begins_with("--"):
				shot_dir = str(args[i + 1])
		i += 1
	if shot_dir == "":
		shot_dir = ProjectSettings.globalize_path("res://docs/qa/v1-playable")


func _run_shots() -> void:
	DirAccess.make_dir_recursive_absolute(shot_dir)
	await _shot_screen("title", "title.png")
	Game.new_barracks("Hawthorne")
	Game.session.pad_living(Game.session.roster_cap())
	Game.session.release_officer(str(Game.session.living_ids()[0]))
	Game.session.pad_living(Game.session.roster_cap())
	Game.persist()
	await _shot_screen("barracks", "barracks_20cap.png")
	var ids: Array = Game.session.living_ids()
	Game.breed_left = str(ids[0])
	Game.breed_right = str(ids[1])
	await _shot_screen("breeding", "breeding.png")
	await _shot_screen("army", "army.png")
	Game.session.set_heraldry({"primary": "crimson", "secondary": "gold", "pattern": "saltire", "emblem": "eagle", "house": "Hawthorne"})
	Game.persist()
	await _shot_screen("heraldry", "heraldry.png")
	await _shot_screen("settings", "settings.png")
	Game.session.use_clock("2026-11-23T00:05:00Z")
	Game.session.open_assignments()
	await _shot_screen("campaign", "campaign_map.png")
	Game.selected_officer = str(Game.session.living_ids()[0])
	Game.session.set_army(Game.selected_officer, {"infantry": 10, "cavalry": 0, "cannon": 0}, str(Game.data.stance_ids[0]))
	var opened: Dictionary = Game.session.open_assignments()
	var rank := str(Game.session.living(Game.selected_officer).get("rank_id", ""))
	for row in opened.get("options", []):
		var opt: Dictionary = row
		var allowed: Array = opt.get("eligible_ranks", [])
		if allowed.has(rank) and str(opt.get("status", "")) == "open":
			Game.take_assignment(str(opt.get("option_id", "")))
			break
	Game.battle_replay = false
	await _shot_screen("battle", "battle_live_10slots.png", 1.2)
	if Game.battle_index >= 0:
		var battle = host.get_child(0)
		if battle != null and battle.has_method("_step"):
			var guard := 0
			while guard < 40 and not bool(battle.get("ended")):
				battle._step(1)
				guard += 1
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var end_img := get_viewport().get_texture().get_image()
			end_img.save_png(shot_dir.path_join("battle_end.png"))
			print("V1_SHOT ", shot_dir.path_join("battle_end.png"))
		Game.session.finish_watch(Game.battle_index)
		Game.persist()
	await _shot_screen("archive", "replay_archive.png")
	Game.battle_replay = true
	await _shot_screen("battle", "replay_playback.png", 0.4)
	print("V1_SHOTS_OK ", shot_dir)
	get_tree().quit(0)


func _shot_screen(name: String, file_name: String, wait := 0.25) -> void:
	Game.goto(name)
	await get_tree().process_frame
	await get_tree().process_frame
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var path := shot_dir.path_join(file_name)
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("V1_SHOT ", path, " ", img.get_width(), "x", img.get_height(), " err ", err)
