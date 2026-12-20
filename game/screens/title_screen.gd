extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

var new_btn: Button
var continue_btn: Button
var restore_btn: Button
var confirm_layer: Control
var confirm_no: Button
var confirm_yes: Button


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
	new_btn.pressed.connect(_on_new_barracks)
	col.add_child(new_btn)
	continue_btn = UI.button("Continue", Game.art.tex(Game.art.icon_rel("menu", "archive")))
	continue_btn.disabled = not Game.has_save()
	continue_btn.pressed.connect(func(): Game.continue_barracks())
	col.add_child(continue_btn)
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
	_build_confirm()
	if restore_btn != null:
		UI.grab(restore_btn)
	elif Game.has_save() and continue_btn != null and not continue_btn.disabled:
		UI.grab(continue_btn)
	else:
		UI.grab(new_btn)


func _build_confirm() -> void:
	confirm_layer = Control.new()
	UI.full_rect(confirm_layer)
	confirm_layer.visible = false
	confirm_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(confirm_layer)
	var dim := ColorRect.new()
	UI.full_rect(dim)
	dim.color = Color(0.08, 0.06, 0.04, 0.55)
	confirm_layer.add_child(dim)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.98)
	style.border_color = Color(0.55, 0.42, 0.22)
	style.set_border_width_all(2)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -260
	panel.offset_right = 260
	panel.offset_top = -110
	panel.offset_bottom = 110
	confirm_layer.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	col.add_child(UI.label("Start a new barracks?", 24, ART["ink"]))
	col.add_child(UI.label("Your current barracks will be lost.", 16, ART["muted"]))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)
	confirm_yes = UI.button("Yes, start over")
	confirm_yes.pressed.connect(_confirm_new_barracks)
	buttons.add_child(confirm_yes)
	confirm_no = UI.button("No")
	confirm_no.pressed.connect(_hide_confirm)
	buttons.add_child(confirm_no)


func _on_new_barracks() -> void:
	if Game.has_save() or FileAccess.file_exists("user://save_v1.json"):
		_show_confirm()
		return
	Game.new_barracks("Hawthorne")


func _show_confirm() -> void:
	if confirm_layer == null:
		return
	confirm_layer.visible = true
	UI.grab(confirm_no)


func _hide_confirm() -> void:
	if confirm_layer == null:
		return
	confirm_layer.visible = false
	UI.grab(new_btn)


func _confirm_new_barracks() -> void:
	if confirm_layer != null:
		confirm_layer.visible = false
	Game.new_barracks("Hawthorne")


func _unhandled_input(event: InputEvent) -> void:
	if confirm_layer != null and confirm_layer.visible:
		if event.is_action_pressed("ui_cancel"):
			_hide_confirm()
			get_viewport().set_input_as_handled()
		return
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
