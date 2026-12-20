extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

const COLORS := ["navy", "crimson", "gold", "forest", "ivory", "sable"]
const PATTERNS := ["solid", "per_pale", "per_fess", "chevron", "saltire"]
const EMBLEMS := ["lion", "eagle", "cross", "fleur", "star"]

var preview: Control
var name_edit: LineEdit
var first_btn: Button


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
	root.add_child(UI.label_line("House heraldry", 24))
	var save_top := UI.button("Save heraldry")
	save_top.pressed.connect(_save)
	root.add_child(save_top)
	first_btn = save_top
	root.add_child(UI.label_line("House name", 16))
	name_edit = LineEdit.new()
	name_edit.text = str(Game.session.heraldry.get("house", Game.session.house))
	name_edit.focus_mode = Control.FOCUS_ALL
	name_edit.gui_input.connect(_on_name_gui)
	root.add_child(name_edit)
	root.add_child(UI.label_line("Primary colour", 16))
	root.add_child(_choice_row(COLORS, "primary"))
	root.add_child(UI.label_line("Secondary colour", 16))
	root.add_child(_choice_row(COLORS, "secondary"))
	root.add_child(UI.label_line("Pattern", 16))
	root.add_child(_choice_row(PATTERNS, "pattern"))
	root.add_child(UI.label_line("Emblem", 16))
	root.add_child(_choice_row(EMBLEMS, "emblem"))
	preview = _Preview.new()
	preview.custom_minimum_size = Vector2(180, 220)
	root.add_child(preview)
	var save := UI.button("Save heraldry")
	save.pressed.connect(_save)
	root.add_child(save)
	UI.grab(first_btn)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if name_edit != null and name_edit.has_focus():
			name_edit.release_focus()
			if first_btn != null:
				UI.grab(first_btn)
			get_viewport().set_input_as_handled()
			return
		Game.goto("barracks")
		get_viewport().set_input_as_handled()


func _on_name_gui(event: InputEvent) -> void:
	if name_edit == null:
		return
	if event.is_action_pressed("ui_cancel"):
		name_edit.release_focus()
		if first_btn != null:
			UI.grab(first_btn)
		name_edit.accept_event()
		return
	if event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		var next := name_edit.find_next_valid_focus() if event.is_action_pressed("ui_down") else name_edit.find_prev_valid_focus()
		name_edit.release_focus()
		if next != null:
			next.grab_focus()
		elif first_btn != null:
			first_btn.grab_focus()
		name_edit.accept_event()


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
		var UIKit = load("res://game/ui_kit.gd")
		UIKit.draw_heraldry(self, Rect2(20, 10, 140, 180))
		var emblem := str(Game.session.heraldry.get("emblem", "lion"))
		draw_string(ThemeDB.fallback_font, Vector2(40, 210), emblem.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, 120, 16, ART["ink"])
