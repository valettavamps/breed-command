extends Node
## Persisted display and volume settings in user://settings.cfg.

const PATH := "user://settings.cfg"
const RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1280, 800),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

var fullscreen := false
var resolution := Vector2i(1280, 720)
var master_volume := 0.8


func _ready() -> void:
	load_from_disk()
	apply()


func load_from_disk() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	var w := int(cfg.get_value("display", "width", 1280))
	var h := int(cfg.get_value("display", "height", 720))
	resolution = Vector2i(w, h)
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.8)), 0.0, 1.0)


func save_to_disk() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "width", resolution.x)
	cfg.set_value("display", "height", resolution.y)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.save(PATH)


func apply() -> void:
	if DisplayServer.get_name() == "headless":
		_apply_volume()
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(resolution)
	_apply_volume()


func set_fullscreen(on: bool) -> void:
	fullscreen = on
	apply()
	save_to_disk()


func set_resolution(size: Vector2i) -> void:
	resolution = size
	if not fullscreen:
		apply()
	save_to_disk()


func set_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_apply_volume()
	save_to_disk()


func _apply_volume() -> void:
	var db := -80.0
	if master_volume > 0.001:
		db = linear_to_db(master_volume)
	AudioServer.set_bus_volume_db(0, db)
