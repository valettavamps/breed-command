extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART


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
	UI.nav_bar(root, "archive")
	root.add_child(UI.label("Replay archive    %d battles" % Game.session.archive.size(), 22))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	if Game.session.archive.is_empty():
		list.add_child(UI.label("No battles fought yet.", 16, ART["muted"]))
	for i in Game.session.archive.size():
		var entry: Dictionary = Game.session.archive[i]
		var where := str(entry.get("location_name", Game.session.label_terrain(str(entry.get("terrain", "")))))
		var winner := str(entry.get("winner", ""))
		var outcome := "Draw"
		if winner == "A":
			outcome = "Victory"
		elif winner == "B":
			outcome = "Defeat"
		var btn := UI.button("%s    %s    %s" % [where, Game.session.label_terrain(str(entry.get("terrain", ""))), outcome])
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var index: int = i
		btn.pressed.connect(func():
			Game.battle_index = index
			Game.battle_replay = true
			Game.goto("battle")
		)
		list.add_child(btn)
	var first := _first_focus(self)
	if first != null:
		UI.grab(first)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.goto("barracks")
		get_viewport().set_input_as_handled()


func _first_focus(node: Node) -> Control:
	if node is Button and not (node as Button).disabled:
		return node
	for child in node.get_children():
		var found := _first_focus(child)
		if found != null:
			return found
	return null
