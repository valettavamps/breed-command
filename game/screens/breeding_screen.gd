extends Control

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

var status: Label
var preview_box: VBoxContainer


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
	UI.nav_bar(root, "breeding")
	root.add_child(UI.label("Breeding preview", 24))
	var ids: Array = Game.session.living_ids()
	if Game.breed_left == "" and ids.size() > 0:
		Game.breed_left = str(ids[0])
	if Game.breed_right == "" and ids.size() > 1:
		Game.breed_right = str(ids[1])
	var picks := HBoxContainer.new()
	picks.add_theme_constant_override("separation", 12)
	root.add_child(picks)
	picks.add_child(_parent_picker("Parent A", true))
	picks.add_child(_parent_picker("Parent B", false))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	preview_box = VBoxContainer.new()
	preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(preview_box)
	_fill_preview()
	var breed := UI.button("Confirm breed")
	breed.pressed.connect(_breed)
	root.add_child(breed)
	status = UI.label("", 16, ART["blue"])
	root.add_child(status)
	var picks_opt := picks.get_child(0)
	if picks_opt != null:
		for child in picks_opt.get_children():
			if child is OptionButton:
				UI.grab(child)
				break


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.goto("barracks")
		get_viewport().set_input_as_handled()


func _parent_picker(caption: String, left: bool) -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(UI.label(caption, 16, ART["blue"]))
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_ALL
	var ids: Array = Game.session.living_ids()
	var current := Game.breed_left if left else Game.breed_right
	var selected := 0
	for i in ids.size():
		var oid := str(ids[i])
		opt.add_item("%s  %s" % [Game.session.display_name(Game.session.living(oid)), _rank_name(str(Game.session.living(oid).get("rank_id", "")))], i)
		opt.set_item_metadata(i, oid)
		if oid == current:
			selected = i
	opt.select(selected)
	opt.item_selected.connect(func(idx: int):
		var oid := str(opt.get_item_metadata(idx))
		if left:
			Game.breed_left = oid
		else:
			Game.breed_right = oid
		_fill_preview()
	)
	col.add_child(opt)
	return col


func _fill_preview() -> void:
	for child in preview_box.get_children():
		child.queue_free()
	if Game.breed_left == "" or Game.breed_right == "" or Game.breed_left == Game.breed_right:
		preview_box.add_child(UI.label("Choose two different living officers.", 16, ART["muted"]))
		return
	var left: Dictionary = Game.session.living(Game.breed_left)
	var right: Dictionary = Game.session.living(Game.breed_right)
	var portraits := HBoxContainer.new()
	portraits.add_theme_constant_override("separation", 24)
	preview_box.add_child(portraits)
	portraits.add_child(_portrait_card("Parent A", left))
	portraits.add_child(_portrait_card("Parent B", right))
	portraits.add_child(_portrait_card("Child / Preview", left, "Offspring preview"))
	var view: Dictionary = Game.session.preview_pair(Game.breed_left, Game.breed_right)
	var marks: Array = Game.data.parsed["breeding"]["preview"]["show_percentiles"]
	var head := "Attribute"
	for mark in marks:
		head += "    p%s" % str(int(mark))
	preview_box.add_child(UI.label(head, 16, ART["muted"]))
	var attrs: Dictionary = view.get("attributes", {})
	for id in Game.data.innate_ids:
		var row: Dictionary = attrs.get(str(id), {})
		var line: String = Game.session.label_attr(str(id))
		for mark in marks:
			line += "    %s" % Game.session.show_whole(float(row.get(int(mark), 0)))
		preview_box.add_child(UI.label(line, 16))
	preview_box.add_child(UI.label("Carriers", 18))
	var any := false
	for oid in [Game.breed_left, Game.breed_right]:
		for line in Game.session.known_carrier_lines(str(oid)):
			any = true
			var text := str(line)
			var mark := text.find(":")
			var body := text
			if mark >= 0:
				body = text.substr(mark + 1).strip_edges()
			preview_box.add_child(UI.label("%s  %s" % [Game.session.display_name(Game.session.living(str(oid))), body], 15))
	if not any:
		preview_box.add_child(UI.label("No known carriers yet", 15, ART["muted"]))
	preview_box.add_child(UI.label("Trait odds", 18))
	var odds: Dictionary = view.get("trait_odds", {})
	var shown := 0
	for allele in odds.keys():
		if shown > 7:
			break
		var name := str(allele)
		if Game.data.trait_by_id.has(str(allele)):
			name = str(Game.data.trait_by_id[str(allele)]["name"])
		preview_box.add_child(UI.label("%s  %s" % [name, str(odds[allele])], 15))
		shown += 1
	var skills := HBoxContainer.new()
	skills.add_theme_constant_override("separation", 10)
	preview_box.add_child(skills)
	for sid in Game.data.skill_ids:
		var skill := str(sid)
		var cell := VBoxContainer.new()
		var icon := TextureRect.new()
		icon.texture = Game.art.tex(Game.art.icon_rel("skill", skill))
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cell.add_child(icon)
		var lv := float(left.get("skills", {}).get(skill, 0))
		var rv := float(right.get("skills", {}).get(skill, 0))
		cell.add_child(UI.label("%s / %s" % [Game.session.show_tenth(lv), Game.session.show_tenth(rv)], 12, ART["muted"]))
		skills.add_child(cell)


func _portrait_card(caption: String, who: Dictionary, under := "") -> Control:
	var col := VBoxContainer.new()
	var cap := UI.label(caption, 14, ART["blue"])
	cap.custom_minimum_size = Vector2(110, 20)
	col.add_child(cap)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(96, 120)
	col.add_child(holder)
	var ped: Dictionary = Game.session.breeding.pedigree(Game.session.barracks)
	# Draw via a small portrait Control.
	var pic := _PortraitDraw.new()
	pic.custom_minimum_size = Vector2(96, 120)
	pic.officer = who
	pic.pedigree = ped
	col.add_child(pic)
	var foot := under
	if foot == "":
		foot = "%s  %s" % [Game.session.display_name(who), _rank_name(str(who.get("rank_id", "")))]
	col.add_child(UI.label(foot, 13))
	return col


func _breed() -> void:
	var step: Dictionary = Game.session.breed_pair(Game.breed_left, Game.breed_right)
	if bool(step.get("ok", false)):
		Game.persist()
		status.text = "Child %s joined the barracks." % Game.session.display_name(step.get("child", {}))
		Game.goto("breeding")
	else:
		status.text = "Breed refused: %s" % str(step.get("reason", ""))


func _rank_name(rank_id: String) -> String:
	for row in Game.data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank_id:
			return str(row["name"])
	return rank_id


class _PortraitDraw extends Control:
	var officer: Dictionary = {}
	var pedigree: Dictionary = {}

	func _draw() -> void:
		if officer.is_empty() or Game.art == null:
			return
		Game.art.draw_portrait(self, officer, pedigree, Game.data.parsed["ranks"]["ranks"], Rect2(0, 0, size.x, size.y))
		var secondary: Color = Game.heraldry_color(str(Game.session.heraldry.get("secondary", "gold")))
		var primary: Color = Game.heraldry_color(str(Game.session.heraldry.get("primary", "navy")))
		draw_rect(Rect2(0, 0, size.x, size.y), secondary, false, 3.0)
		draw_rect(Rect2(2, 2, size.x - 4, size.y - 4), primary, false, 3.0)
