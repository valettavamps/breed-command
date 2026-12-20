extends Node2D
## Army builder and a Skirmish. Uses production icons and paper.

const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const ArtLib = preload("res://viewer/art_lib.gd")
const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")

var shot := "army"
var out_dir := ""
var session
var data
var art
var oid := ""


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
	art.draw_texture_rect(self, "backdrops/backdrop_barracks_room_00.png", Rect2(0, 0, rect.size.x, rect.size.y))
	art.draw_paper(self, Rect2(16, 12, rect.size.x - 32, rect.size.y - 24))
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
	var ped: Dictionary = session.breeding.pedigree(session.barracks)
	art.draw_portrait(self, who, ped, data.parsed["ranks"]["ranks"], Rect2(28, 28, 80, 100))
	_text(font, 120, 48, "Army builder", 24, ART["ink"], w)
	art.draw_icon(self, art.rank_icon_rel(str(who.get("rank_id", ""))), Vector2(136, 78), 24)
	_text(font, 152, 84, "%s    budget %d    spent %d" % [session.display_name(who), budget, spent], 18, ART["blue"], w)
	var y := 140.0
	for id in data.unit_ids:
		var name := str(data.unit_name.get(id, id))
		draw_rect(Rect2(28, y, w * 0.55, 64), Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.7))
		draw_rect(Rect2(28, y, 8, 64), ART["blue"])
		art.draw_icon(self, art.icon_rel("unit", str(id)), Vector2(64, y + 32), 36)
		_text(font, 92, y + 38, "%s    %s" % [name, str(int(units.get(id, 0)))], 18, ART["ink"], w * 0.5)
		y += 76.0
	_text(font, 28, y + 20, "Stance", 18, ART["ink"], w)
	var x := 28.0
	for sid in data.stance_ids:
		var picked: bool = str(army.get("stance", "")) == str(sid)
		var fill: Color = ART["panel"]
		if picked:
			fill = ART["blue"]
		draw_rect(Rect2(x, y + 36, 180, 48), fill)
		art.draw_icon(self, art.icon_rel("stance", str(sid)), Vector2(x + 24, y + 60), 28)
		var ink: Color = ART["ink"]
		if picked:
			ink = ART["panel"]
		_text(font, x + 44, y + 66, _stance_name(str(sid)), 16, ink, 130)
		x += 196.0
	var fy := y + 110.0
	_text(font, 28, fy, "Formations", 16, ART["muted"], w)
	var fx := 28.0
	for fid in data.formation_ids:
		art.draw_icon(self, art.icon_rel("formation", str(fid)), Vector2(fx + 20, fy + 36), 32)
		fx += 48.0
	draw_rect(Rect2(28, fy + 64, 220, 52), ART["red"])
	_text(font, 44, fy + 96, "Skirmish", 18, ART["panel"], 190)


func _skirmish(font: Font, w: float) -> void:
	var result: Dictionary = session.last_skirmish
	_text(font, 28, 48, "Skirmish", 24, ART["ink"], w)
	var who: Dictionary = session.living(oid)
	var ped: Dictionary = session.breeding.pedigree(session.barracks)
	art.draw_portrait(self, who, ped, data.parsed["ranks"]["ranks"], Rect2(28, 68, 96, 120))
	_text(font, 140, 100, session.display_name(who), 20, ART["blue"], w)
	art.draw_icon(self, art.icon_rel("terrain", "open_field"), Vector2(156, 132), 28)
	_text(font, 176, 138, session.label_terrain("open_field"), 16, ART["muted"], w)
	var winner := str(result.get("winner", ""))
	var line := "Draw"
	if winner == "A":
		line = "Your officer holds the field"
	elif winner == "B":
		line = "The enemy holds the field"
	_text(font, 28, 220, line, 28, ART["ink"], w)
	_text(font, 28, 260, "Reason %s    ticks %s" % [str(result.get("reason", "")), str(result.get("ticks", ""))], 18, ART["muted"], w)
	var note := "Officer record unchanged"
	if not bool(result.get("unchanged", false)):
		note = "Record changed"
	draw_rect(Rect2(28, 290, 420, 56), ART["panel"])
	_text(font, 44, 324, note, 18, ART["ink"], 390)


func _stance_name(sid: String) -> String:
	var table: Dictionary = data.parsed["stances"]["stances"]
	if table.has(sid):
		return str(table[sid].get("name", sid))
	return sid


func _text(font: Font, x: float, y: float, text: String, size: int, color: Color, width: float) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)
