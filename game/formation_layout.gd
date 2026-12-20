extends RefCounted
## Authentic musket-era formation silhouettes. Visual positioning only.

const HashUtil = preload("res://scripts/hash_util.gd")

const INF_GAP := 38.0
const COL_GAP := 34.0
const DEPTH_REAR := 0.0
const DEPTH_MID_REAR := 0.28
const DEPTH_MID := 0.52
const DEPTH_FRONT_MID := 0.74
const DEPTH_FRONT := 1.0
# Feet Y bands. Open Field horizon sits near 35-38% of 720p; live Rally box ends at 176.
const PLAY_LIVE_TOP := 312.0
const PLAY_REPLAY_TOP := 300.0
const PLAY_LIVE_BOTTOM_PAD := 88.0
const PLAY_REPLAY_BOTTOM_PAD := 168.0
const VIEW_TOP := 320.0
const VIEW_BOTTOM_PAD := 136.0
const HORIZON_Y := 276.0
const RALLY_BOTTOM := 176.0
const PLAY_SPRITE_H := 78.0


static func formation_id(log: Dictionary, side: String) -> String:
	var setup: Dictionary = log.get("setup", {}).get(side, {})
	var fid := str(setup.get("formation", ""))
	if fid != "":
		return fid
	var result: Dictionary = log.get("result", {})
	var forms: Dictionary = result.get("formations", {})
	fid = str(forms.get(side, ""))
	if fid != "":
		return fid
	for tick in log.get("ticks", []):
		if not (tick is Dictionary):
			continue
		for ev in (tick as Dictionary).get("events", []):
			if ev is Dictionary and str(ev.get("type", "")) == "formation_chosen" and str(ev.get("side", "")) == side:
				fid = str(ev.get("formation", ""))
				if fid != "":
					return fid
	return "wide_line"


static func play_field_top(live_hud: bool) -> float:
	return PLAY_LIVE_TOP if live_hud else PLAY_REPLAY_TOP


static func play_field_bottom(height: float, replay_hud: bool) -> float:
	if replay_hud:
		return height - PLAY_REPLAY_BOTTOM_PAD
	return height - PLAY_LIVE_BOTTOM_PAD


static func viewer_field_top() -> float:
	return VIEW_TOP


static func viewer_field_bottom(height: float) -> float:
	return height - VIEW_BOTTOM_PAD


static func battle_seed(log: Dictionary, entry: Dictionary = {}) -> int:
	if entry.has("seed"):
		return int(entry.get("seed", 0))
	if log.has("seed"):
		return int(log.get("seed", 0))
	var ticks: Array = log.get("ticks", [])
	return ticks.size() * 17 + 3


static func layout(slots: Array, formation: String, reds: bool, front_x: float, rear_x: float, top: float, bottom: float, routed: bool, seed: int) -> Dictionary:
	var infantry: Array = []
	var cavalry: Array = []
	var cannon: Array = []
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var unit := str(slot.get("unit", "infantry"))
		var item := {"index": i, "unit": unit}
		if unit == "cavalry":
			cavalry.append(item)
		elif unit == "cannon":
			cannon.append(item)
		else:
			infantry.append(item)
	var placed: Dictionary = {}
	match formation:
		"tight_wedge":
			_place_column(placed, infantry, cavalry, cannon, top, bottom)
		"pincer":
			_place_pincer(placed, infantry, cavalry, cannon, top, bottom)
		"defensive_screen":
			_place_screen(placed, infantry, cavalry, cannon, top, bottom)
		_:
			_place_line(placed, infantry, cavalry, cannon, top, bottom)
	var points: Array = []
	var mid_y := (top + bottom) * 0.5
	for i in slots.size():
		var local: Dictionary = placed.get(i, {"depth": DEPTH_MID, "y": mid_y})
		var depth := float(local.get("depth", DEPTH_MID))
		var y := float(local.get("y", mid_y))
		var x := _depth_x(depth, front_x, rear_x, reds)
		if routed:
			var scatter := rout_scatter(i, seed, reds)
			x += scatter.x
			y += scatter.y
		y = clampf(y, top + 8.0, bottom - 8.0)
		points.append({
			"index": i,
			"unit": str((slots[i] as Dictionary).get("unit", "infantry")),
			"pos": Vector2(x, y),
		})
	var banner_x := _depth_x(DEPTH_REAR, front_x, rear_x, reds)
	if reds:
		banner_x += 18.0
	else:
		banner_x -= 18.0
	return {
		"points": points,
		"banner": Vector2(banner_x, mid_y),
	}


static func rout_scatter(index: int, seed: int, reds: bool) -> Vector2:
	var tag := "R" if reds else "B"
	var h := HashUtil.fnv32("%d|%d|%s|rout" % [seed, index, tag])
	var mag_x := 15.0 + float(h % 21)
	var mag_y := 15.0 + float((h >> 6) % 21)
	var sx := 1.0 if (h & 1) == 0 else -1.0
	var sy := 1.0 if (h & 2) == 0 else -1.0
	if reds:
		sx = absf(sx)
	else:
		sx = -absf(sx)
	return Vector2(sx * mag_x, sy * mag_y)


static func _depth_x(depth: float, front_x: float, rear_x: float, _reds: bool) -> float:
	return lerpf(rear_x, front_x, clampf(depth, 0.0, 1.0))


static func _place_line(placed: Dictionary, infantry: Array, cavalry: Array, cannon: Array, top: float, bottom: float) -> void:
	var line: Array = infantry.duplicate()
	var reserve: Array = []
	if line.size() > 6:
		reserve = line.slice(6, line.size())
		line = line.slice(0, 6)
	_stack(placed, line, DEPTH_FRONT, top + 18.0, bottom - 18.0, INF_GAP)
	if reserve.size() > 0:
		_stack(placed, reserve, DEPTH_MID_REAR, (top + bottom) * 0.5 - 28.0, (top + bottom) * 0.5 + 28.0, 26.0)
	_split_flanks(placed, cavalry, DEPTH_MID, top + 10.0, bottom - 10.0)
	_stack(placed, cannon, DEPTH_MID_REAR, (top + bottom) * 0.5 - 22.0, (top + bottom) * 0.5 + 22.0, 28.0)


static func _place_column(placed: Dictionary, infantry: Array, cavalry: Array, cannon: Array, top: float, bottom: float) -> void:
	var mid := (top + bottom) * 0.5
	var cols := 2
	if infantry.size() >= 6:
		cols = 3
	var rows := int(ceil(float(max(infantry.size(), 1)) / float(cols)))
	var block_h := float(max(rows - 1, 0)) * INF_GAP
	var y0 := mid - block_h * 0.5
	for i in infantry.size():
		var col := i % cols
		var row := int(i / cols)
		var depth := DEPTH_FRONT - float(col) * 0.22
		var y := y0 + float(row) * INF_GAP
		placed[int(infantry[i]["index"])] = {"depth": depth, "y": y}
	for i in cannon.size():
		var above := (i % 2) == 0
		var y := mid - 52.0 if above else mid + 52.0
		placed[int(cannon[i]["index"])] = {"depth": DEPTH_FRONT_MID, "y": y}
	_stack(placed, cavalry, DEPTH_REAR, mid - 36.0, mid + 36.0, 30.0)


static func _place_pincer(placed: Dictionary, infantry: Array, cavalry: Array, cannon: Array, top: float, bottom: float) -> void:
	var hold := 0
	if infantry.size() >= 4:
		hold = 2 if infantry.size() >= 7 else 1
	var wings: Array = infantry.slice(0, infantry.size() - hold)
	var held: Array = infantry.slice(infantry.size() - hold, infantry.size()) if hold > 0 else []
	var upper_n := int(ceil(float(wings.size()) / 2.0))
	var upper: Array = wings.slice(0, upper_n)
	var lower: Array = wings.slice(upper_n, wings.size())
	var mid := (top + bottom) * 0.5
	_stack(placed, upper, DEPTH_FRONT, top + 36.0, mid - 28.0, INF_GAP)
	_stack(placed, lower, DEPTH_FRONT, mid + 28.0, bottom - 36.0, INF_GAP)
	_stack(placed, held, DEPTH_MID_REAR, mid - 20.0, mid + 20.0, 26.0)
	if cavalry.size() > 0:
		placed[int(cavalry[0]["index"])] = {"depth": DEPTH_FRONT, "y": top + 8.0}
	if cavalry.size() > 1:
		placed[int(cavalry[1]["index"])] = {"depth": DEPTH_FRONT, "y": bottom - 8.0}
	for i in range(2, cavalry.size()):
		var y := top + 8.0 if (i % 2) == 0 else bottom - 8.0
		placed[int(cavalry[i]["index"])] = {"depth": DEPTH_FRONT_MID, "y": y}
	_stack(placed, cannon, DEPTH_MID, mid - 18.0, mid + 18.0, 26.0)


static func _place_screen(placed: Dictionary, infantry: Array, cavalry: Array, cannon: Array, top: float, bottom: float) -> void:
	var screen_n := 1
	if infantry.size() >= 4:
		screen_n = 2
	if infantry.size() <= 1:
		screen_n = infantry.size()
	var screen: Array = infantry.slice(0, screen_n)
	var main: Array = infantry.slice(screen_n, infantry.size())
	var mid := (top + bottom) * 0.5
	if screen.size() == 1:
		placed[int(screen[0]["index"])] = {"depth": DEPTH_FRONT, "y": mid}
	elif screen.size() >= 2:
		placed[int(screen[0]["index"])] = {"depth": DEPTH_FRONT, "y": top + 28.0}
		placed[int(screen[1]["index"])] = {"depth": DEPTH_FRONT, "y": bottom - 28.0}
	_stack(placed, main, DEPTH_MID, top + 48.0, bottom - 48.0, INF_GAP)
	_stack(placed, cannon, DEPTH_MID, mid - 16.0, mid + 16.0, 26.0)
	var reserve: Array = cavalry.duplicate()
	_stack(placed, reserve, DEPTH_REAR, mid - 40.0, mid + 40.0, 30.0)


static func _stack(placed: Dictionary, items: Array, depth: float, y0: float, y1: float, gap: float) -> void:
	var n := items.size()
	if n <= 0:
		return
	if y1 < y0:
		var swap := y0
		y0 = y1
		y1 = swap
	var span := float(n - 1) * gap
	var avail := y1 - y0
	var use_gap := gap
	if span > avail and n > 1:
		use_gap = avail / float(n - 1)
		span = avail
	var start := (y0 + y1) * 0.5 - span * 0.5
	for i in n:
		placed[int(items[i]["index"])] = {"depth": depth, "y": start + float(i) * use_gap}


static func _split_flanks(placed: Dictionary, items: Array, depth: float, top: float, bottom: float) -> void:
	var n := items.size()
	if n <= 0:
		return
	var top_n := int(ceil(float(n) / 2.0))
	for i in n:
		var y := top
		if i < top_n:
			y = top + float(i) * 28.0
		else:
			y = bottom - float(i - top_n) * 28.0
		placed[int(items[i]["index"])] = {"depth": depth, "y": y}
