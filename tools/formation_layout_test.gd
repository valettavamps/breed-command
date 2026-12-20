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
	var top := float(160)
	var bottom := float(560)
	var seed := 11
	var prints: Array = []
	var ok := true
	for fid in ids:
		var laid: Dictionary = Formations.layout(slots, str(fid), false, front, rear, top, bottom, false, seed)
		var sig := _signature(laid)
		prints.append(sig)
		print("FORMATION ", fid, " ", sig)
		var banner: Vector2 = laid.get("banner", Vector2.ZERO)
		if banner.x >= front - float(32):
			print("FORMATION banner not rear for ", fid)
			ok = false
	for i in prints.size():
		for j in range(i + 1, prints.size()):
			if str(prints[i]) == str(prints[j]):
				print("FORMATION silhouettes collided ", ids[i], " ", ids[j])
				ok = false
	var routed: Dictionary = Formations.layout(slots, "wide_line", false, float(210), float(92), top, bottom, true, seed)
	var steady: Dictionary = Formations.layout(slots, "wide_line", false, front, rear, top, bottom, false, seed)
	if _signature(routed) == _signature(steady):
		print("FORMATION rout scatter missing")
		ok = false
	print("FORMATION_LAYOUT pass=", ok)
	quit(0 if ok else 1)


func _signature(laid: Dictionary) -> String:
	var bits: PackedStringArray = PackedStringArray()
	for point in laid.get("points", []):
		var pos: Vector2 = (point as Dictionary).get("pos", Vector2.ZERO)
		bits.append("%s:%d:%d" % [str((point as Dictionary).get("unit", "")), int(round(pos.x)), int(round(pos.y))])
	return ",".join(bits)
