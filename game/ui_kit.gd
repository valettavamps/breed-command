extends RefCounted
## Shared Control helpers for the playable screens.

const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART


static func full_rect(node: Control) -> void:
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	node.offset_left = 0
	node.offset_top = 0
	node.offset_right = 0
	node.offset_bottom = 0


static func backdrop(parent: Control, art, rel: String) -> TextureRect:
	var tex := TextureRect.new()
	tex.texture = art.tex(rel)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_SCALE
	full_rect(tex)
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tex)
	return tex


static func paper_panel(parent: Control, rect_min := Vector2.ZERO) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.94)
	style.border_color = Color(0.55, 0.42, 0.22)
	style.set_border_width_all(2)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return panel


static func label(text: String, size: int = 18, color: Color = ART["ink"]) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", color)
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lab


static func button(text: String, icon: Texture2D = null) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_ALL
	btn.custom_minimum_size = Vector2(220, 48)
	if icon != null:
		btn.icon = icon
		btn.expand_icon = false
		btn.add_theme_constant_override("icon_max_width", 28)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.96, 0.93, 0.86)
	normal.border_color = Color(0.45, 0.34, 0.18)
	normal.set_border_width_all(2)
	normal.set_content_margin_all(8)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.99, 0.96, 0.90)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.86, 0.80, 0.68)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", ART["ink"])
	btn.add_theme_color_override("font_hover_color", ART["ink"])
	btn.add_theme_color_override("font_pressed_color", ART["ink"])
	btn.add_theme_color_override("font_disabled_color", ART["muted"])
	btn.add_theme_color_override("font_focus_color", ART["ink"])
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(func(): AudioBank.play_click())
	return btn


static func framed_portrait(art, who: String, size: Vector2) -> Control:
	var wrap := Control.new()
	wrap.custom_minimum_size = size
	var frame := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.93, 0.89, 0.78)
	style.border_color = Color(0.72, 0.56, 0.22)
	style.set_border_width_all(6)
	frame.add_theme_stylebox_override("panel", style)
	full_rect(frame)
	wrap.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = art.tex(art.named_rel(who))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.offset_left = 10
	pic.offset_top = 10
	pic.offset_right = -10
	pic.offset_bottom = -10
	wrap.add_child(pic)
	return wrap


static func load_png(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded = load(path)
		if loaded is Texture2D:
			return loaded
	var disk := path
	if disk.begins_with("res://"):
		disk = ProjectSettings.globalize_path(disk)
	if not FileAccess.file_exists(disk):
		return null
	var img := Image.new()
	if img.load(disk) != OK:
		return null
	return ImageTexture.create_from_image(img)


static func nav_bar(parent: Control, current: String) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	parent.add_child(bar)
	var items := [
		["barracks", "Barracks"],
		["breeding", "Breeding"],
		["army", "Army"],
		["campaign", "Campaign"],
		["archive", "Archive"],
		["heraldry", "Heraldry"],
		["settings", "Settings"],
	]
	for pair in items:
		var id := str(pair[0])
		var btn := button(str(pair[1]))
		btn.custom_minimum_size = Vector2(120, 40)
		if id == current:
			btn.disabled = true
		btn.pressed.connect(func(): Game.goto(id))
		bar.add_child(btn)
	return bar
