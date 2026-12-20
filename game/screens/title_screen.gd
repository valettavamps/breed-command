extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

var new_btn: Button
var restore_btn: Button


func _ready() -> void:
	UI.full_rect(self)
	UI.backdrop(self, Game.art, "backdrops/backdrop_title_war_room_00.png")
	var margin := MarginContainer.new()
	UI.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	row.add_child(col)
	col.add_child(UI.label("Line of Command", 42, ART["ink"]))
	col.add_child(UI.label("A house of officers. One messenger. The day's assignments.", 18, ART["muted"]))
	if Game.notice != "":
		var note := UI.label(_player_notice(Game.notice), 16, ART["red"])
		col.add_child(note)
	new_btn = UI.button("New barracks", Game.art.tex(Game.art.icon_rel("menu", "barracks")))
	new_btn.pressed.connect(func(): Game.new_barracks("Hawthorne"))
	col.add_child(new_btn)
	var cont := UI.button("Continue", Game.art.tex(Game.art.icon_rel("menu", "archive")))
	cont.disabled = not Game.has_save()
	cont.pressed.connect(func(): Game.continue_barracks())
	col.add_child(cont)
	if Game.save_error != "" and Game.has_backup():
		restore_btn = UI.button("Restore Backup")
		restore_btn.pressed.connect(func(): Game.restore_backup())
		col.add_child(restore_btn)
	var settings := UI.button("Settings", Game.art.tex(Game.art.icon_rel("menu", "settings")))
	settings.pressed.connect(func(): Game.goto("settings"))
	col.add_child(settings)
	var quit_icon: Texture2D = UI.load_png("res://assets/art/icons/icon_menu_quit_00.png")
	var quit_btn := UI.button("Quit", quit_icon)
	quit_btn.pressed.connect(_quit_clean)
	col.add_child(quit_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var portrait := UI.framed_portrait(Game.art, "hawthorne", Vector2(240, 300))
	portrait.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(portrait)
	if restore_btn != null:
		UI.grab(restore_btn)
	else:
		UI.grab(new_btn)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and new_btn != null and get_viewport().gui_get_focus_owner() == new_btn:
		return
	if event.is_action_pressed("ui_cancel"):
		_quit_clean()


func _quit_clean() -> void:
	if AudioBank != null and AudioBank.has_method("shutdown"):
		AudioBank.shutdown()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit()


func _player_notice(text: String) -> String:
	var cleaned := text.replace("user://", "")
	if cleaned.find("save_v1") >= 0:
		return "The barracks save could not be read. Start a new barracks or restore the backup."
	return cleaned
