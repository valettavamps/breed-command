extends SceneTree
## Visual formation silhouettes stay distinct. No battle math.

const Formations = preload("res://game/formation_layout.gd")


func _init() -> void:
	var slots: Array = []
	for _i in "abcde".length():
		slots.append({"unit": "infantry"})
	slots.append({"unit": "cavalry"})
	slots.append({"unit": "cannon"})
	var ids := ["wide_line", "tight_wedge", "pincer", "defensive_screen"]
	var front := float(420)
	var rear := float(280)
	var live_top: float = Formations.play_field_top(true)
	var live_bottom: float = Formations.play_field_bottom(float(720), false)
	var replay_top: float = Formations.play_field_top(false)
	var replay_bottom: float = Formations.play_field_bottom(float(720), true)
	var view_top: float = Formations.viewer_field_top()
	var view_bottom: float = Formations.viewer_field_bottom(float(720))
	var seed := 11
	var prints: Array = []
	var ok := true
	if live_top < Formations.HORIZON_Y or live_top - Formations.PLAY_SPRITE_H < Formations.RALLY_BOTTOM:
		print("FORMATION live top band too high")
		ok = false
	if replay_top < Formations.HORIZON_Y or view_top < Formations.HORIZON_Y:
		print("FORMATION replay/viewer top band above horizon")
		ok = false
	if live_bottom > float(720) - float(64) or replay_bottom > float(720) - float(148):
		print("FORMATION bottom band hits Turn overlay")
		ok = false
	for fid in ids:
		var laid: Dictionary = Formations.layout(slots, str(fid), false, front, rear, live_top, live_bottom, false, seed)
		var sig := _signature(laid)
		prints.append(sig)
		print("FORMATION ", fid, " ", sig)
		var banner: Vector2 = laid.get("banner", Vector2.ZERO)
		if banner.x >= front - float(32):
			print("FORMATION banner not rear for ", fid)
			ok = false
		ok = _band_ok(laid, live_top, live_bottom, true) and ok
		var replayed: Dictionary = Formations.layout(slots, str(fid), false, front, rear, replay_top, replay_bottom, false, seed)
		ok = _band_ok(replayed, replay_top, replay_bottom, false) and ok
		var viewed: Dictionary = Formations.layout(slots, str(fid), true, float(860), float(980), view_top, view_bottom, false, seed)
		ok = _band_ok(viewed, view_top, view_bottom, false) and ok
		var routed: Dictionary = Formations.layout(slots, str(fid), false, float(210), float(92), live_top, live_bottom, true, seed)
		ok = _band_ok(routed, live_top, live_bottom, true) and ok
	for i in prints.size():
		for j in range(i + 1, prints.size()):
			if str(prints[i]) == str(prints[j]):
				print("FORMATION silhouettes collided ", ids[i], " ", ids[j])
				ok = false
	var routed_line: Dictionary = Formations.layout(slots, "wide_line", false, float(210), float(92), live_top, live_bottom, true, seed)
	var steady: Dictionary = Formations.layout(slots, "wide_line", false, front, rear, live_top, live_bottom, false, seed)
	if _signature(routed_line) == _signature(steady):
		print("FORMATION rout scatter missing")
		ok = false
	print("FORMATION_LAYOUT pass=", ok)
	quit(0 if ok else 1)


func _band_ok(laid: Dictionary, top: float, bottom: float, live: bool) -> bool:
	var min_y := top
	var max_y := top
	var seen := false
	for point in laid.get("points", []):
		var pos: Vector2 = (point as Dictionary).get("pos", Vector2.ZERO)
		if not seen:
			min_y = pos.y
			max_y = pos.y
			seen = true
		else:
			min_y = minf(min_y, pos.y)
			max_y = maxf(max_y, pos.y)
	if min_y < top or max_y > bottom:
		print("FORMATION unit outside Y band ", min_y, " ", max_y, " band ", top, " ", bottom)
		return false
	if min_y < Formations.HORIZON_Y:
		print("FORMATION top unit above horizon ", min_y)
		return false
	if live and min_y - Formations.PLAY_SPRITE_H < Formations.RALLY_BOTTOM:
		print("FORMATION top unit overlaps Rally box ", min_y)
		return false
	if live and max_y > float(720) - float(64):
		print("FORMATION bottom unit hits Turn overlay ", max_y)
		return false
	return true


func _signature(laid: Dictionary) -> String:
	var bits: PackedStringArray = PackedStringArray()
	for point in laid.get("points", []):
		var pos: Vector2 = (point as Dictionary).get("pos", Vector2.ZERO)
		bits.append("%s:%d:%d" % [str((point as Dictionary).get("unit", "")), int(round(pos.x)), int(round(pos.y))])
	return ",".join(bits)
