extends Node
## Basic audio for AC-10. Loads committed WAV assets. Safe under --headless / Dummy.

const PATHS := {
	"click": "res://assets/audio/ui_click.wav",
	"musket": "res://assets/audio/musket_volley.wav",
	"cannon": "res://assets/audio/cannon_volley.wav",
	"ambience": "res://assets/audio/battle_ambience.wav",
	"music": "res://assets/audio/menu_music.wav",
}

var _players: Dictionary = {}
var _oneshots: Array = []
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var enabled := true
var load_errors: PackedStringArray = PackedStringArray()
var last_played: PackedStringArray = PackedStringArray()
var click_count := 0
var music_started := false
var ambience_started := false
var volley_started := false


func _ready() -> void:
	_music = _make_player("music")
	_ambience = _make_player("ambience")
	for key in PATHS.keys():
		_players[key] = _load_wav(str(PATHS[key]), key == "ambience" or key == "music")
	if load_errors.is_empty():
		print("AUDIO_LOAD ok ", PATHS.size())
	else:
		for err in load_errors:
			push_error(err)


func _exit_tree() -> void:
	shutdown()


func shutdown() -> void:
	_oneshots.clear()
	var kids := get_children()
	for child in kids:
		if child is AudioStreamPlayer:
			var player := child as AudioStreamPlayer
			player.stop()
			player.stream = null
			remove_child(player)
			player.free()
	_music = null
	_ambience = null
	_players.clear()


func loaded_ok() -> bool:
	if not load_errors.is_empty():
		return false
	for key in PATHS.keys():
		if _players.get(key, null) == null:
			return false
	return true


func play_click() -> void:
	click_count += 1
	_play_oneshot("click")


func play_musket() -> void:
	volley_started = true
	_play_oneshot("musket")


func play_cannon() -> void:
	volley_started = true
	_play_oneshot("cannon")


func play_battle_bed() -> void:
	ambience_started = true
	music_started = true
	_loop(_ambience, "ambience")
	_loop(_music, "music")


func play_menu_music() -> void:
	_stop(_ambience)
	music_started = true
	_loop(_music, "music")


func stop_battle_bed() -> void:
	_stop(_ambience)


func _make_player(label: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = label
	p.bus = "Master"
	add_child(p)
	return p


func _play_oneshot(key: String) -> void:
	last_played.append(key)
	if not enabled:
		return
	var stream: AudioStream = _players.get(key, null)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = "Master"
	add_child(p)
	_oneshots.append(p)
	p.finished.connect(func():
		_oneshots.erase(p)
		p.stream = null
		p.queue_free()
	)
	p.play()


func _loop(player: AudioStreamPlayer, key: String) -> void:
	last_played.append(key)
	if player == null:
		return
	var stream: AudioStream = _players.get(key, null)
	if stream == null:
		return
	if player.playing and player.stream == stream:
		return
	player.stream = stream
	player.play()


func _stop(player: AudioStreamPlayer) -> void:
	if player != null and player.playing:
		player.stop()


func _load_wav(path: String, loop: bool) -> AudioStream:
	if _imported_ready(path):
		var loaded = load(path)
		if loaded is AudioStream:
			if loop and loaded is AudioStreamWAV:
				(loaded as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			return loaded
	var disk := path
	if disk.begins_with("res://"):
		disk = ProjectSettings.globalize_path(disk)
	if not FileAccess.file_exists(disk):
		load_errors.append("audio missing: %s" % path)
		return null
	var wav := _wav_from_file(disk)
	if wav == null:
		load_errors.append("audio load failed: %s" % path)
		return null
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.data.size() / 2)
	return wav


func _imported_ready(path: String) -> bool:
	var imp := path + ".import"
	if not FileAccess.file_exists(imp):
		return false
	var text := FileAccess.get_file_as_string(imp)
	var key := "path=\""
	var at := text.find(key)
	if at < 0:
		return false
	var start := at + key.length()
	var stop := text.find("\"", start)
	if stop < 0:
		return false
	var dest := text.substr(start, stop - start)
	if dest.begins_with("res://"):
		dest = ProjectSettings.globalize_path(dest)
	return FileAccess.file_exists(dest)


func _wav_from_file(disk: String) -> AudioStreamWAV:
	var f := FileAccess.open(disk, FileAccess.READ)
	if f == null:
		return null
	var bytes := f.get_buffer(f.get_length())
	f.close()
	if bytes.size() < 44:
		return null
	# Minimal PCM WAV reader for 16-bit mono.
	var data_at := 44
	var pcm := bytes.slice(data_at)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	wav.data = pcm
	return wav
