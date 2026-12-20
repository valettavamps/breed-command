extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

var status: Label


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
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	paper.add_child(root)
	UI.nav_bar(root, "barracks")
	var clicks := int(Game.session.day.get("clicks", 0))
	root.add_child(UI.label("Roster  %d / %d living    training clicks today %d    ranked left %d" % [
		Game.session.living_count(), Game.session.roster_cap(), clicks, Game.session.remaining_ranked()
	], 20))
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)
	body.add_child(_living_column())
	body.add_child(_side_column())
	status = UI.label("", 16, ART["blue"])
	root.add_child(status)
	var first := _first_focus(self)
	if first != null:
		UI.grab(first)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.goto("title")
		get_viewport().set_input_as_handled()


func _first_focus(node: Node) -> Control:
	if node is Button and not (node as Button).disabled:
		return node
	for child in node.get_children():
		var found := _first_focus(child)
		if found != null:
			return found
	return null


func _living_column() -> Control:
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.size_flags_stretch_ratio = 1.4
	wrap.add_child(UI.label("Living officers", 18))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wrap.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	for oid in Game.session.living_ids():
		list.add_child(_officer_row(str(oid), false))
	return wrap


func _side_column() -> Control:
	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.custom_minimum_size = Vector2(320, 0)
	wrap.add_child(UI.label("Train selected officer", 18))
	var skills := GridContainer.new()
	skills.columns = 2
	wrap.add_child(skills)
	for sid in Game.session.data.skill_ids:
		var skill := str(sid)
		var btn := UI.button(_skill_name(skill))
		btn.custom_minimum_size = Vector2(150, 40)
		btn.pressed.connect(func(): _train(skill))
		skills.add_child(btn)
	var release := UI.button("Release selected")
	release.pressed.connect(_release)
	wrap.add_child(release)
	wrap.add_child(UI.label("Ghosts", 18, ART["ghost"]))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wrap.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var ghosts: Array = Game.session.ghost_ids()
	if ghosts.is_empty():
		list.add_child(UI.label("None yet. Release keeps a pedigree ghost.", 14, ART["muted"]))
	for oid in ghosts:
		list.add_child(_officer_row(str(oid), true))
	return wrap


func _officer_row(oid: String, ghost: bool) -> Control:
	var who: Dictionary = Game.session.living(oid)
	if who.is_empty():
		who = Game.session.barracks["ghosts"][oid]
	var rank := _rank_name(str(who.get("rank_id", "")))
	var text := "%s    %s    Wis %s" % [Game.session.display_name(who), rank, Game.session.show_whole(float(who.get("wisdom", 0)))]
	if ghost:
		text = "Ghost  " + text
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(44, 52)
	var style := StyleBoxFlat.new()
	style.bg_color = UI.heraldry_secondary()
	style.border_color = UI.heraldry_primary()
	style.set_border_width_all(4)
	frame.add_theme_stylebox_override("panel", style)
	row.add_child(frame)
	var btn := UI.button(text)
	btn.custom_minimum_size = Vector2(0, 56)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if not ghost:
		btn.pressed.connect(func():
			Game.selected_officer = oid
			Game.army_officer = oid
			status.text = "Selected %s" % Game.session.display_name(who)
		)
	else:
		btn.disabled = true
	row.add_child(btn)
	return row


func _train(skill: String) -> void:
	var step: Dictionary = Game.train_selected(skill)
	if bool(step.get("ok", false)):
		status.text = "Trained %s." % _skill_name(skill)
		Game.goto("barracks")
	else:
		status.text = "Training refused: %s" % str(step.get("reason", ""))


func _release() -> void:
	var step: Dictionary = Game.session.release_officer(Game.selected_officer)
	if bool(step.get("ok", false)):
		Game.persist()
		if not Game.session.living_ids().is_empty():
			Game.selected_officer = str(Game.session.living_ids()[0])
		Game.goto("barracks")
	else:
		status.text = "Release refused: %s" % str(step.get("reason", ""))


func _skill_name(skill: String) -> String:
	var table: Dictionary = Game.data.parsed["skills"]["skills"]
	if table.has(skill):
		return str(table[skill].get("name", skill))
	return skill


func _rank_name(rank_id: String) -> String:
	for row in Game.data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank_id:
			return str(row["name"])
	return rank_id
