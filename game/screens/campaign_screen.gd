extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const MapLabels = preload("res://game/map_labels.gd")

var status: Label
var opened: Dictionary = {}
var board_list: VBoxContainer
var map_view: Control
var first_pin: Button


func _ready() -> void:
	UI.full_rect(self)
	UI.backdrop(self, Game.art, "map/map_campaign_base_00.png")
	opened = Game.session.open_assignments()
	var margin := MarginContainer.new()
	UI.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)
	var paper := UI.paper_panel(margin)
	UI.full_rect(paper)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	paper.add_child(root)
	UI.nav_bar(root, "campaign")
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	root.add_child(head)
	head.add_child(UI.framed_portrait(Game.art, "hawthorne", Vector2(64, 80)))
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(UI.label_line("General Hawthorne's assignments", 22))
	titles.add_child(UI.label_line("Day %s    battles left %s    House %s" % [
		str(Game.session.clock.day_index()), str(Game.session.remaining_ranked()), Game.session.house
	], 16, ART["muted"]))
	var officer := OptionButton.new()
	officer.focus_mode = Control.FOCUS_ALL
	var ids: Array = Game.session.living_ids()
	for i in ids.size():
		officer.add_item(Game.session.display_name(Game.session.living(str(ids[i]))), i)
		officer.set_item_metadata(i, str(ids[i]))
		if str(ids[i]) == Game.selected_officer:
			officer.select(i)
	officer.item_selected.connect(func(idx: int):
		Game.selected_officer = str(officer.get_item_metadata(idx))
	)
	titles.add_child(officer)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root.add_child(body)
	body.add_child(_map_panel())
	body.add_child(_board_panel())
	status = UI.label_line("", 16, ART["blue"])
	root.add_child(status)
	if first_pin != null:
		UI.grab(first_pin)
	else:
		UI.grab(officer)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.goto("barracks")
		get_viewport().set_input_as_handled()


func _map_panel() -> Control:
	var panel := UI.paper_panel(self)
	remove_child(panel)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.3
	map_view = _MapPins.new()
	map_view.screen = self
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.custom_minimum_size = Vector2(360, 280)
	panel.add_child(map_view)
	return panel


func _board_panel() -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.94)
	style.border_color = Color(0.55, 0.42, 0.22)
	style.set_border_width_all(2)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	board_list = VBoxContainer.new()
	board_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_list.add_theme_constant_override("separation", 8)
	scroll.add_child(board_list)
	_fill_board()
	return panel


func select_location(loc_id: String) -> void:
	if Game.selected_location == loc_id:
		Game.selected_location = ""
	else:
		Game.selected_location = loc_id
	_fill_board()
	if map_view != null:
		map_view.queue_redraw()
	if Game.selected_location == "":
		status.text = "Showing every assignment."
	else:
		status.text = "Assignments at %s" % _location_name(Game.selected_location)


func _fill_board() -> void:
	if board_list == null:
		return
	for child in board_list.get_children():
		child.queue_free()
	board_list.add_child(UI.label_line("Today's board", 18))
	var shown := 0
	for row in opened.get("options", []):
		var opt: Dictionary = row
		if Game.selected_location != "" and str(opt.get("location_id", "")) != Game.selected_location:
			continue
		board_list.add_child(_card(opt))
		shown += 1
	if shown == 0:
		board_list.add_child(UI.label("No assignment at this location today.", 14, ART["muted"]))


func _card(opt: Dictionary) -> Control:
	var box := VBoxContainer.new()
	var rank_id := str(opt.get("rank", ""))
	var title := "%s  %s" % [str(opt.get("location_name", "")), str(opt.get("type", "")).capitalize()]
	box.add_child(UI.label(title, 16))
	var budget := int(opt.get("point_budget", 0))
	var sub := "%s  %d points  wisdom x%s" % [_rank_name(rank_id), budget, Game.session.show_hundredth(float(opt.get("wisdom_win_mult", 0)))]
	box.add_child(UI.label_line(sub, 13, ART["muted"]))
	box.add_child(UI.label(str(opt.get("brief", "")), 13))
	var take := UI.button("Take assignment")
	if str(opt.get("status", "")) != "open":
		take.text = "Taken"
		take.disabled = true
	take.pressed.connect(func(): _take(str(opt.get("option_id", ""))))
	box.add_child(take)
	return box


func _take(option_id: String) -> void:
	var step: Dictionary = Game.take_assignment(option_id)
	if bool(step.get("ok", false)):
		Game.goto("battle")
	else:
		status.text = "Assignment refused: %s" % str(step.get("reason", ""))


func _on_board(loc_id: String) -> bool:
	for row in opened.get("options", []):
		if str((row as Dictionary).get("location_id", "")) == loc_id:
			return true
	return false


func _location_name(loc_id: String) -> String:
	for loc in Game.data.parsed["campaign"]["locations"]:
		if str((loc as Dictionary).get("id", "")) == loc_id:
			return str((loc as Dictionary).get("name", loc_id))
	return loc_id


func _terrain_name(id: String) -> String:
	var table: Dictionary = Game.data.parsed["terrain"]["terrain"]
	if table.has(id) and table[id] is Dictionary:
		return str(table[id].get("name", id))
	return id


func _rank_name(rank_id: String) -> String:
	for row in Game.data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank_id:
			return str(row["name"])
	return rank_id


class _MapPins extends Control:
	var screen
	var label_rows: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_build_pins()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_place_pins()
			queue_redraw()

	func plate_rects() -> Array:
		_place_pins()
		return MapLabels.plates_of(label_rows)

	func _build_pins() -> void:
		for child in get_children():
			child.queue_free()
		var places: Array = Game.data.parsed["campaign"]["locations"]
		for loc in places:
			var row: Dictionary = loc
			var id := str(row.get("id", ""))
			var btn := Button.new()
			btn.text = ""
			btn.focus_mode = Control.FOCUS_ALL
			btn.flat = true
			btn.custom_minimum_size = Vector2(28, 28)
			btn.tooltip_text = str(row.get("name", id))
			btn.pressed.connect(func(): screen.select_location(id))
			add_child(btn)
			if screen.first_pin == null:
				screen.first_pin = btn
		_place_pins()

	func _pin_rows() -> Array:
		var places: Array = Game.data.parsed["campaign"]["locations"]
		var sx := size.x / 1280.0
		var sy := size.y / 720.0
		if sx <= 0.0:
			sx = 1.0
		if sy <= 0.0:
			sy = 1.0
		var pins: Array = []
		for i in places.size():
			var loc: Dictionary = places[i]
			var id := str(loc.get("id", ""))
			var pin: Vector2 = Game.art.MAP_PINS.get(id, Vector2(200 + i * 40, 360))
			pins.append({
				"id": id,
				"name": str(loc.get("name", id)),
				"at": Vector2(pin.x * sx, pin.y * sy),
			})
		return pins

	func _place_pins() -> void:
		var pins: Array = _pin_rows()
		var i := 0
		for pin in pins:
			if i >= get_child_count():
				break
			var at: Vector2 = (pin as Dictionary).get("at", Vector2.ZERO)
			var btn: Button = get_child(i)
			btn.position = Vector2(at.x - 14.0, at.y - 14.0)
			btn.size = Vector2(28, 28)
			i += 1
		var bounds := Rect2(4.0, 4.0, maxf(size.x - 8.0, 8.0), maxf(size.y - 8.0, 8.0))
		label_rows = MapLabels.layout(pins, bounds, [], 78.0, 156.0, 22.0, 11, 12.0)

	func _draw() -> void:
		var tex: Texture2D = Game.art.tex("map/map_campaign_base_00.png")
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		_place_pins()
		var places: Array = Game.data.parsed["campaign"]["locations"]
		for i in places.size():
			var loc: Dictionary = places[i]
			var id := str(loc.get("id", ""))
			var at := Vector2.ZERO
			var plate := Rect2()
			if i < label_rows.size():
				at = label_rows[i].get("at", Vector2.ZERO)
				plate = label_rows[i].get("plate", Rect2())
			var selected: bool = Game.selected_location == id
			var on_board: bool = screen._on_board(id)
			var fill: Color = ART["blue"] if on_board else ART["muted"]
			if selected:
				fill = ART["red"]
			draw_circle(at, 9.0, fill)
			draw_circle(at, 9.0, Color(0.98, 0.96, 0.90), false, 2.0)
			draw_rect(plate, Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.94))
			draw_rect(plate, Color(0.55, 0.42, 0.22, 0.85), false, 1.0)
			draw_string(ThemeDB.fallback_font, Vector2(plate.position.x + 5.0, plate.position.y + 16.0), str(loc.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, plate.size.x - 8.0, 11, ART["ink"])
