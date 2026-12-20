extends Node2D
## Overlay for the battle viewer: titles, messenger, and replay controls.

const ArtLib = preload("res://viewer/art_lib.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const Formations = preload("res://game/formation_layout.gd")

var viewer


func _draw() -> void:
	if viewer == null or viewer.art == null:
		return
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var art = viewer.art
	var rect := get_viewport().get_visible_rect()
	var w := rect.size.x
	var h := rect.size.y
	var font := ThemeDB.fallback_font
	if viewer.phase == "end":
		_draw_end(art, font, w, h)
		return
	_draw_battle(art, font, w, h)


func _draw_battle(art, font: Font, w: float, h: float) -> void:
	var ticks: Array = viewer.log.get("ticks", [])
	if ticks.is_empty():
		return
	var cur: Dictionary = ticks[viewer.tick_i]
	var dist := float(cur.get("distance", 0))
	art.draw_paper(self, Rect2(16, 12, w - 32, 78))
	var terrain_name := str(viewer.terrain_id).replace("_", " ").capitalize()
	var title: String = terrain_name
	if viewer.fort:
		title += "    fort"
	if _qa_hud():
		title = "tick %s / %s    distance %s    %s" % [str(cur.get("t", viewer.tick_i + 1)), str(ticks.size()), viewer._num(dist), title]
	draw_string(font, Vector2(28, 42), title, HORIZONTAL_ALIGNMENT_LEFT, w - 56, 22, ART["ink"])
	var left_name := "Blues"
	var right_name := "Reds"
	for side in ["A", "B"]:
		if viewer._is_reds(side):
			right_name = str(viewer.side_names.get(side, "Reds"))
		else:
			left_name = str(viewer.side_names.get(side, "Blues"))
	draw_string(font, Vector2(28, 72), left_name, HORIZONTAL_ALIGNMENT_LEFT, 240, 20, ART["blue"])
	var right_w := font.get_string_size(right_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(font, Vector2(w - 28 - right_w, 72), right_name, HORIZONTAL_ALIGNMENT_LEFT, right_w + 4, 20, ART["red"])
	_draw_slot_labels(art, font, w, h, cur)
	if not (viewer.replay or viewer.shot == "replay"):
		_draw_framed_named(art, "messenger", Rect2(w - 156, 96, 128, 158))
		art.draw_icon(self, art.icon_rel("messenger", "rally"), Vector2(w - 176, 128), 36)
		art.draw_icon(self, art.icon_rel("messenger", "commit_reserves"), Vector2(w - 176, 172), 36)
	if viewer.replay or viewer.shot == "replay":
		_draw_replay(art, font, w, h)


func _draw_slot_labels(art, font: Font, w: float, h: float, tick: Dictionary) -> void:
	for side in ["A", "B"]:
		var row: Array = viewer.slots.get(side, [])
		var n: int = row.size()
		if n == 0:
			continue
		var top: float = Formations.viewer_field_top()
		var bottom: float = Formations.viewer_field_bottom(h)
		var reds: bool = viewer._is_reds(side)
		if reds and not (viewer.replay or viewer.shot == "replay"):
			top = maxf(top, 268.0)
		var slot_h := (bottom - top) / float(max(n, 1))
		var state: Dictionary = tick.get("state", {}).get(side, {})
		for i in n:
			var unit := str((row[i] as Dictionary).get("unit", ""))
			var frac: float = viewer._frac(side, unit, state)
			var y := top + float(i) * slot_h + slot_h - 8.0
			var rel: String = art.icon_rel("unit", unit)
			var x := 28.0
			if reds:
				x = w - 36.0
			art.draw_icon(self, rel, Vector2(x, y - 18.0), 22)
			var label := "%s" % str(int(round(frac * 100.0)))
			var lx := x + 12.0
			if reds:
				lx = x - 36.0
			draw_string(font, Vector2(lx, y), label, HORIZONTAL_ALIGNMENT_LEFT, 40, 12, ART["ink"])


func _draw_replay(art, font: Font, w: float, h: float) -> void:
	art.draw_paper(self, Rect2(16, h - 88, w - 32, 72))
	var icons := [
		["menu", "back"],
		["replay", "play"],
		["replay", "pause"],
		["replay", "step_forward"],
		["replay", "fast_forward"],
		["replay", "timeline"],
		["replay", "speed"],
	]
	var x := 48.0
	for pair in icons:
		art.draw_icon(self, art.icon_rel(str(pair[0]), str(pair[1])), Vector2(x, h - 52), 40)
		x += 56.0
	draw_string(font, Vector2(x + 8, h - 46), "Replay", HORIZONTAL_ALIGNMENT_LEFT, 160, 18, ART["ink"])


func _draw_end(art, font: Font, w: float, h: float) -> void:
	art.draw_paper(self, Rect2(48, 48, w - 96, h - 96))
	var code: String = viewer._log_winner()
	viewer.shown_winner = code
	var line: String = viewer._winner_line()
	var ink: Color = ART["blue"]
	if code == "B":
		ink = ART["red"]
	elif code == "draw":
		ink = ART["ink"]
	var size := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 72)
	draw_string(font, Vector2((w - size.x) * 0.5, h * 0.46), line, HORIZONTAL_ALIGNMENT_LEFT, size.x + 8, 72, ink)
	var result: Dictionary = viewer.log.get("result", {})
	var sub := "The field is decided."
	if _qa_hud():
		sub = "log winner %s · %s · %s ticks" % [code, str(result.get("reason", "")), str(int(result.get("ticks", 0)))]
	var sub_w := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	draw_string(font, Vector2((w - sub_w) * 0.5, h * 0.58), sub, HORIZONTAL_ALIGNMENT_LEFT, sub_w + 8, 24, ART["ink"])
	print("AC9_END ", line, " LOG ", code)


func _qa_hud() -> bool:
	var LaunchFlags = load("res://scripts/launch_flags.gd")
	return LaunchFlags.qa_enabled()


func _draw_framed_named(art, who: String, rect: Rect2) -> void:
	draw_rect(rect.grow(6), Color(0.93, 0.89, 0.78))
	draw_rect(rect.grow(6), Color(0.72, 0.56, 0.22), false, 3.0)
	art.draw_named(self, who, rect)
