extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

var status: Label
var oid := ""
var first_btn: Button


func _ready() -> void:
	UI.full_rect(self)
	UI.backdrop(self, Game.art, "backdrops/backdrop_barracks_room_00.png")
	oid = Game.army_officer
	if oid == "" or Game.session.living(oid).is_empty():
		if not Game.session.living_ids().is_empty():
			oid = str(Game.session.living_ids()[0])
			Game.army_officer = oid
	var army: Dictionary = Game.session.army_for(oid)
	if int(army.get("units", {}).get("infantry", 0)) + int(army.get("units", {}).get("cavalry", 0)) + int(army.get("units", {}).get("cannon", 0)) == 0:
		Game.session.set_army(oid, Game.session.suggest_army(oid), str(Game.data.stance_ids[0]))
		army = Game.session.army_for(oid)
	var margin := MarginContainer.new()
	UI.full_rect(margin)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)
	var paper := UI.paper_panel(margin)
	UI.full_rect(paper)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	paper.add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 8)
	scroll.add_child(root)
	UI.nav_bar(root, "army")
	var who: Dictionary = Game.session.living(oid)
	var spent: int = Game.data.army_points(army.get("units", {}))
	var budget: int = Game.session.rank_budget(oid)
	root.add_child(UI.label_line("Army builder    %s    budget %d    spent %d" % [Game.session.display_name(who), budget, spent], 22))
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_ALL
	var ids: Array = Game.session.living_ids()
	for i in ids.size():
		pick.add_item(Game.session.display_name(Game.session.living(str(ids[i]))), i)
		pick.set_item_metadata(i, str(ids[i]))
		if str(ids[i]) == oid:
			pick.select(i)
	pick.item_selected.connect(func(idx: int):
		Game.army_officer = str(pick.get_item_metadata(idx))
		Game.goto("army")
	)
	root.add_child(pick)
	for id in Game.data.unit_ids:
		root.add_child(_unit_row(str(id), army))
	root.add_child(UI.label_line("Stance", 18))
	var stances := HBoxContainer.new()
	stances.add_theme_constant_override("separation", 8)
	root.add_child(stances)
	for sid in Game.data.stance_ids:
		var stance := str(sid)
		var btn := UI.button(_stance_name(stance), Game.art.tex(Game.art.icon_rel("stance", stance)))
		btn.custom_minimum_size = Vector2(160, 44)
		btn.pressed.connect(func(): _set_stance(stance))
		stances.add_child(btn)
		if first_btn == null:
			first_btn = btn
	root.add_child(UI.label_line("Formations (chosen by the officer in battle)", 16, ART["muted"]))
	var forms := HBoxContainer.new()
	forms.add_theme_constant_override("separation", 10)
	root.add_child(forms)
	for fid in Game.data.formation_ids:
		var cell := VBoxContainer.new()
		var icon := TextureRect.new()
		icon.texture = Game.art.tex(Game.art.icon_rel("formation", str(fid)))
		icon.custom_minimum_size = Vector2(36, 36)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cell.add_child(icon)
		cell.add_child(UI.label_line(_formation_name(str(fid)), 12))
		forms.add_child(cell)
	var fight := UI.button("Skirmish")
	fight.pressed.connect(_skirmish)
	root.add_child(fight)
	status = UI.label(_skirmish_line(), 16, ART["ink"])
	root.add_child(status)
	if first_btn != null:
		UI.grab(first_btn)
	else:
		UI.grab(pick)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.goto("barracks")
		get_viewport().set_input_as_handled()


func _unit_row(unit_id: String, army: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size = Vector2(0, 44)
	var icon := TextureRect.new()
	icon.texture = Game.art.tex(Game.art.icon_rel("unit", unit_id))
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var count := int(army.get("units", {}).get(unit_id, 0))
	var lab := UI.label_line("%s    %d" % [str(Game.data.unit_name.get(unit_id, unit_id)), count], 18)
	lab.custom_minimum_size = Vector2(220, 32)
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lab)
	var minus := UI.button("−")
	minus.custom_minimum_size = Vector2(48, 40)
	minus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	minus.pressed.connect(func(): _bump(unit_id, -1))
	row.add_child(minus)
	var plus := UI.button("+")
	plus.custom_minimum_size = Vector2(48, 40)
	plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plus.pressed.connect(func(): _bump(unit_id, 1))
	row.add_child(plus)
	if first_btn == null:
		first_btn = plus
	return row


func _bump(unit_id: String, delta: int) -> void:
	var army: Dictionary = Game.session.army_for(oid)
	var units: Dictionary = army.get("units", {}).duplicate(true)
	units[unit_id] = max(0, int(units.get(unit_id, 0)) + delta)
	if Game.session.set_army(oid, units, str(army.get("stance", Game.data.stance_ids[0]))):
		Game.persist()
		Game.goto("army")


func _set_stance(stance: String) -> void:
	var army: Dictionary = Game.session.army_for(oid)
	if Game.session.set_army(oid, army.get("units", {}), stance):
		Game.persist()
		Game.goto("army")


func _skirmish() -> void:
	Game.last_skirmish = Game.session.skirmish(oid)
	Game.persist()
	Game.goto("army")


func _skirmish_line() -> String:
	var result: Dictionary = Game.last_skirmish
	if result.is_empty():
		result = Game.session.last_skirmish
	if result.is_empty():
		return "Skirmish is free and writes nothing to the officer."
	var winner := str(result.get("winner", ""))
	var line := "Draw. Officer record unchanged."
	if winner == "A":
		line = "Your officer holds the field. Officer record unchanged."
	elif winner == "B":
		line = "The enemy holds the field. Officer record unchanged."
	return line


func _stance_name(sid: String) -> String:
	var table: Dictionary = Game.data.parsed["stances"]["stances"]
	if table.has(sid):
		return str(table[sid].get("name", sid))
	return sid


func _formation_name(fid: String) -> String:
	var table: Dictionary = Game.data.parsed["formations"]["formations"]
	if table.has(fid):
		return str(table[fid].get("name", fid))
	return fid
