extends Node2D
## Army builder and a Skirmish. Uses the shared placeholder palette.

const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")

var shot := "army"
var out_dir := ""
var session
var data
var oid := ""


func _ready() -> void:
	_read_args()
	data = BalanceData.create()
	var officers = OfficerRecord.new(data)
	session = Session.new(data, Breeding.new(data, officers), officers)
	session.new_game("LOC-QA-SCOPE-0001", "Hawthorne")
	oid = str(session.living_ids()[0])
	var units: Dictionary = session.suggest_army(oid)
	session.set_army(oid, units, str(data.stance_ids[0]))
	if shot == "skirmish" or shot == "all":
		session.skirmish(oid)
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if shot == "all":
		shot = "army"
		queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save("army.png")
		shot = "skirmish"
		queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save("skirmish.png")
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
		out_dir = ProjectSettings.globalize_path("res://docs/qa/m3-2")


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
	if shot == "skirmish":
		_skirmish(font, rect.size.x)
	else:
		_army(font, rect.size.x)


func _army(font: Font, w: float) -> void:
	var who: Dictionary = session.living(oid)
	var army: Dictionary = session.army_for(oid)
	var units: Dictionary = army["units"]
	var spent: int = data.army_points(units)
	var budget: int = session.rank_budget(oid)
	_text(font, 28, 40, "Army builder", 24, ART["ink"], w)
	_text(font, 28, 76, "%s    budget %d    spent %d" % [session.display_name(who), budget, spent], 18, ART["blue"], w)
	var y := 120.0
	for id in data.unit_ids:
		var name := str(data.unit_name.get(id, id))
		draw_rect(Rect2(28, y, w * 0.55, 64), ART["panel"])
		draw_rect(Rect2(28, y, 8, 64), ART["blue"])
		_text(font, 48, y + 38, "%s    %s" % [name, str(int(units.get(id, 0)))], 18, ART["ink"], w * 0.5)
		y += 76.0
	_text(font, 28, y + 20, "Stance", 18, ART["ink"], w)
	var x := 28.0
	for sid in data.stance_ids:
		var picked: bool = str(army.get("stance", "")) == str(sid)
		var fill: Color = ART["panel"]
		if picked:
			fill = ART["blue"]
		draw_rect(Rect2(x, y + 36, 180, 48), fill)
		var ink: Color = ART["ink"]
		if picked:
			ink = ART["panel"]
		_text(font, x + 12, y + 66, _stance_name(str(sid)), 16, ink, 160)
		x += 196.0
	draw_rect(Rect2(28, y + 110, 220, 52), ART["red"])
	_text(font, 44, y + 142, "Skirmish", 18, ART["panel"], 190)


func _skirmish(font: Font, w: float) -> void:
	var result: Dictionary = session.last_skirmish
	_text(font, 28, 40, "Skirmish", 24, ART["ink"], w)
	_text(font, 28, 80, session.display_name(session.living(oid)), 20, ART["blue"], w)
	var winner := str(result.get("winner", ""))
	var line := "Draw"
	if winner == "A":
		line = "Your officer holds the field"
	elif winner == "B":
		line = "The enemy holds the field"
	_text(font, 28, 140, line, 28, ART["ink"], w)
	_text(font, 28, 190, "Reason %s    ticks %s" % [str(result.get("reason", "")), str(result.get("ticks", ""))], 18, ART["muted"], w)
	var note := "Officer record unchanged"
	if not bool(result.get("unchanged", false)):
		note = "Record changed"
	draw_rect(Rect2(28, 230, 420, 56), ART["panel"])
	_text(font, 44, 264, note, 18, ART["ink"], 390)


func _stance_name(sid: String) -> String:
	var table: Dictionary = data.parsed["stances"]["stances"]
	if table.has(sid):
		return str(table[sid].get("name", sid))
	return sid


func _text(font: Font, x: float, y: float, text: String, size: int, color: Color, width: float) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)
