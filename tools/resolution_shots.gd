extends Node
## Capture army and campaign at the four required window sizes.


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	add_child(packed.instantiate())
	await get_tree().process_frame
	Game.new_barracks("Hawthorne")
	var sizes := [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(2560, 1440)]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/qa/v1-playable/resolutions"))
	for size in sizes:
		DisplayServer.window_set_size(size)
		await get_tree().process_frame
		await get_tree().process_frame
		Game.goto("army")
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save("army_%dx%d.png" % [size.x, size.y])
		Game.session.use_clock("2026-11-23T00:05:00Z")
		Game.session.open_assignments()
		Game.goto("campaign")
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save("campaign_%dx%d.png" % [size.x, size.y])
	print("RES_SHOTS_OK")
	get_tree().quit(0)


func _save(name: String) -> void:
	var path := ProjectSettings.globalize_path("res://docs/qa/v1-playable/resolutions").path_join(name)
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("RES_SHOT ", path, " ", img.get_width(), "x", img.get_height())
