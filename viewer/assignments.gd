extends Node2D
## Today's map and the six assignments, drawn on the campaign painting.

const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const ArtLib = preload("res://viewer/art_lib.gd")
const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")
const LaunchFlags = preload("res://scripts/launch_flags.gd")

var shot := "board"
var out_dir := ""
var session
var data
var art
var opened: Dictionary = {}


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = _after_dash()
	var flags: Dictionary = LaunchFlags.player_flags(args)
	if str(flags.get("scope_id", "")) == "" and LaunchFlags.qa_enabled(args):
		flags = LaunchFlags.parse_user_args(args)
	_read_shot(args)
	art = ArtLib.new()
	if not art.load_all():
		get_tree().quit(1)
		return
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
	art.draw_texture_rect(self, "map/map_campaign_base_00.png", Rect2(0, 0, rect.size.x, rect.size.y))
	art.draw_paper(self, Rect2(12, 8, rect.size.x - 24, 40))
	var title := "Assignments    day %s    battles left %s" % [str(session.clock.day_index()), str(session.remaining_ranked())]
	_text(font, 24, 34, title, 20, ART["ink"], rect.size.x)
	art.draw_icon(self, art.icon_rel("menu", "campaign_map"), Vector2(rect.size.x - 36, 28), 28)
	_map(font, 16, 56, rect.size.x * 0.50)
	_board(font, rect.size.x * 0.52, 56, rect.size.x * 0.46)


func _map(font: Font, x: float, y: float, w: float) -> void:
	var places: Array = data.parsed["campaign"]["locations"]
	for i in places.size():
		var loc: Dictionary = places[i]
		var pin: Vector2 = art.MAP_PINS.get(str(loc["id"]), Vector2(x + 80, y + 80 + i * 20))
		# Pins are authored for the full 1280 map; keep them on the painting.
		var marker: String = art.marker_rel(str(loc["terrain"]), bool(loc["fort"]))
		var msz: Vector2 = art.size_of(marker)
		art.draw_texture_rect(self, marker, Rect2(pin.x - msz.x * 0.22, pin.y - msz.y * 0.22, msz.x * 0.44, msz.y * 0.44))
		var flag: String = art.flag_rel(str(loc["controller"]))
		var fsz: Vector2 = art.size_of(flag)
		art.draw_texture_rect(self, flag, Rect2(pin.x + 8, pin.y - fsz.y * 0.4, fsz.x * 0.4, fsz.y * 0.4))
		if _on_board(str(loc["id"])):
			art.draw_paper(self, Rect2(pin.x - 48, pin.y + 22, 110, 20))
			_text(font, pin.x - 44, pin.y + 36, str(loc["name"]), 11, ART["ink"], 104)


func _board(font: Font, x: float, y: float, w: float) -> void:
	art.draw_paper(self, Rect2(x, y, w - 8, 640))
	_text(font, x + 12, y + 24, "Today's board", 16, ART["ink"], w)
	var opts: Array = opened.get("options", [])
	for i in opts.size():
		var opt: Dictionary = opts[i]
		var cy := y + 36 + float(i) * 96.0
		draw_rect(Rect2(x + 8, cy, w - 28, 88), Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.6))
		var bar: Color = ART["blue"]
		if str(opt.get("status", "")) == "taken":
			bar = ART["red"]
		draw_rect(Rect2(x + 8, cy, 8, 88), bar)
		var who := "open"
		if str(opt.get("status", "")) == "taken":
			who = _taker(str(opt.get("option_id", "")))
		var kind := str(opt.get("type", "")).capitalize()
		var head := "%s  %s" % [str(opt.get("location_name", "")), kind]
		art.draw_icon(self, art.rank_icon_rel(str(opt.get("rank", ""))), Vector2(x + 32, cy + 22), 22)
		_text(font, x + 48, cy + 26, head, 14, ART["ink"], w - 70)
		var mult: String = session.show_hundredth(float(opt.get("wisdom_win_mult", 0)))
		var sub := "%s  wisdom x%s  %s" % [_rank_name(str(opt.get("rank", ""))), mult, who]
		_text(font, x + 20, cy + 52, sub, 13, ART["muted"], w - 50)
		art.draw_icon(self, art.icon_rel("terrain", str(opt.get("terrain", "open_field"))), Vector2(x + w - 40, cy + 28), 24)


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
