extends Node2D
## Rough AC-9 viewer. Reads the suite log and draws one block per army slot.
## It does not call resolve_battle.

var log: Dictionary = {}
var slots := {"A": [], "B": []}
var side_names := {"A": "A", "B": "B"}
var phase := "battle"
var tick_i := 0
var shot := ""
var out_dir := ""
var log_path := ""
var acc := 0.0
var shown_winner := ""


func _ready() -> void:
	_read_args()
	if not _load():
		get_tree().quit(1)
		return
	if shot != "":
		_shots()
	else:
		phase = "battle"
		tick_i = 0
		queue_redraw()


func _process(delta: float) -> void:
	if shot != "":
		return
	if phase != "battle":
		set_process(false)
		return
	acc += delta
	if acc < 0.45:
		return
	acc = 0.0
	var ticks: Array = log.get("ticks", [])
	if tick_i + 1 < ticks.size():
		tick_i += 1
		queue_redraw()
		return
	phase = "end"
	queue_redraw()
	set_process(false)


func _read_args() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = _after_dash()
	var i := 0
	while i < args.size():
		var a := str(args[i])
		if i + 1 >= args.size():
			i += 1
			continue
		var val := str(args[i + 1])
		if a == "--log":
			log_path = val
		elif a == "--shot":
			shot = val
		elif a == "--out-dir":
			out_dir = val
		i += 2
	if log_path == "":
		log_path = ProjectSettings.globalize_path("res://sim_out/AC9.json")
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("res://sim_out/ac9-shots")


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


func _load() -> bool:
	var path := log_path
	if path.begins_with("res://") or path.begins_with("user://"):
		path = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path):
		push_error("AC9 log missing: %s" % path)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("AC9 log is not an object")
		return false
	var doc: Dictionary = parsed
	if doc.has("checks") and doc["checks"] is Array and (doc["checks"] as Array).size() > 0:
		var check: Dictionary = doc["checks"][0]
		var detail: Dictionary = check.get("detail", {})
		log = detail.get("log", {})
		slots = detail.get("slots", {"A": [], "B": []})
		side_names = detail.get("side_names", {"A": "A", "B": "B"})
	else:
		log = doc.get("log", doc)
		slots = doc.get("slots", {"A": [], "B": []})
		side_names = doc.get("side_names", {"A": "A", "B": "B"})
	if not log.has("ticks"):
		push_error("AC9 log has no ticks")
		return false
	print("AC9_VIEW slots A ", (slots["A"] as Array).size(), " B ", (slots["B"] as Array).size(), " ticks ", (log["ticks"] as Array).size())
	return true


func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var ticks: Array = log["ticks"]
	if shot == "mid" or shot == "both":
		phase = "battle"
		tick_i = ticks.size() >> 1
		queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save(out_dir.path_join("ac9-mid.png"))
	if shot == "end" or shot == "both":
		phase = "end"
		queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save(out_dir.path_join("ac9-end.png"))
	get_tree().quit(0)


func _save(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("AC9_SHOT ", path, " ", img.get_width(), "x", img.get_height(), " err ", err, " winner ", shown_winner, " log ", _log_winner())


func _log_winner() -> String:
	var result: Dictionary = log.get("result", {})
	return str(result.get("winner", ""))


func _winner_line() -> String:
	var code := _log_winner()
	shown_winner = code
	if code == "draw":
		return "DRAW"
	if code != "A" and code != "B":
		return "NO WINNER"
	var name := str(side_names.get(code, code)).to_upper()
	return "%s WIN" % name


func _draw() -> void:
	var rect := get_viewport().get_visible_rect()
	var w := rect.size.x
	var h := rect.size.y
	draw_rect(Rect2(0, 0, w, h), Color(0.93, 0.89, 0.78))
	if phase == "end":
		_draw_end(w, h)
		return
	_draw_battle(w, h)


func _draw_battle(w: float, h: float) -> void:
	var font := ThemeDB.fallback_font
	var ticks: Array = log.get("ticks", [])
	if ticks.is_empty():
		return
	var cur: Dictionary = ticks[tick_i]
	var dist := float(cur.get("distance", 0))
	var far := dist
	for tick in ticks:
		far = maxf(far, float(tick.get("distance", 0)))
	# Distance 0 is contact. The gap between the lines is that distance,
	# scaled so the widest distance in the log sits out by the margins.
	var bw := 78.0
	var margin := 120.0
	var full_gap := w - 2.0 * (margin + bw)
	if full_gap < 0.0:
		full_gap = 0.0
	var gap := 0.0
	if far > 0.0:
		gap = dist / far * full_gap
	var x_blue := (w - gap) * 0.5 - bw
	var x_red := (w + gap) * 0.5
	var x_blue_far := (w - full_gap) * 0.5 - bw
	var x_red_far := (w + full_gap) * 0.5
	var title := "tick %s / %s    distance %s" % [str(cur.get("t", tick_i + 1)), str(ticks.size()), _num(dist)]
	draw_string(font, Vector2(24, 36), title, HORIZONTAL_ALIGNMENT_LEFT, w - 48, 22, Color(0.1, 0.1, 0.1))
	draw_string(font, Vector2(24, 64), str(side_names.get("A", "A")), HORIZONTAL_ALIGNMENT_LEFT, 240, 20, Color(0.12, 0.28, 0.72))
	var red := str(side_names.get("B", "B"))
	var red_w := font.get_string_size(red, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(font, Vector2(w - 24 - red_w, 64), red, HORIZONTAL_ALIGNMENT_LEFT, red_w + 4, 20, Color(0.7, 0.14, 0.12))
	_draw_side("A", slots.get("A", []) as Array, x_blue, x_blue_far, w, h, Color(0.16, 0.38, 0.82), cur)
	_draw_side("B", slots.get("B", []) as Array, x_red, x_red_far, w, h, Color(0.78, 0.2, 0.16), cur)


func _draw_side(side: String, row: Array, x_now: float, x_then: float, w: float, h: float, color: Color, tick: Dictionary) -> void:
	var font := ThemeDB.fallback_font
	var n: int = row.size()
	if n == 0:
		return
	var top := 84.0
	var avail := h - top - 16.0
	var slot_h := avail / float(n)
	var bw := 78.0
	var state: Dictionary = tick.get("state", {}).get(side, {})
	for i in n:
		var slot: Dictionary = row[i]
		var unit := str(slot.get("unit", ""))
		var frac: float = _frac(side, unit, state)
		var y := top + float(i) * slot_h
		var ghost := Rect2(x_then, y + 4, bw, maxf(slot_h - 8.0, 8.0))
		draw_rect(ghost, Color(color.r, color.g, color.b, 0.18), false, 2.0)
		if frac <= 0.0:
			continue
		var bh: float = maxf((slot_h - 8.0) * frac, 6.0)
		var block := Rect2(x_now, y + 4 + (slot_h - 8.0 - bh), bw, bh)
		draw_rect(block, color, true)
		var label := "%s %s" % [unit.substr(0, 3), str(int(round(frac * 100.0)))]
		var label_x := block.position.x - 52.0
		if side == "B":
			label_x = block.position.x + bw + 6.0
		draw_string(font, Vector2(label_x, block.position.y + 14.0), label, HORIZONTAL_ALIGNMENT_LEFT, 48, 14, Color(0.05, 0.05, 0.05))


func _frac(side: String, unit: String, state: Dictionary) -> float:
	var setup: Dictionary = log.get("setup", {}).get(side, {})
	var troops0: Dictionary = setup.get("troops", {})
	var reserve0: Dictionary = setup.get("reserve", {})
	var initial := float(troops0.get(unit, 0)) + float(reserve0.get(unit, 0))
	if initial <= 0.0:
		return 1.0
	var troops: Dictionary = state.get("troops", {})
	var reserve: Dictionary = state.get("reserve", {})
	var now := float(troops.get(unit, 0)) + float(reserve.get(unit, 0))
	return clampf(now / initial, 0.0, 1.0)


func _draw_end(w: float, h: float) -> void:
	var font := ThemeDB.fallback_font
	var code := _log_winner()
	shown_winner = code
	var line := _winner_line()
	var ink := Color(0.12, 0.28, 0.72)
	if code == "B":
		ink = Color(0.7, 0.14, 0.12)
	elif code == "draw":
		ink = Color(0.15, 0.15, 0.15)
	draw_rect(Rect2(0, 0, w, h), Color(0.96, 0.94, 0.88))
	draw_rect(Rect2(48, 48, w - 96, h - 96), ink, false, 8.0)
	var size := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 72)
	draw_string(font, Vector2((w - size.x) * 0.5, h * 0.46), line, HORIZONTAL_ALIGNMENT_LEFT, size.x + 8, 72, ink)
	var result: Dictionary = log.get("result", {})
	var sub := "log winner %s · %s · %s ticks" % [code, str(result.get("reason", "")), str(int(result.get("ticks", 0)))]
	var sub_w := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	draw_string(font, Vector2((w - sub_w) * 0.5, h * 0.58), sub, HORIZONTAL_ALIGNMENT_LEFT, sub_w + 8, 24, Color(0.15, 0.15, 0.15))
	var note: String = "on-screen winner matches the event log" if code == "A" or code == "B" or code == "draw" else "log has no winner"
	var note_w := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(font, Vector2((w - note_w) * 0.5, h * 0.66), note, HORIZONTAL_ALIGNMENT_LEFT, note_w + 8, 18, Color(0.25, 0.25, 0.25))
	print("AC9_END ", line, " LOG ", code)


func _num(x: float) -> String:
	return str(snapped(x, 0.01))
