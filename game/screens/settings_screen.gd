extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART


func _ready() -> void:
	UI.full_rect(self)
	UI.backdrop(self, Game.art, "backdrops/backdrop_title_war_room_00.png")
	var margin := MarginContainer.new()
	UI.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var paper := UI.paper_panel(margin)
	UI.full_rect(paper)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	paper.add_child(root)
	if Game.session != null and str(Game.session.scope_id) != "":
		UI.nav_bar(root, "settings")
	root.add_child(UI.label("Settings", 28))
	var full := UI.button("Fullscreen" if not Settings.fullscreen else "Windowed")
	full.pressed.connect(func():
		Settings.set_fullscreen(not Settings.fullscreen)
		Game.goto("settings")
	)
	root.add_child(full)
	root.add_child(UI.label("Resolution", 18))
	var res := OptionButton.new()
	res.focus_mode = Control.FOCUS_ALL
	var selected := 0
	for i in Settings.RESOLUTIONS.size():
		var size: Vector2i = Settings.RESOLUTIONS[i]
		res.add_item("%d x %d" % [size.x, size.y], i)
		if size == Settings.resolution:
			selected = i
	res.select(selected)
	res.item_selected.connect(func(idx: int):
		Settings.set_resolution(Settings.RESOLUTIONS[idx])
	)
	root.add_child(res)
	root.add_child(UI.label("Master volume", 18))
	var vol := HSlider.new()
	vol.min_value = 0
	vol.max_value = 1
	vol.step = 0.05
	vol.value = Settings.master_volume
	vol.custom_minimum_size = Vector2(320, 24)
	vol.focus_mode = Control.FOCUS_ALL
	vol.value_changed.connect(func(v: float):
		Settings.set_volume(v)
		AudioBank.play_click()
	)
	root.add_child(vol)
	var back := UI.button("Back")
	back.pressed.connect(func():
		if Game.session != null and str(Game.session.scope_id) != "":
			Game.goto("barracks")
		else:
			Game.goto("title")
	)
	root.add_child(back)
	UI.grab(full)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if Game.session != null and str(Game.session.scope_id) != "":
			Game.goto("barracks")
		else:
			Game.goto("title")
		get_viewport().set_input_as_handled()
