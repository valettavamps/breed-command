extends Node2D
## One campaign day: train, fight, watch, send the messenger, re-watch, then breed.

const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")
const LaunchFlags = preload("res://scripts/launch_flags.gd")

var phase := "starters"
var out_dir := ""
var session
var data
var focus := ""
var watched := -1
var child_name := ""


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
	focus = str(session.living_ids()[0])
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if phase != "all":
		_save("%s.png" % phase)
		get_tree().quit()
		return
	_save("starters.png")
	var skill := str(data.skill_ids[0])
	session.train(focus, skill)
	phase = "train"
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save("train.png")
	watched = _take_for(focus)
	phase = "assignment"
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save("assignment.png")
	phase = "watch"
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save("watch.png")
	session.send_messenger(watched, 1)
	phase = "sent"
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save("sent.png")
	session.finish_watch(watched)
	phase = "rewatch"
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save("rewatch.png")
	while session.remaining_ranked() > 0:
		_take_for(focus)
	session.use_clock("2027-01-12T00:05:00Z")
	phase = "nextday"
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save("nextday.png")
	var ids: Array = session.living_ids()
	var second := str(ids[1])
	while session.remaining_ranked() > 0:
		_take_for(second)
	var bred: Dictionary = session.breed_pair(str(ids[0]), str(ids[1]))
	if bool(bred.get("ok", false)):
		child_name = session.display_name(bred.get("child", {}))
	phase = "breed"
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save("breed.png")
	get_tree().quit()


func _take_for(oid: String) -> int:
	var opened: Dictionary = session.open_assignments()
	var rank := str(session.living(oid).get("rank_id", ""))
	for row in opened.get("options", []):
		var opt: Dictionary = row
		var allowed: Array = opt.get("eligible_ranks", [])
		if allowed.has(rank) and str(opt.get("status", "")) == "open":
			var step: Dictionary = session.take_assignment(oid, str(opt.get("option_id", "")))
			if bool(step.get("ok", false)):
				return int(step.get("archive_index", -1))
	return -1


func _read_shot(args: PackedStringArray) -> void:
	var i := 0
	while i < args.size():
		if i + 1 >= args.size():
			break
		if str(args[i]) == "--shot":
			phase = str(args[i + 1])
		elif str(args[i]) == "--out-dir":
			out_dir = str(args[i + 1])
		i += 2
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("res://docs/qa/m3-4")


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
	print("M3_SHOT ", path, " ", img.get_width(), "x", img.get_height(), " err ", err, " phase ", phase)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var w := 1280.0
	draw_rect(Rect2(0, 0, w, 720), ART["paper"])
	if phase == "watch" or phase == "sent" or phase == "rewatch":
		_battle(font, w)
	elif phase == "breed":
		_breed(font, w)
	else:
		_roster(font, w)


func _roster(font: Font, w: float) -> void:
	var title := "Three lieutenants"
	if phase == "train":
		title = "Trained"
	elif phase == "assignment":
		title = "Assignment taken"
	elif phase == "nextday":
		title = "Next day"
	_text(font, 28, 40, title, 24, ART["ink"], w)
	var day_line := "Day %s    ranked battles left %s" % [str(session.clock.day_index()), str(session.remaining_ranked())]
	_text(font, 28, 76, day_line, 18, ART["blue"], w)
	var y := 120.0
	for oid in session.living_ids():
		var who: Dictionary = session.living(str(oid))
		draw_rect(Rect2(28, y, w * 0.7, 72), ART["panel"])
		draw_rect(Rect2(28, y, 8, 72), ART["blue"])
		var head := "%s    %s    Wis %s" % [session.display_name(who), _rank_name(str(who.get("rank_id", ""))), session.show_whole(float(who.get("wisdom", 0)))]
		_text(font, 48, y + 28, head, 18, ART["ink"], w * 0.65)
		var skill := str(data.skill_ids[0])
		var value := float(who.get("skills", {}).get(skill, 0))
		var sub := "%s %s    battles %s" % [_skill_name(skill), session.show_tenth(value), str(int(who.get("battles", 0)))]
		_text(font, 48, y + 54, sub, 15, ART["muted"], w * 0.65)
		y += 88.0
	if phase == "assignment" and watched >= 0:
		var entry: Dictionary = session.archive[watched]
		var where: String = session.label_terrain(str(entry.get("terrain", "")))
		_text(font, 28, y + 16, "%s fought on %s" % [session.display_name(session.living(focus)), where], 18, ART["ink"], w)


func _battle(font: Font, w: float) -> void:
	var heading := "First viewing"
	if phase == "sent":
		heading = "Messenger sent"
	elif phase == "rewatch":
		heading = "Replay"
	_text(font, 28, 40, heading, 24, ART["ink"], w)
	if watched < 0 or watched >= session.archive.size():
		return
	var entry: Dictionary = session.archive[watched]
	var who: Dictionary = session.living(focus)
	var line := "%s    %s    %s in %s turns" % [
		session.display_name(who),
		session.label_terrain(str(entry.get("terrain", ""))),
		str(entry.get("reason", "")),
		str(int(entry.get("ticks", 0))),
	]
	_text(font, 28, 84, line, 18, ART["blue"], w)
	var button: Dictionary = session.messenger_button(watched)
	if bool(button.get("visible", false)):
		var fill: Color = ART["red"]
		var ink: Color = ART["panel"]
		if not bool(button.get("enabled", false)):
			fill = ART["ghost"]
			ink = ART["ink"]
		draw_rect(Rect2(28, 130, w - 56, 120), fill)
		_text(font, 44, 170, str(button.get("label", "")), 16, ink, w - 88)
	else:
		_text(font, 28, 160, "No messenger. This is a replay.", 18, ART["muted"], w)


func _breed(font: Font, w: float) -> void:
	_text(font, 28, 40, "Breeding", 24, ART["ink"], w)
	var ids: Array = session.living_ids()
	var left: Dictionary = session.living(str(ids[0]))
	var right: Dictionary = session.living(str(ids[1]))
	var pair := "%s and %s" % [session.display_name(left), session.display_name(right)]
	_text(font, 28, 84, pair, 18, ART["blue"], w)
	var view: Dictionary = session.preview_pair(str(ids[0]), str(ids[1]))
	var marks: Array = data.parsed["breeding"]["preview"]["show_percentiles"]
	var y := 130.0
	var attrs: Dictionary = view.get("attributes", {})
	for id in data.innate_ids:
		var row: Dictionary = attrs.get(str(id), {})
		var line: String = session.label_attr(str(id))
		for mark in marks:
			line += "    p%s %s" % [str(int(mark)), session.show_whole(float(row.get(int(mark), 0)))]
		_text(font, 28, y, line, 16, ART["ink"], w)
		y += 28.0
	if child_name != "":
		_text(font, 28, y + 12, "Child %s" % child_name, 18, ART["ink"], w)
		y += 40.0
	var any := false
	for oid in [str(ids[0]), str(ids[1])]:
		for line in session.known_carrier_lines(oid):
			any = true
			var text := str(line)
			var mark := text.find(":")
			var body := text
			if mark >= 0:
				body = text.substr(mark + 1).strip_edges()
			_text(font, 28, y, "%s  %s" % [session.display_name(session.living(oid)), body], 16, ART["ink"], w)
			y += 24.0
	if not any:
		_text(font, 28, y, "No known carriers yet", 16, ART["muted"], w)


func _skill_name(skill: String) -> String:
	var table: Dictionary = data.parsed["skills"]["skills"]
	if table.has(skill):
		return str(table[skill].get("name", skill))
	return skill


func _rank_name(rank_id: String) -> String:
	for row in data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank_id:
			return str(row["name"])
	return rank_id


func _text(font: Font, x: float, y: float, text: String, size: int, color: Color, width: float) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)
