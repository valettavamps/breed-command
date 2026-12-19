extends Node2D
## Placeholder barracks. Colors live in ART so later art can replace them
## without touching the layout.

const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")

var shot := "menu"
var out_dir := ""
var session
var data


func _ready() -> void:
	_read_args()
	data = BalanceData.create()
	var officers = OfficerRecord.new(data)
	session = Session.new(data, Breeding.new(data, officers), officers)
	session.new_game("LOC-QA-SCOPE-0001", "Hawthorne")
	if shot == "roster" or shot == "breed" or shot == "cap" or shot == "all":
		var skill := str(data.skill_ids[0])
		session.train(str(session.living_ids()[0]), skill)
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if shot == "all":
		for name in ["menu", "roster", "breed", "cap"]:
			shot = name
			queue_redraw()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			_save("%s.png" % name)
	else:
		_save("%s.png" % shot)
	get_tree().quit(0)


func _read_args() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = _after_dash()
	var i := 0
	while i < args.size():
		if i + 1 >= args.size():
			break
		if str(args[i]) == "--shot":
			shot = str(args[i + 1])
		elif str(args[i]) == "--out-dir":
			out_dir = str(args[i + 1])
		i += 2
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("res://docs/qa/m3-1")


func _after_dash() -> PackedStringArray:
	var all := OS.get_cmdline_args()
	var out := PackedStringArray()
	var seen := false
	for a in all:
		if seen:
			out.append(str(a))
		elif str(a) == "--":
			seen = true
	return out


func _save(file_name: String) -> void:
	var path := out_dir.path_join(file_name)
	if not path.begins_with("/"):
		path = ProjectSettings.globalize_path("res://%s" % path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("M3_SHOT ", path, " ", img.get_width(), "x", img.get_height(), " err ", err)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var rect := get_viewport().get_visible_rect()
	draw_rect(Rect2(0, 0, rect.size.x, rect.size.y), ART["paper"])
	if shot == "menu":
		_menu(font, rect.size.x, rect.size.y)
	elif shot == "breed":
		_breed(font, rect.size.x)
	else:
		_roster(font, rect.size.x, shot == "cap")


func _menu(font: Font, w: float, h: float) -> void:
	draw_rect(Rect2(w * 0.35, 70, w * 0.3, 90), ART["blue"])
	_text(font, w * 0.35 + 16, 124, "Line of Command", 28, ART["panel"], w * 0.3)
	_text(font, 80, 200, "Barracks", 22, ART["ink"], w)
	for i in 3:
		var y := 250.0 + float(i) * 78.0
		draw_rect(Rect2(80, y, 360, 60), ART["panel"])
		draw_rect(Rect2(80, y, 8, 60), ART["blue"])
	_text(font, 104, 288, "New barracks", 20, ART["ink"], 300)
	_text(font, 104, 366, "Continue", 20, ART["ink"], 300)
	_text(font, 104, 444, "Quit", 20, ART["ink"], 300)
	_text(font, 80, h - 40, "Placeholder art", 16, ART["muted"], w)


func _roster(font: Font, w: float, at_cap: bool) -> void:
	if at_cap:
		session.pad_living(session.roster_cap())
		session.release_officer(str(session.living_ids()[0]))
		session.pad_living(session.roster_cap())
	var clicks := int(session.day.get("clicks", 0))
	var title := "Roster  %d / %d living    training clicks today %d" % [session.living_count(), session.roster_cap(), clicks]
	_text(font, 28, 40, title, 22, ART["ink"], w)
	var ids: Array = session.living_ids()
	var shown := ids.size()
	if shown > 8:
		shown = 8
	for i in shown:
		_officer_card(font, str(ids[i]), 28, 60.0 + float(i) * 70.0, w * 0.58, false)
	_text(font, w * 0.62, 40, "Ghosts", 22, ART["ghost"], w * 0.3)
	var ghosts: Array = session.ghost_ids()
	if ghosts.is_empty():
		_text(font, w * 0.62, 80, "None yet. Release keeps a pedigree ghost.", 16, ART["muted"], w * 0.34)
	for i in ghosts.size():
		if i > 4:
			break
		_officer_card(font, str(ghosts[i]), w * 0.62, 70.0 + float(i) * 70.0, w * 0.34, true)


func _breed(font: Font, w: float) -> void:
	var ids: Array = session.living_ids()
	var left := str(ids[0])
	var right := str(ids[1])
	_text(font, 28, 36, "Breeding preview", 22, ART["ink"], w)
	_text(font, 28, 68, "%s  x  %s" % [session.display_name(session.living(left)), session.display_name(session.living(right))], 18, ART["blue"], w)
	var view: Dictionary = session.preview_pair(left, right)
	var marks: Array = data.parsed["breeding"]["preview"]["show_percentiles"]
	var head := "attribute"
	for mark in marks:
		head += "    p%s" % str(int(mark))
	_text(font, 28, 104, head, 16, ART["muted"], w)
	var y := 132.0
	var attrs: Dictionary = view["attributes"]
	for id in data.innate_ids:
		var row: Dictionary = attrs[str(id)]
		var line: String = session.label_attr(str(id))
		for mark in marks:
			line += "    %s" % session.show_whole(float(row[int(mark)]))
		_text(font, 28, y, line, 16, ART["ink"], w * 0.6)
		y += 28.0
	y += 12.0
	_text(font, 28, y, "Carriers", 18, ART["ink"], w)
	y += 28.0
	var any_known := false
	for oid in [left, right]:
		var lines: Array = session.known_carrier_lines(str(oid))
		for line in lines:
			any_known = true
			var text := str(line)
			var mark := text.find(":")
			var body := text
			if mark >= 0:
				body = text.substr(mark + 1).strip_edges()
			_text(font, 28, y, "%s  %s" % [session.display_name(session.living(str(oid))), body], 16, ART["ink"], w)
			y += 24.0
	if not any_known:
		_text(font, 28, y, "No known carriers yet", 16, ART["muted"], w)
	var odds: Dictionary = view.get("trait_odds", {})
	_text(font, w * 0.55, 104, "Trait odds", 18, ART["ink"], w * 0.4)
	var oy := 140.0
	var shown := 0
	for allele in odds.keys():
		if shown > 7:
			break
		var name := str(allele)
		if data.trait_by_id.has(str(allele)):
			name = str(data.trait_by_id[str(allele)]["name"])
		_text(font, w * 0.55, oy, "%s  %s" % [name, str(odds[allele])], 16, ART["ink"], w * 0.4)
		oy += 28.0
		shown += 1


func _officer_card(font: Font, oid: String, x: float, y: float, w: float, ghost: bool) -> void:
	var who: Dictionary = session.living(oid)
	if who.is_empty():
		who = session.barracks["ghosts"][oid]
	var fill: Color = ART["panel"]
	var bar: Color = ART["blue"]
	if ghost:
		fill = Color(0.86, 0.84, 0.8)
		bar = ART["ghost"]
	draw_rect(Rect2(x, y, w, 62), fill)
	draw_rect(Rect2(x, y, 8, 62), bar)
	var rank := _rank_name(str(who.get("rank_id", "")))
	var label := "%s    %s    Wis %s" % [session.display_name(who), rank, session.show_whole(float(who.get("wisdom", 0)))]
	if ghost:
		label = "ghost  " + label
	_text(font, x + 16, y + 24, label, 16, ART["ink"], w - 24)
	var skill := str(data.skill_ids[0])
	var skill_name := skill
	var table: Dictionary = data.parsed["skills"]["skills"]
	if table.has(skill):
		skill_name = str(table[skill].get("name", skill))
	var skill_value := float(who.get("skills", {}).get(skill, 0))
	_text(font, x + 16, y + 48, "%s %s" % [skill_name, session.show_tenth(skill_value)], 14, ART["muted"], w - 24)


func _rank_name(rank_id: String) -> String:
	for row in data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank_id:
			return str(row["name"])
	return rank_id


func _text(font: Font, x: float, y: float, text: String, size: int, color: Color, width: float) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)
