extends Node2D
## Campaign map with production terrain, markers, and faction flags.

const Board = preload("res://scripts/campaign_board.gd")
const BalanceData = preload("res://scripts/balance_data.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const Civil = preload("res://scripts/civil_time.gd")
const ArtLib = preload("res://viewer/art_lib.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const MapLabels = preload("res://game/map_labels.gd")

var board: Dictionary = {}
var locations: Array = []
var scenarios: Dictionary = {}
var data
var art
var out_path := ""
var label_rows: Array = []
var check_labels := false


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_read_args()
	art = ArtLib.new()
	if not art.load_all():
		get_tree().quit(1)
		return
	data = BalanceData.create()
	if data == null:
		push_error("campaign data failed")
		get_tree().quit(1)
		return
	locations = data.parsed["campaign"]["locations"]
	scenarios = data.parsed["scenarios"]["scenarios"]
	board = _load_or_build(data)
	queue_redraw()
	if check_labels:
		_layout_labels()
		var plates: Array = MapLabels.plates_of(label_rows)
		var overlaps: int = MapLabels.overlap_count(plates)
		var rect := get_viewport().get_visible_rect()
		var board := Rect2(rect.size.x * 0.68 - 8.0, 8.0, rect.size.x * 0.32 + 8.0, rect.size.y - 16.0)
		var blocked := 0
		for plate in plates:
			if (plate as Rect2).intersects(board):
				blocked += 1
		var pin_hits: int = MapLabels.pin_overlap_count(label_rows, 22.0)
		print("MAP_LABELS viewer plates=", plates.size(), " overlaps=", overlaps, " blocked=", blocked, " pin_hits=", pin_hits)
		get_tree().quit(0 if overlaps == 0 and blocked == 0 and pin_hits == 0 and plates.size() >= 10 else 1)
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save()
	get_tree().quit(0)


func _read_args() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = _after_dash()
	var i := 0
	while i < args.size():
		var a := str(args[i])
		if a == "--check-labels":
			check_labels = true
			i += 1
			continue
		if i + 1 < args.size() and a == "--out":
			out_path = str(args[i + 1])
		i += 2
	if out_path == "":
		out_path = ProjectSettings.globalize_path("res://docs/qa/ac7-screen-board.png")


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


func _load_or_build(data) -> Dictionary:
	var clock := GameClock.new()
	var unix := Civil.unix_from_iso("2026-11-23T00:00:00Z")
	clock.set_synced(unix, unix)
	var low := ""
	var best := 0
	for row in data.parsed["ranks"]["ranks"]:
		var order := int(row["order"])
		if low == "" or order < best:
			low = str(row["id"])
			best = order
	return Board.generate(data, "LOC-QA-SCOPE-0001", clock.day_index(), [low])


func _save() -> void:
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var err := img.save_png(out_path)
	print("AC7_SHOT ", out_path, " ", img.get_width(), "x", img.get_height(), " err ", err, " options ", (board.get("options", []) as Array).size())


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var rect := get_viewport().get_visible_rect()
	var w := rect.size.x
	var h := rect.size.y
	art.draw_texture_rect(self, "map/map_campaign_base_00.png", Rect2(0, 0, w, h))
	art.draw_paper(self, Rect2(16, 12, 520, 78))
	draw_string(font, Vector2(28, 42), "General Hawthorne's assignments", HORIZONTAL_ALIGNMENT_LEFT, 500, 24, ART["ink"])
	var sub := "Day %s    today's assignments" % str(int(board.get("day_index", 0)))
	draw_string(font, Vector2(28, 72), sub, HORIZONTAL_ALIGNMENT_LEFT, 500, 16, ART["muted"])
	draw_rect(Rect2(12, 92, 108, 132), Color(0.93, 0.89, 0.78))
	draw_rect(Rect2(12, 92, 108, 132), Color(0.72, 0.56, 0.22), false, 3.0)
	art.draw_named(self, "hawthorne", Rect2(18, 98, 96, 120))
	art.draw_icon(self, art.icon_rel("menu", "campaign_map"), Vector2(130, 118), 32)
	_draw_pins(font)
	_draw_board(font, w * 0.68, 16, w * 0.30, h - 32)


func _layout_labels() -> void:
	var rect := get_viewport().get_visible_rect()
	var w := rect.size.x
	var h := rect.size.y
	var pins: Array = []
	for i in locations.size():
		var loc: Dictionary = locations[i]
		var id := str(loc["id"])
		var pin: Vector2 = art.MAP_PINS.get(id, Vector2(200 + i * 40, 360))
		pins.append({"id": id, "name": str(loc["name"]), "at": pin})
	var board := Rect2(w * 0.68 - 8.0, 8.0, w * 0.32 + 8.0, h - 16.0)
	var header := Rect2(8.0, 8.0, 536.0, 220.0)
	var bounds := Rect2(8.0, 8.0, w * 0.68 - 20.0, h - 16.0)
	label_rows = MapLabels.layout(pins, bounds, [board, header], 120.0, 168.0, 40.0, 12, 32.0)


func plate_rects() -> Array:
	_layout_labels()
	return MapLabels.plates_of(label_rows)


func _draw_pins(font: Font) -> void:
	_layout_labels()
	for i in locations.size():
		var loc: Dictionary = locations[i]
		var id := str(loc["id"])
		var pin: Vector2 = art.MAP_PINS.get(id, Vector2(200 + i * 40, 360))
		var marker: String = art.marker_rel(str(loc["terrain"]), bool(loc["fort"]))
		var msz: Vector2 = art.size_of(marker)
		art.draw_texture_rect(self, marker, Rect2(pin.x - msz.x * 0.22, pin.y - msz.y * 0.22, msz.x * 0.44, msz.y * 0.44))
		var flag: String = art.flag_rel(controller_of(loc))
		var fsz: Vector2 = art.size_of(flag)
		# Flag pivot is the bottom of the pole.
		art.draw_texture_rect(self, flag, Rect2(pin.x + 18, pin.y - fsz.y * 0.42, fsz.x * 0.32, fsz.y * 0.32))
		art.draw_icon(self, art.icon_rel("terrain", str(loc["terrain"])), Vector2(pin.x - 28, pin.y - 8), 18)
	for i in locations.size():
		var loc: Dictionary = locations[i]
		var id := str(loc["id"])
		var pin: Vector2 = art.MAP_PINS.get(id, Vector2(200 + i * 40, 360))
		var on_board := _on_board(id)
		var ink: Color = ART["ink"]
		var plate := Rect2(pin.x - 84.0, pin.y + 16.0, 168.0, 40.0)
		if i < label_rows.size():
			plate = label_rows[i].get("plate", plate)
		art.draw_paper(self, plate)
		draw_string(font, Vector2(plate.position.x + 4, plate.position.y + 16), str(loc["name"]), HORIZONTAL_ALIGNMENT_LEFT, plate.size.x - 8.0, 12, ink)
		var note := _terrain_name(str(loc["terrain"]))
		if bool(loc["fort"]):
			note += " fort"
		if on_board:
			note += " · today"
		draw_string(font, Vector2(plate.position.x + 4, plate.position.y + 32), note, HORIZONTAL_ALIGNMENT_LEFT, plate.size.x - 8.0, 11, ART["muted"])


func _draw_board(font: Font, x: float, y: float, w: float, h: float) -> void:
	art.draw_paper(self, Rect2(x, y, w, h))
	draw_string(font, Vector2(x + 12, y + 28), "Today's board", HORIZONTAL_ALIGNMENT_LEFT, w - 24, 20, ART["ink"])
	var opts: Array = board.get("options", [])
	for i in opts.size():
		var opt: Dictionary = opts[i]
		var cy := y + 44 + float(i) * 100
		draw_rect(Rect2(x + 10, cy, w - 20, 92), Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.55))
		draw_rect(Rect2(x + 10, cy, 8, 92), ART["blue"])
		var rank_id := str(opt.get("rank", ""))
		art.draw_icon(self, art.rank_icon_rel(rank_id), Vector2(x + 36, cy + 22), 24)
		var title := "%s  %s" % [str(opt.get("location_name", "")), str(opt.get("type", "")).capitalize()]
		draw_string(font, Vector2(x + 52, cy + 26), title, HORIZONTAL_ALIGNMENT_LEFT, w - 70, 15, ART["ink"])
		var sub := "%s  %d points  wisdom x%s" % [_rank_name(rank_id), int(opt.get("point_budget", 0)), _hundredth(float(opt.get("wisdom_win_mult", 0)))]
		if str(opt.get("type", "")) == "scenario" and scenarios.has(str(opt.get("scenario_id", ""))):
			var atk := int(scenarios[str(opt["scenario_id"])]["attacker"]["point_budget"])
			sub = "%s  attacker %s" % [sub, str(atk)]
		draw_string(font, Vector2(x + 24, cy + 52), sub, HORIZONTAL_ALIGNMENT_LEFT, w - 40, 13, ART["muted"])
		var brief := str(opt.get("brief", ""))
		draw_multiline_string(font, Vector2(x + 24, cy + 68), brief, HORIZONTAL_ALIGNMENT_LEFT, w - 40, 12, 2, ART["ink"])
		art.draw_icon(self, art.icon_rel("terrain", str(opt.get("terrain", "open_field"))), Vector2(x + w - 36, cy + 24), 24)


func controller_of(loc: Dictionary) -> String:
	return str(loc["controller"])


func _terrain_name(id: String) -> String:
	var table: Dictionary = {}
	if data != null:
		table = data.parsed["terrain"]["terrain"]
	if table.has(id) and table[id] is Dictionary:
		return str(table[id].get("name", id))
	return id


func _rank_name(rank_id: String) -> String:
	for row in data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank_id:
			return str(row["name"])
	return rank_id


func _hundredth(value: float) -> String:
	var scale := int("100")
	var scaled: int = int(floor(value * float(scale) + float("0.5")))
	var whole: int = scaled / scale
	var frac: int = absi(scaled % scale)
	var digits := str(frac)
	while digits.length() < "ab".length():
		digits = "0" + digits
	return "%s.%s" % [str(whole), digits]


func _on_board(loc_id: String) -> bool:
	for row in board.get("options", []):
		if str((row as Dictionary).get("location_id", "")) == loc_id:
			return true
	return false
