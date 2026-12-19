extends Node2D
## Today's map and the six assignments. Colors come from the shared palette.

const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")
const LaunchFlags = preload("res://scripts/launch_flags.gd")

var shot := "board"
var out_dir := ""
var session
var data
var opened: Dictionary = {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = _after_dash()
	var flags: Dictionary = LaunchFlags.parse_user_args(args)
	_read_shot(args)
	data = BalanceData.create()
	var officers = OfficerRecord.new(data)
	session = Session.new(data, Breeding.new(data, officers), officers)
	var scope := str(flags.get("scope_id", ""))
	if scope == "":
		scope = "LOC-QA-SCOPE-0001"
	session.new_game(scope, "Hawthorne")
	var iso := str(flags.get("clock", ""))
	if iso == "":
		iso = "2027-01-11T00:05:00Z"
	session.use_clock(iso)
	opened = session.open_assignments()
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if shot == "all":
		_save("board.png")
		_take_one()
		shot = "assigned"
		queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save("assigned.png")
		session.use_clock("2027-01-12T00:05:00Z")
		opened = session.open_assignments()
		shot = "nextday"
		queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save("nextday.png")
	else:
		_save("%s.png" % shot)
	get_tree().quit(0)


func _take_one() -> void:
	var ids: Array = session.living_ids()
	for oid in ids:
		var rank := str(session.living(str(oid)).get("rank_id", ""))
		for row in opened.get("options", []):
			var opt: Dictionary = row
			var allowed: Array = opt.get("eligible_ranks", [])
			if allowed.has(rank) and str(opt.get("status", "")) == "open":
				session.take_assignment(str(oid), str(opt.get("option_id", "")))
				opened = session.open_assignments()
				return


func _read_shot(args: PackedStringArray) -> void:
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
		out_dir = ProjectSettings.globalize_path("res://docs/qa/m3-3")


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
	print("M3_SHOT ", path, " ", img.get_width(), "x", img.get_height(), " err ", err, " day ", session.clock.day_index())


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var rect := get_viewport().get_visible_rect()
	draw_rect(Rect2(0, 0, rect.size.x, rect.size.y), ART["paper"])
	var title := "Assignments    day %s    battles left %s" % [str(session.clock.day_index()), str(session.remaining_ranked())]
	_text(font, 24, 32, title, 20, ART["ink"], rect.size.x)
	_map(font, 24, 48, rect.size.x * 0.42)
	_board(font, rect.size.x * 0.46, 48, rect.size.x * 0.52)


func _map(font: Font, x: float, y: float, w: float) -> void:
	_text(font, x, y + 16, "Campaign map", 16, ART["ink"], w)
	var places: Array = data.parsed["campaign"]["locations"]
	var cols := 2
	for i in places.size():
		var loc: Dictionary = places[i]
		var col := i % cols
		var row := int(float(i) / float(cols))
		var cx := x + float(col) * (w / float(cols))
		var cy := y + 28 + float(row) * 78.0
		var on := _on_board(str(loc["id"]))
		var fill: Color = ART["panel"]
		if on:
			fill = ART["blue"]
		draw_rect(Rect2(cx, cy, w / float(cols) - 8, 70), fill)
		var ink: Color = ART["ink"]
		if on:
			ink = ART["panel"]
		_text(font, cx + 8, cy + 24, str(loc["name"]), 14, ink, w / float(cols) - 20)
		var note: String = session.label_terrain(str(loc["terrain"]))
		if bool(loc["fort"]):
			note += "  fort"
		if on:
			note += "  today"
		_text(font, cx + 8, cy + 48, note, 12, ink, w / float(cols) - 20)


func _board(font: Font, x: float, y: float, w: float) -> void:
	_text(font, x, y + 16, "Today's board", 16, ART["ink"], w)
	var opts: Array = opened.get("options", [])
	for i in opts.size():
		var opt: Dictionary = opts[i]
		var cy := y + 28 + float(i) * 78.0
		draw_rect(Rect2(x, cy, w - 16, 72), ART["panel"])
		var bar: Color = ART["blue"]
		if str(opt.get("status", "")) == "taken":
			bar = ART["red"]
		draw_rect(Rect2(x, cy, 8, 72), bar)
		var who := "open"
		if str(opt.get("status", "")) == "taken":
			who = _taker(str(opt.get("option_id", "")))
		var kind := str(opt.get("type", "")).capitalize()
		var head := "%s  %s" % [str(opt.get("location_name", "")), kind]
		_text(font, x + 16, cy + 22, head, 14, ART["ink"], w - 36)
		var mult: String = session.show_hundredth(float(opt.get("wisdom_win_mult", 0)))
		var sub := "%s  wisdom x%s  %s" % [_rank_name(str(opt.get("rank", ""))), mult, who]
		_text(font, x + 16, cy + 46, sub, 13, ART["muted"], w - 36)


func _on_board(loc_id: String) -> bool:
	for row in opened.get("options", []):
		if str((row as Dictionary).get("location_id", "")) == loc_id:
			return true
	return false


func _taker(option_id: String) -> String:
	var taken: Dictionary = session.assignments.taken
	var oid := str(taken.get(option_id, ""))
	if oid == "":
		return "taken"
	return session.display_name(session.living(oid))


func _rank_name(rank_id: String) -> String:
	for row in data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank_id:
			return str(row["name"])
	return rank_id


func _text(font: Font, x: float, y: float, text: String, size: int, color: Color, width: float) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)
