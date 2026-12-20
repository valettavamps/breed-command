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


static func label_line(text: String, size: int = 18, color: Color = ART["ink"]) -> Label:
	var lab := label(text, size, color)
	lab.autowrap_mode = TextServer.AUTOWRAP_OFF
	lab.clip_text = false
	return lab


static func grab(ctrl: Control) -> void:
	if ctrl == null:
		return
	ctrl.focus_mode = Control.FOCUS_ALL
	ctrl.call_deferred("grab_focus")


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


static func heraldry_primary() -> Color:
	if Game.session == null:
		return Color(0.16, 0.28, 0.55)
	return Game.heraldry_color(str(Game.session.heraldry.get("primary", "navy")))


static func heraldry_secondary() -> Color:
	if Game.session == null:
		return Color(0.83, 0.69, 0.33)
	return Game.heraldry_color(str(Game.session.heraldry.get("secondary", "gold")))


static func framed_portrait(art, who: String, size: Vector2) -> Control:
	var wrap := Control.new()
	wrap.custom_minimum_size = size
	var frame := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = heraldry_secondary()
	style.border_color = heraldry_primary()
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
	if _imported_ready(path):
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


static func _imported_ready(path: String) -> bool:
	var imp := path + ".import"
	if not FileAccess.file_exists(imp):
		return false
	var text := FileAccess.get_file_as_string(imp)
	var key := "path=\""
	var at := text.find(key)
	if at < 0:
		return false
	var start := at + key.length()
	var stop := text.find("\"", start)
	if stop < 0:
		return false
	var dest := text.substr(start, stop - start)
	if dest.begins_with("res://"):
		dest = ProjectSettings.globalize_path(dest)
	return FileAccess.file_exists(dest)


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


static func draw_emblem(ci: CanvasItem, emblem: String, center: Vector2, radius: float, color: Color) -> void:
	match emblem:
		"eagle":
			ci.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -radius * 0.85),
				center + Vector2(radius * 0.22, -radius * 0.35),
				center + Vector2(radius, -radius * 0.55),
				center + Vector2(radius * 0.55, -radius * 0.05),
				center + Vector2(radius * 0.95, radius * 0.15),
				center + Vector2(radius * 0.28, radius * 0.2),
				center + Vector2(radius * 0.18, radius * 0.85),
				center + Vector2(0, radius * 0.45),
				center + Vector2(-radius * 0.18, radius * 0.85),
				center + Vector2(-radius * 0.28, radius * 0.2),
				center + Vector2(-radius * 0.95, radius * 0.15),
				center + Vector2(-radius * 0.55, -radius * 0.05),
				center + Vector2(-radius, -radius * 0.55),
				center + Vector2(-radius * 0.22, -radius * 0.35),
			]), color)
			ci.draw_circle(center + Vector2(0, -radius * 0.55), radius * 0.16, color)
		"cross":
			ci.draw_rect(Rect2(center.x - radius * 0.18, center.y - radius, radius * 0.36, radius * 2.0), color)
			ci.draw_rect(Rect2(center.x - radius, center.y - radius * 0.18, radius * 2.0, radius * 0.36), color)
		"fleur":
			ci.draw_circle(center + Vector2(0, -radius * 0.45), radius * 0.28, color)
			ci.draw_circle(center + Vector2(-radius * 0.38, radius * 0.05), radius * 0.26, color)
			ci.draw_circle(center + Vector2(radius * 0.38, radius * 0.05), radius * 0.26, color)
			ci.draw_rect(Rect2(center.x - radius * 0.12, center.y - radius * 0.1, radius * 0.24, radius * 0.95), color)
			ci.draw_rect(Rect2(center.x - radius * 0.45, center.y + radius * 0.55, radius * 0.9, radius * 0.18), color)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var ang := -PI * 0.5 + float(i) * PI / 5.0
				var rad := radius if i % 2 == 0 else radius * 0.42
				pts.append(center + Vector2(cos(ang), sin(ang)) * rad)
			ci.draw_colored_polygon(pts, color)
		_:
			ci.draw_circle(center + Vector2(0, -radius * 0.15), radius * 0.42, color)
			ci.draw_rect(Rect2(center.x - radius * 0.18, center.y + radius * 0.1, radius * 0.36, radius * 0.7), color)
			ci.draw_circle(center + Vector2(-radius * 0.38, -radius * 0.05), radius * 0.22, color)
			ci.draw_circle(center + Vector2(radius * 0.38, -radius * 0.05), radius * 0.22, color)
			ci.draw_colored_polygon(PackedVector2Array([
				center + Vector2(-radius * 0.55, radius * 0.15),
				center + Vector2(0, radius * 0.85),
				center + Vector2(radius * 0.55, radius * 0.15),
			]), color)


static func draw_heraldry(ci: CanvasItem, rect: Rect2) -> void:
	var primary := heraldry_primary()
	var secondary := heraldry_secondary()
	var pattern := "per_pale"
	var emblem := "lion"
	if Game.session != null:
		pattern = str(Game.session.heraldry.get("pattern", "per_pale"))
		emblem = str(Game.session.heraldry.get("emblem", "lion"))
	ci.draw_rect(rect, primary)
	if pattern == "per_pale":
		ci.draw_rect(Rect2(rect.position.x + rect.size.x * 0.5, rect.position.y, rect.size.x * 0.5, rect.size.y), secondary)
	elif pattern == "per_fess":
		ci.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * 0.5, rect.size.x, rect.size.y * 0.5), secondary)
	elif pattern == "chevron":
		var x0 := rect.position.x
		var y0 := rect.position.y
		var x1 := rect.position.x + rect.size.x
		var ym := rect.position.y + rect.size.y * 0.55
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(x0, ym), Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.22),
			Vector2(x1, ym), Vector2(x1, ym + rect.size.y * 0.16),
			Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.38),
			Vector2(x0, ym + rect.size.y * 0.16),
		]), secondary)
	elif pattern == "saltire":
		ci.draw_line(rect.position, rect.position + rect.size, secondary, 8)
		ci.draw_line(Vector2(rect.position.x + rect.size.x, rect.position.y), Vector2(rect.position.x, rect.position.y + rect.size.y), secondary, 8)
	ci.draw_rect(rect, Color(0.72, 0.56, 0.22), false, 3.0)
	draw_emblem(ci, emblem, rect.position + rect.size * 0.5, minf(rect.size.x, rect.size.y) * 0.28, Color(0.98, 0.96, 0.90))


class HeraldryBanner extends Control:
	func _draw() -> void:
		var UIKit = load("res://game/ui_kit.gd")
		UIKit.draw_heraldry(self, Rect2(Vector2.ZERO, size))

