extends Node2D
## Battle viewer. Reads a suite or scenario log and draws production sprites.
## It does not call resolve_battle.

const ArtLib = preload("res://viewer/art_lib.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const Formations = preload("res://game/formation_layout.gd")

var log: Dictionary = {}
var slots := {"A": [], "B": []}
var side_names := {"A": "A", "B": "B"}
var phase := "battle"
var tick_i := 0
var shot := ""
var out_dir := ""
var out_file := ""
var log_path := ""
var acc := 0.0
var shown_winner := ""
var terrain_id := "open_field"
var fort := false
var scenario_id := ""
var replay := false
var art
var backdrop: Sprite2D
var props_root: Node2D
var units_root: Node2D
var hud: Node2D
var unit_sprites: Dictionary = {}
var banner_sprites: Dictionary = {}


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_read_args()
	art = ArtLib.new()
	if not art.load_all():
		get_tree().quit(1)
		return
	if not _load():
		get_tree().quit(1)
		return
	_build_stage()
	if shot != "":
		_shots()
	else:
		phase = "battle"
		tick_i = 0
		_sync_stage()
		queue_redraw()
		hud.queue_redraw()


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
		_sync_stage()
		queue_redraw()
		hud.queue_redraw()
		return
	phase = "end"
	_sync_stage()
	queue_redraw()
	hud.queue_redraw()
	set_process(false)


func _read_args() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = _after_dash()
	var i := 0
	while i < args.size():
		var a := str(args[i])
		if a == "--fort":
			fort = true
			i += 1
			continue
		if a == "--replay":
			replay = true
			i += 1
			continue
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
		elif a == "--out":
			out_file = val
		elif a == "--terrain":
			terrain_id = val
		elif a == "--scenario":
			scenario_id = val
			if val == "hold_the_fort" or val == "last_stand":
				fort = true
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
		push_error("battle log missing: %s" % path)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("battle log is not an object")
		return false
	var doc: Dictionary = parsed
	if doc.has("checks") and doc["checks"] is Array and (doc["checks"] as Array).size() > 0:
		var check: Dictionary = doc["checks"][0]
		var detail: Dictionary = check.get("detail", {})
		log = detail.get("log", {})
		slots = detail.get("slots", {"A": [], "B": []})
		side_names = detail.get("side_names", {"A": "A", "B": "B"})
		if detail.has("terrain"):
			terrain_id = str(detail.get("terrain", terrain_id))
		if detail.has("scenario"):
			scenario_id = str(detail.get("scenario", scenario_id))
	else:
		log = doc.get("log", doc)
		slots = doc.get("slots", {"A": [], "B": []})
		side_names = doc.get("side_names", {"A": "A", "B": "B"})
		if doc.has("terrain"):
			terrain_id = str(doc.get("terrain", terrain_id))
		if doc.has("scenario"):
			scenario_id = str(doc.get("scenario", scenario_id))
	if log.has("terrain"):
		terrain_id = str(log.get("terrain", terrain_id))
	if log.has("scenario") and str(log.get("scenario", "")) != "":
		scenario_id = str(log.get("scenario", scenario_id))
	if scenario_id == "hold_the_fort" or scenario_id == "last_stand":
		fort = true
	if not log.has("ticks"):
		push_error("battle log has no ticks")
		return false
	print("AC9_VIEW slots A ", (slots["A"] as Array).size(), " B ", (slots["B"] as Array).size(), " ticks ", (log["ticks"] as Array).size(), " terrain ", terrain_id, " fort ", fort)
	return true


func _build_stage() -> void:
	backdrop = Sprite2D.new()
	backdrop.centered = false
	backdrop.z_index = -20
	add_child(backdrop)
	props_root = Node2D.new()
	props_root.z_index = -10
	add_child(props_root)
	units_root = Node2D.new()
	units_root.y_sort_enabled = true
	add_child(units_root)
	hud = Node2D.new()
	hud.z_index = 20
	hud.set_script(load("res://viewer/battle_hud.gd"))
	add_child(hud)
	hud.viewer = self
	_place_backdrop()
	_place_props()


func _place_backdrop() -> void:
	var rel: String = art.terrain_rel(terrain_id)
	if art.tex(rel) == null:
		rel = art.terrain_rel("open_field")
	backdrop.texture = art.tex(rel)
	var rect := get_viewport().get_visible_rect()
	var sz: Vector2 = art.size_of(rel)
	if sz.x > 0.0 and sz.y > 0.0:
		backdrop.scale = Vector2(rect.size.x / sz.x, rect.size.y / sz.y)


func _place_props() -> void:
	for child in props_root.get_children():
		child.queue_free()
	var rect := get_viewport().get_visible_rect()
	var w := rect.size.x
	var h := rect.size.y
	if fort:
		var wall := "props/fort_wall_stone_00.png"
		if scenario_id == "last_stand":
			wall = "props/fort_earthwork_broken_00.png"
		_add_prop(wall, Vector2(w * 0.16, h * 0.78), 0.72)
		_add_prop(wall, Vector2(w * 0.28, h * 0.70), 0.55)
	if terrain_id == "forest":
		_add_prop("props/prop_tree_00.png", Vector2(w * 0.12, h * 0.62), 0.85)
		_add_prop("props/prop_tree_00.png", Vector2(w * 0.22, h * 0.70), 1.0)
		_add_prop("props/prop_tree_00.png", Vector2(w * 0.88, h * 0.58), 0.8)
	elif terrain_id == "hill":
		_add_prop("props/prop_rocks_00.png", Vector2(w * 0.18, h * 0.72), 0.9)
		_add_prop("props/prop_rocks_00.png", Vector2(w * 0.84, h * 0.68), 0.75)
	elif terrain_id == "river_crossing":
		_add_prop("props/prop_bridge_00.png", Vector2(w * 0.50, h * 0.74), 1.05)
		_add_prop("props/prop_rocks_00.png", Vector2(w * 0.38, h * 0.78), 0.7)
	else:
		_add_prop("props/prop_fence_00.png", Vector2(w * 0.16, h * 0.70), 0.85)
		_add_prop("props/prop_ground_patch_00.png", Vector2(w * 0.50, h * 0.82), 1.0)
	if phase == "end":
		_add_prop("props/prop_standard_fallen_00.png", Vector2(w * 0.50, h * 0.86), 0.8)


func _add_prop(rel: String, ground: Vector2, scale: float) -> void:
	var sprite := Sprite2D.new()
	art.apply_bottom_center(sprite, rel)
	sprite.position = ground
	sprite.scale = Vector2(scale, scale)
	props_root.add_child(sprite)


func _sync_stage() -> void:
	_place_props()
	_sync_units()


func _sync_units() -> void:
	var ticks: Array = log.get("ticks", [])
	if ticks.is_empty() or phase == "end":
		for key in unit_sprites.keys():
			(unit_sprites[key] as Sprite2D).visible = false
		for key in banner_sprites.keys():
			(banner_sprites[key] as Sprite2D).visible = false
		return
	var cur: Dictionary = ticks[tick_i]
	var rect := get_viewport().get_visible_rect()
	var w := rect.size.x
	var h := rect.size.y
	var dist := float(cur.get("distance", 0))
	var far := dist
	for tick in ticks:
		far = maxf(far, float(tick.get("distance", 0)))
	var margin := 220.0
	var full_gap := w - 2.0 * margin
	if full_gap < 0.0:
		full_gap = 0.0
	var min_gap := 260.0
	if min_gap > full_gap:
		min_gap = full_gap
	var gap := min_gap
	if far > 0.0:
		gap = min_gap + (dist / far) * (full_gap - min_gap)
	_sync_side("A", slots.get("A", []) as Array, gap, w, h, cur, _is_reds("A"))
	_sync_side("B", slots.get("B", []) as Array, gap, w, h, cur, _is_reds("B"))
	_hide_unused()


func _sync_side(side: String, row: Array, gap: float, w: float, h: float, tick: Dictionary, reds: bool) -> void:
	var n: int = row.size()
	if n == 0:
		return
	var top: float = Formations.viewer_field_top()
	var bottom: float = Formations.viewer_field_bottom(h)
	var state: Dictionary = tick.get("state", {}).get(side, {})
	var routed := _side_routed(side, tick)
	var front_x := (w - gap) * 0.5
	var rear_x := front_x - 130.0
	if reds:
		front_x = (w + gap) * 0.5
		rear_x = front_x + 130.0
	if routed:
		if reds:
			front_x = w - 230.0
			rear_x = w - 100.0
		else:
			front_x = 230.0
			rear_x = 100.0
	var fid: String = Formations.formation_id(log, side)
	var seed: int = Formations.battle_seed(log)
	var laid: Dictionary = Formations.layout(row, fid, reds, front_x, rear_x, top, bottom, routed, seed)
	_sync_banner(side, reds, laid.get("banner", Vector2(rear_x, (top + bottom) * 0.5)))
	var sprite_h := 92.0
	for point in laid.get("points", []):
		var item: Dictionary = point
		var i := int(item.get("index", 0))
		if i < 0 or i >= n:
			continue
		var slot: Dictionary = row[i]
		var unit := str(slot.get("unit", ""))
		var frac: float = _frac(side, unit, state)
		var key := "%s-%d" % [side, i]
		var sprite: Sprite2D = unit_sprites.get(key, null)
		if sprite == null:
			sprite = Sprite2D.new()
			units_root.add_child(sprite)
			unit_sprites[key] = sprite
		sprite.set_meta("used", true)
		if frac <= 0.0:
			sprite.visible = false
			continue
		var anim := _anim_state(unit, side, tick, routed)
		var frames: int = art.unit_frame_count(unit, anim)
		if frames <= 0:
			frames = 1
		var frame := 1 + (tick_i % frames)
		var rel: String = art.unit_frame_path(unit, anim, frame)
		art.apply_bottom_center(sprite, rel)
		if reds:
			sprite.texture = art.tex_for_side(rel, true)
			sprite.material = null
		else:
			sprite.material = null
		var canvas: Vector2 = art.size_of(rel)
		var fit := 1.0
		if canvas.y > 0.0:
			fit = minf(sprite_h / canvas.y, 0.48)
		sprite.scale = Vector2(fit, fit)
		sprite.flip_h = reds
		var pos: Vector2 = item.get("pos", Vector2.ZERO)
		sprite.position = pos
		sprite.z_index = int(sprite.position.y)
		sprite.visible = true
		sprite.modulate = Color(1, 1, 1, 0.45 + 0.55 * frac)


func _sync_banner(side: String, reds: bool, at: Vector2) -> void:
	var sprite: Sprite2D = banner_sprites.get(side, null)
	if sprite == null:
		sprite = Sprite2D.new()
		units_root.add_child(sprite)
		banner_sprites[side] = sprite
	var rel := "map/map_flag_reds_00.png" if reds else "map/map_flag_blues_00.png"
	sprite.texture = art.tex_for_side(rel, reds) if reds else art.tex(rel)
	sprite.material = null
	sprite.centered = false
	var sz: Vector2 = art.size_of(rel)
	sprite.offset = Vector2(-sz.x * 0.16, -sz.y * 0.42)
	sprite.scale = Vector2(0.32, 0.32)
	sprite.position = at
	sprite.z_index = int(at.y) - 1
	sprite.visible = phase != "end"
	sprite.flip_h = false


func _unit_types(row: Array) -> Array:
	var seen := {}
	var out: Array = []
	for slot in row:
		var unit := str((slot as Dictionary).get("unit", ""))
		if unit == "" or seen.has(unit):
			continue
		seen[unit] = true
		out.append(unit)
	return out


func _hide_unused() -> void:
	for key in unit_sprites.keys():
		var sprite: Sprite2D = unit_sprites[key]
		if not bool(sprite.get_meta("used", false)):
			sprite.visible = false
		sprite.set_meta("used", false)


func _is_reds(side: String) -> bool:
	var name := str(side_names.get(side, side)).to_lower()
	if name.find("red") >= 0:
		return true
	if name.find("blue") >= 0:
		return false
	return side == "B"


func _anim_state(unit: String, side: String, tick: Dictionary, routed: bool) -> String:
	if routed:
		return "rout"
	var events: Array = tick.get("events", [])
	var saw_charge := false
	var saw_fire := false
	var saw_advance := false
	for ev in events:
		if not (ev is Dictionary):
			continue
		var kind := str(ev.get("type", ev.get("event", "")))
		var ev_side := str(ev.get("side", ""))
		if ev_side != "" and ev_side != side:
			continue
		if kind == "charge" or kind == "melee":
			saw_charge = true
		elif kind == "volley" or kind == "cannon" or kind == "canister":
			saw_fire = true
		elif kind == "advance":
			saw_advance = true
	var art_id: String = art.unit_art_id(unit)
	if saw_charge:
		if art_id == "cavalry":
			return "charge"
		return "fire"
	if saw_fire:
		if art_id == "cavalry":
			return "charge"
		return "fire"
	if saw_advance:
		return "advance"
	return "idle"


func _side_routed(side: String, tick: Dictionary) -> bool:
	for ev in tick.get("events", []):
		if ev is Dictionary and str(ev.get("type", "")) == "rout" and str(ev.get("side", side)) == side:
			return true
	var state: Dictionary = tick.get("state", {}).get(side, {})
	if bool(state.get("routed", false)):
		return true
	return false


func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var ticks: Array = log["ticks"]
	if shot == "replay":
		replay = true
		phase = "battle"
		tick_i = ticks.size() >> 1
		_sync_stage()
		queue_redraw()
		hud.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save(_shot_path("replay.png"))
		get_tree().quit(0)
		return
	if shot == "mid" or shot == "both" or shot == "battle":
		phase = "battle"
		tick_i = ticks.size() >> 1
		_sync_stage()
		queue_redraw()
		hud.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var mid_name := "ac9-mid.png"
		if shot == "battle":
			mid_name = "battle_viewer.png"
		_save(_shot_path(mid_name))
	if shot == "end" or shot == "both":
		phase = "end"
		_sync_stage()
		queue_redraw()
		hud.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save(_shot_path("ac9-end.png"))
	get_tree().quit(0)


func _shot_path(file_name: String) -> String:
	if out_file != "":
		var path := out_file
		if not path.begins_with("/"):
			path = ProjectSettings.globalize_path("res://%s" % path)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		return path
	return out_dir.path_join(file_name)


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
	pass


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


func _num(x: float) -> String:
	return str(snapped(x, 0.01))
