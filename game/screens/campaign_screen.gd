extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

var status: Label
var opened: Dictionary = {}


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
	root.add_theme_constant_override("separation", 8)
	paper.add_child(root)
	UI.nav_bar(root, "campaign")
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	root.add_child(head)
	head.add_child(UI.framed_portrait(Game.art, "hawthorne", Vector2(72, 90)))
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(UI.label("General Hawthorne's assignments", 22))
	titles.add_child(UI.label("Day %s    battles left %s    House %s" % [
		str(Game.session.clock.day_index()), str(Game.session.remaining_ranked()), Game.session.house
	], 16, ART["muted"]))
	var officer := OptionButton.new()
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
	status = UI.label("", 16, ART["blue"])
	root.add_child(status)
	var nxt := UI.button("Next day")
	nxt.pressed.connect(func(): Game.next_day())
	root.add_child(nxt)


func _map_panel() -> Control:
	var panel := UI.paper_panel(self)
	# paper_panel already added to self; reparent into layout by returning it after detaching.
	remove_child(panel)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.2
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	list.add_child(UI.label("Locations", 18))
	var places: Array = Game.data.parsed["campaign"]["locations"]
	for loc in places:
		var row: Dictionary = loc
		var note := _terrain_name(str(row.get("terrain", "")))
		if bool(row.get("fort", false)):
			note += " fort"
		if _on_board(str(row.get("id", ""))):
			note += " · today"
		var btn := UI.button("%s\n%s" % [str(row.get("name", "")), note])
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 56)
		list.add_child(btn)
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
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	list.add_child(UI.label("Today's board", 18))
	for row in opened.get("options", []):
		list.add_child(_card(row))
	return panel


func _card(opt: Dictionary) -> Control:
	var box := VBoxContainer.new()
	var rank_id := str(opt.get("rank", ""))
	var title := "%s  %s" % [str(opt.get("location_name", "")), str(opt.get("type", "")).capitalize()]
	box.add_child(UI.label(title, 16))
	var budget := int(opt.get("point_budget", 0))
	var sub := "%s  %d points  wisdom x%s" % [_rank_name(rank_id), budget, Game.session.show_hundredth(float(opt.get("wisdom_win_mult", 0)))]
	box.add_child(UI.label(sub, 13, ART["muted"]))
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
