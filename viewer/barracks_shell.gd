extends Node2D
## Title, barracks roster, and breeding preview. Art comes from the production pack.

const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const ArtLib = preload("res://viewer/art_lib.gd")
const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")

var shot := "menu"
var out_dir := ""
var session
var data
var art
var child_id := ""


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_read_args()
	art = ArtLib.new()
	if not art.load_all():
		get_tree().quit(1)
		return
	data = BalanceData.create()
	var officers = OfficerRecord.new(data)
	session = Session.new(data, Breeding.new(data, officers), officers)
	session.new_game("LOC-QA-SCOPE-0001", "Hawthorne")
	if shot == "roster" or shot == "breed" or shot == "cap" or shot == "all" or shot == "bred":
		var skill := str(data.skill_ids[0])
		session.train(str(session.living_ids()[0]), skill)
	if shot == "bred" or shot == "breed":
		_ensure_child()
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if shot == "all":
		for name in ["menu", "roster", "breed", "cap"]:
			shot = name
			if name == "breed":
				_ensure_child()
			queue_redraw()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			_save("%s.png" % name)
	else:
		_save("%s.png" % shot)
	get_tree().quit(0)


func _ensure_child() -> void:
	if child_id != "":
		return
	var ids: Array = session.living_ids()
	if ids.size() < 2:
		return
	var need := int(data.parsed["breeding"]["limits"]["min_battles_to_breed"])
	for i in 2:
		var who: Dictionary = session.living(str(ids[i]))
		who["battles"] = need
		session.barracks["living"][str(ids[i])] = who
	var step: Dictionary = session.breed_pair(str(ids[0]), str(ids[1]))
	if bool(step.get("ok", false)):
		child_id = str(step.get("child", {}).get("id", ""))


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
	if shot == "menu":
		_menu(font, rect.size.x, rect.size.y)
	elif shot == "breed":
		_breed(font, rect.size.x, rect.size.y)
	else:
		_roster(font, rect.size.x, rect.size.y, shot == "cap")


func _menu(font: Font, w: float, h: float) -> void:
	art.draw_texture_rect(self, "backdrops/backdrop_title_war_room_00.png", Rect2(0, 0, w, h))
	draw_string(font, Vector2(72, 118), "Line of Command", HORIZONTAL_ALIGNMENT_LEFT, 520, 42, ART["ink"])
	draw_string(font, Vector2(72, 162), "A house of officers", HORIZONTAL_ALIGNMENT_LEFT, 400, 22, ART["muted"])
	var items := [
		["barracks", "New barracks"],
		["archive", "Continue"],
		["quit", "Quit"],
	]
	for i in items.size():
		var y := 210.0 + float(i) * 78.0
		art.draw_paper(self, Rect2(72, y, 360, 60))
		if str(items[i][0]) == "quit":
			_draw_quit_icon(Vector2(108, y + 30))
		else:
			art.draw_icon(self, art.icon_rel("menu", str(items[i][0])), Vector2(108, y + 30), 36)
		_text(font, 136, y + 38, str(items[i][1]), 20, ART["ink"], 280)
	draw_rect(Rect2(w - 312, h - 372, 264, 324), Color(0.93, 0.89, 0.78))
	draw_rect(Rect2(w - 312, h - 372, 264, 324), Color(0.72, 0.56, 0.22), false, 4.0)
	art.draw_named(self, "hawthorne", Rect2(w - 300, h - 360, 240, 300))


func _roster(font: Font, w: float, h: float, at_cap: bool) -> void:
	art.draw_texture_rect(self, "backdrops/backdrop_barracks_room_00.png", Rect2(0, 0, w, h))
	if at_cap:
		session.pad_living(session.roster_cap())
		session.release_officer(str(session.living_ids()[0]))
		session.pad_living(session.roster_cap())
	art.draw_paper(self, Rect2(16, 12, w - 32, 52))
	var clicks := int(session.day.get("clicks", 0))
	var title := "Roster  %d / %d living    training clicks today %d" % [session.living_count(), session.roster_cap(), clicks]
	_text(font, 28, 46, title, 22, ART["ink"], w)
	art.draw_icon(self, art.icon_rel("menu", "barracks"), Vector2(w - 48, 38), 32)
	var ids: Array = session.living_ids()
	var row_h := 100.0
	if ids.size() > 6:
		row_h = 30.0
	for i in ids.size():
		if row_h < 40.0:
			_text(font, 28, 92.0 + float(i) * row_h, "%d  %s" % [i + 1, session.display_name(session.living(str(ids[i])))], 14, ART["ink"], w * 0.55)
		else:
			_officer_card(font, str(ids[i]), 24, 76.0 + float(i) * row_h, w * 0.58, false)
	art.draw_paper(self, Rect2(w * 0.62, 76, w * 0.35, h - 100))
	_text(font, w * 0.64, 108, "Ghosts", 22, ART["ghost"], w * 0.3)
	var ghosts: Array = session.ghost_ids()
	if ghosts.is_empty():
		_text(font, w * 0.64, 148, "None yet. Release keeps a pedigree ghost.", 16, ART["muted"], w * 0.32)
	for i in ghosts.size():
		_text(font, w * 0.64, 148.0 + float(i) * 22.0, "ghost  %s" % session.display_name(session.barracks["ghosts"][str(ghosts[i])]), 14, ART["ghost"], w * 0.32)


func _breed(font: Font, w: float, h: float) -> void:
	art.draw_texture_rect(self, "backdrops/backdrop_barracks_room_00.png", Rect2(0, 0, w, h))
	art.draw_paper(self, Rect2(16, 12, w - 32, h - 24))
	var ids: Array = session.living_ids()
	var left := str(ids[0])
	var right := str(ids[1])
	_text(font, 28, 44, "Breeding preview", 22, ART["ink"], w)
	_text(font, 28, 74, "%s  x  %s" % [session.display_name(session.living(left)), session.display_name(session.living(right))], 18, ART["blue"], w)
	var ped: Dictionary = session.breeding.pedigree(session.barracks)
	var ranks: Array = data.parsed["ranks"]["ranks"]
	_text(font, 28, 92, "Parent A", 13, ART["blue"], 96)
	_text(font, 140, 92, "Parent B", 13, ART["blue"], 96)
	art.draw_portrait(self, session.living(left), ped, ranks, Rect2(28, 108, 96, 120))
	art.draw_portrait(self, session.living(right), ped, ranks, Rect2(140, 108, 96, 120))
	if child_id != "" and session.living(child_id).size() > 0:
		_text(font, 252, 92, "Child / Preview", 13, ART["blue"], 120)
		art.draw_portrait(self, session.living(child_id), ped, ranks, Rect2(252, 108, 96, 120))
		_text(font, 252, 248, session.display_name(session.living(child_id)), 14, ART["ink"], 120)
	_rank_label(font, session.living(left), 28, 248)
	_rank_label(font, session.living(right), 140, 248)
	var view: Dictionary = session.preview_pair(left, right)
	var marks: Array = data.parsed["breeding"]["preview"]["show_percentiles"]
	var head := "attribute"
	for mark in marks:
		head += "    p%s" % str(int(mark))
	_text(font, 380, 110, head, 16, ART["muted"], w)
	var y := 138.0
	var attrs: Dictionary = view["attributes"]
	for id in data.innate_ids:
		var row: Dictionary = attrs[str(id)]
		var line: String = session.label_attr(str(id))
		for mark in marks:
			line += "    %s" % session.show_whole(float(row[int(mark)]))
		_text(font, 380, y, line, 16, ART["ink"], w * 0.5)
		y += 26.0
	y = 280.0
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
	_text(font, w * 0.55, 280, "Trait odds", 18, ART["ink"], w * 0.4)
	var oy := 312.0
	var shown := 0
	for allele in odds.keys():
		if shown > 7:
			break
		var name := str(allele)
		if data.trait_by_id.has(str(allele)):
			name = str(data.trait_by_id[str(allele)]["name"])
		_text(font, w * 0.55, oy, "%s  %s" % [name, str(odds[allele])], 16, ART["ink"], w * 0.4)
		oy += 26.0
		shown += 1
	var skill_x := 28.0
	for sid in data.skill_ids:
		art.draw_icon(self, art.icon_rel("skill", str(sid)), Vector2(skill_x + 16, h - 52), 24)
		var lv := float(session.living(left).get("skills", {}).get(str(sid), 0))
		_text(font, skill_x, h - 24, session.show_tenth(lv), 12, ART["muted"], 48)
		skill_x += 56.0


func _officer_card(font: Font, oid: String, x: float, y: float, w: float, ghost: bool) -> void:
	var who: Dictionary = session.living(oid)
	if who.is_empty():
		who = session.barracks["ghosts"][oid]
	art.draw_paper(self, Rect2(x, y, w, 92))
	var bar: Color = ART["blue"]
	if ghost:
		bar = ART["ghost"]
	draw_rect(Rect2(x, y, 8, 92), bar)
	var ped: Dictionary = session.breeding.pedigree(session.barracks)
	art.draw_portrait(self, who, ped, data.parsed["ranks"]["ranks"], Rect2(x + 14, y + 6, 64, 80))
	var rank_id := str(who.get("rank_id", ""))
	art.draw_icon(self, art.rank_icon_rel(rank_id), Vector2(x + 96, y + 28), 28)
	var rank := _rank_name(rank_id)
	var label := "%s    %s    Wis %s" % [session.display_name(who), rank, session.show_whole(float(who.get("wisdom", 0)))]
	if ghost:
		label = "ghost  " + label
	_text(font, x + 116, y + 34, label, 16, ART["ink"], w - 128)
	var skill := str(data.skill_ids[0])
	var skill_name := skill
	var table: Dictionary = data.parsed["skills"]["skills"]
	if table.has(skill):
		skill_name = str(table[skill].get("name", skill))
	var skill_value := float(who.get("skills", {}).get(skill, 0))
	art.draw_icon(self, art.icon_rel("skill", skill), Vector2(x + 96, y + 64), 24)
	_text(font, x + 116, y + 70, "%s %s" % [skill_name, session.show_tenth(skill_value)], 14, ART["muted"], w - 128)


func _rank_label(font: Font, who: Dictionary, x: float, y: float) -> void:
	var rank_id := str(who.get("rank_id", ""))
	art.draw_icon(self, art.rank_icon_rel(rank_id), Vector2(x + 16, y), 22)
	_text(font, x + 30, y + 6, _rank_name(rank_id), 13, ART["ink"], 90)


func _rank_name(rank_id: String) -> String:
	for row in data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank_id:
			return str(row["name"])
	return rank_id


func _draw_quit_icon(center: Vector2) -> void:
	var path := "res://assets/art/icons/icon_menu_quit_00.png"
	var tex: Texture2D = art.tex("icons/icon_menu_quit_00.png")
	if tex == null:
		var disk := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(disk):
			var img := Image.new()
			if img.load(disk) == OK:
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		draw_texture_rect(tex, Rect2(center.x - 18, center.y - 18, 36, 36), false)
	else:
		draw_rect(Rect2(center.x - 14, center.y - 14, 28, 28), ART["red"])


func _text(font: Font, x: float, y: float, text: String, size: int, color: Color, width: float) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)
