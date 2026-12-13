extends Node2D
## Map and today's six assignments. Reads the reference board the harness
## wrote, and the location controller for the flag colour only.

const Board = preload("res://scripts/campaign_board.gd")
const BalanceData = preload("res://scripts/balance_data.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const Civil = preload("res://scripts/civil_time.gd")

var board: Dictionary = {}
var locations: Array = []
var scenarios: Dictionary = {}
var data
var out_path := ""


func _ready() -> void:
	_read_args()
	data = BalanceData.create()
	if data == null:
		push_error("campaign data failed")
		get_tree().quit(1)
		return
	locations = data.parsed["campaign"]["locations"]
	scenarios = data.parsed["scenarios"]["scenarios"]
	board = _load_or_build(data)
	queue_redraw()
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
	var path := ProjectSettings.globalize_path("res://sim_out/c_ref.json")
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			return parsed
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
	draw_rect(Rect2(0, 0, w, h), Color(0.93, 0.89, 0.78))
	draw_string(font, Vector2(28, 40), "General Hawthorne's assignments", HORIZONTAL_ALIGNMENT_LEFT, w - 56, 28, Color(0.15, 0.12, 0.08))
	var sub := "LOC-QA-SCOPE-0001    day %s    starter lieutenants" % str(int(board.get("day_index", 0)))
	draw_string(font, Vector2(28, 72), sub, HORIZONTAL_ALIGNMENT_LEFT, w - 56, 18, Color(0.3, 0.25, 0.18))
	_draw_map(font, 28, 96, w * 0.46, h - 120)
	_draw_board(font, w * 0.5, 96, w * 0.47, h - 120)


func _draw_map(font: Font, x: float, y: float, w: float, h: float) -> void:
	draw_string(font, Vector2(x, y), "Campaign map", HORIZONTAL_ALIGNMENT_LEFT, w, 20, Color(0.15, 0.12, 0.08))
	var cols := 2
	var card_w := (w - 16) / float(cols)
	var card_h := 78.0
	for i in locations.size():
		var loc: Dictionary = locations[i]
		var col := i % cols
		var row := int(float(i) / float(cols))
		var cx := x + float(col) * card_w
		var cy := y + 16 + float(row) * (card_h + 8)
		var flag := Color(0.55, 0.18, 0.16)
		if controller_of(loc) == "blues":
			flag = Color(0.16, 0.28, 0.55)
		draw_rect(Rect2(cx, cy, card_w - 10, card_h), flag)
		var on_board := _on_board(str(loc["id"]))
		if on_board:
			draw_rect(Rect2(cx + 4, cy + 4, card_w - 18, card_h - 8), Color(0.96, 0.93, 0.84))
		var ink := Color(0.96, 0.93, 0.84)
		if on_board:
			ink = Color(0.15, 0.12, 0.08)
		draw_string(font, Vector2(cx + 10, cy + 24), str(loc["name"]), HORIZONTAL_ALIGNMENT_LEFT, card_w - 24, 16, ink)
		var note := _terrain_name(str(loc["terrain"]))
		if bool(loc["fort"]):
			note += "  fort"
		if on_board:
			note += "  today's order"
		draw_string(font, Vector2(cx + 10, cy + 48), note, HORIZONTAL_ALIGNMENT_LEFT, card_w - 24, 14, ink)


func _draw_board(font: Font, x: float, y: float, w: float, _h: float) -> void:
	draw_string(font, Vector2(x, y), "Today's board", HORIZONTAL_ALIGNMENT_LEFT, w, 20, Color(0.15, 0.12, 0.08))
	var opts: Array = board.get("options", [])
	for i in opts.size():
		var opt: Dictionary = opts[i]
		var cy := y + 16 + float(i) * 88
		draw_rect(Rect2(x, cy, w - 8, 80), Color(0.98, 0.96, 0.9))
		draw_rect(Rect2(x, cy, 8, 80), Color(0.16, 0.28, 0.55))
		var title := "%s  %s" % [str(opt.get("location_name", "")), str(opt.get("type", "")).capitalize()]
		draw_string(font, Vector2(x + 16, cy + 22), title, HORIZONTAL_ALIGNMENT_LEFT, w - 32, 16, Color(0.12, 0.1, 0.08))
		var sub := "%s  %s points  wisdom x%s" % [_rank_name(str(opt.get("rank", ""))), str(opt.get("point_budget", "")), _hundredth(float(opt.get("wisdom_win_mult", 0)))]
		if str(opt.get("type", "")) == "scenario" and scenarios.has(str(opt.get("scenario_id", ""))):
			var atk := int(scenarios[str(opt["scenario_id"])]["attacker"]["point_budget"])
			sub = "%s  attacker %s" % [sub, str(atk)]
		draw_string(font, Vector2(x + 16, cy + 44), sub, HORIZONTAL_ALIGNMENT_LEFT, w - 32, 14, Color(0.28, 0.22, 0.14))
		var brief := str(opt.get("brief", ""))
		if brief.length() > 78:
			brief = brief.substr(0, 75) + "..."
		draw_string(font, Vector2(x + 16, cy + 66), brief, HORIZONTAL_ALIGNMENT_LEFT, w - 32, 14, Color(0.25, 0.22, 0.16))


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
