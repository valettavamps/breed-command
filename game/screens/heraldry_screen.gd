extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

const COLORS := ["navy", "crimson", "gold", "forest", "ivory", "sable"]
const PATTERNS := ["solid", "per_pale", "per_fess", "chevron", "saltire"]
const EMBLEMS := ["lion", "eagle", "cross", "fleur", "star"]

var preview: Control
var name_edit: LineEdit


func _ready() -> void:
	UI.full_rect(self)
	UI.backdrop(self, Game.art, "backdrops/backdrop_barracks_room_00.png")
	var margin := MarginContainer.new()
	UI.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)
	var paper := UI.paper_panel(margin)
	UI.full_rect(paper)
	var outer := VBoxContainer.new()
	paper.add_child(outer)
	UI.nav_bar(outer, "heraldry")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 8)
	scroll.add_child(root)
	root.add_child(UI.label("House heraldry", 24))
	var save_top := UI.button("Save heraldry")
	save_top.pressed.connect(_save)
	root.add_child(save_top)
	root.add_child(UI.label("House name", 16))
	name_edit = LineEdit.new()
	name_edit.text = str(Game.session.heraldry.get("house", Game.session.house))
	name_edit.focus_mode = Control.FOCUS_ALL
	root.add_child(name_edit)
	root.add_child(UI.label("Primary colour", 16))
	root.add_child(_choice_row(COLORS, "primary"))
	root.add_child(UI.label("Secondary colour", 16))
	root.add_child(_choice_row(COLORS, "secondary"))
	root.add_child(UI.label("Pattern", 16))
	root.add_child(_choice_row(PATTERNS, "pattern"))
	root.add_child(UI.label("Emblem", 16))
	root.add_child(_choice_row(EMBLEMS, "emblem"))
	preview = _Preview.new()
	preview.custom_minimum_size = Vector2(180, 220)
	root.add_child(preview)
	var save := UI.button("Save heraldry")
	save.pressed.connect(_save)
	root.add_child(save)


func _choice_row(options: Array, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for opt in options:
		var id := str(opt)
		var btn := UI.button(id.capitalize())
		btn.custom_minimum_size = Vector2(110, 40)
		btn.pressed.connect(func():
			Game.session.heraldry[key] = id
			preview.queue_redraw()
		)
		row.add_child(btn)
	return row


func _save() -> void:
	Game.session.set_heraldry({"house": name_edit.text.strip_edges()})
	Game.persist()
	Game.goto("heraldry")


class _Preview extends Control:
	func _draw() -> void:
		var primary: Color = Game.heraldry_color(str(Game.session.heraldry.get("primary", "navy")))
		var secondary: Color = Game.heraldry_color(str(Game.session.heraldry.get("secondary", "gold")))
		var pattern := str(Game.session.heraldry.get("pattern", "per_pale"))
		draw_rect(Rect2(20, 10, 140, 180), primary)
		if pattern == "per_pale":
			draw_rect(Rect2(90, 10, 70, 180), secondary)
		elif pattern == "per_fess":
			draw_rect(Rect2(20, 100, 140, 90), secondary)
		elif pattern == "chevron":
			draw_colored_polygon(PackedVector2Array([Vector2(20, 120), Vector2(90, 50), Vector2(160, 120), Vector2(160, 150), Vector2(90, 80), Vector2(20, 150)]), secondary)
		elif pattern == "saltire":
			draw_line(Vector2(20, 10), Vector2(160, 190), secondary, 10)
			draw_line(Vector2(160, 10), Vector2(20, 190), secondary, 10)
		draw_rect(Rect2(20, 10, 140, 180), Color(0.72, 0.56, 0.22), false, 4.0)
		var emblem := str(Game.session.heraldry.get("emblem", "lion"))
		draw_string(ThemeDB.fallback_font, Vector2(40, 210), emblem.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, 120, 16, ART["ink"])
