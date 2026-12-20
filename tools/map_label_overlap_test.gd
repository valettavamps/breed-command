extends Node
## Campaign label plates must not overlap at the four playable window sizes.

const MapLabels = preload("res://game/map_labels.gd")

const SIZES := [
	Vector2i(1280, 720),
	Vector2i(1280, 800),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var game = get_node_or_null("/root/Game")
	if game == null:
		print("MAP_LABELS Game missing")
		get_tree().quit(1)
		return
	var packed: PackedScene = load("res://game/main.tscn")
	add_child(packed.instantiate())
	await _frames()
	if str(game.session.scope_id) == "":
		game.new_barracks("Hawthorne")
	game.session.use_clock("2026-11-23T00:05:00Z")
	game.session.open_assignments()
	var ok := true
	for size in SIZES:
		DisplayServer.window_set_size(size)
		await _frames()
		game.goto("campaign")
		await _frames()
		await get_tree().process_frame
		var screen = _screen()
		if screen == null or screen.get("map_view") == null:
			print("MAP_LABELS campaign map missing at ", size)
			ok = false
			continue
		var map_view = screen.get("map_view")
		if not map_view.has_method("plate_rects"):
			print("MAP_LABELS plate_rects missing")
			ok = false
			continue
		var plates: Array = map_view.plate_rects()
		var overlaps: int = MapLabels.overlap_count(plates)
		var pin_hits := 0
		if map_view.get("label_rows") != null:
			pin_hits = MapLabels.pin_overlap_count(map_view.get("label_rows"), float(13))
		print("MAP_LABELS playable ", size.x, "x", size.y, " plates=", plates.size(), " overlaps=", overlaps, " pin_hits=", pin_hits)
		if plates.size() < "abcdefghij".length() or overlaps != 0 or pin_hits != 0:
			ok = false
		for plate in plates:
			var rect: Rect2 = plate
			if rect.size.x <= 1 or rect.size.y <= 1:
				print("MAP_LABELS empty plate at ", size)
				ok = false
	print("MAP_LABELS pass=", ok)
	get_tree().quit(0 if ok else 1)


func _screen():
	var main := get_child(0)
	if main == null:
		return null
	var host = main.get("host")
	if host != null and host.get_child_count() > 0:
		return host.get_child(0)
	return null


func _frames() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
