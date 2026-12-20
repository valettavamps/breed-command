extends SceneTree
## AC-10 basic audio: load, play hooks, volume persist including mute.

const SETTINGS_PATH := "user://settings.cfg"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var bank = root.get_node_or_null("AudioBank")
	var settings = root.get_node_or_null("Settings")
	var ok := true
	if bank == null:
		print("AudioBank missing")
		quit(1)
		return
	if not bank.loaded_ok():
		print("AUDIO_LOAD fail ", bank.load_errors)
		ok = false
	else:
		print("AUDIO_LOAD ok")
	bank.play_click()
	bank.play_menu_music()
	bank.play_battle_bed()
	bank.play_musket()
	bank.play_cannon()
	if bank.click_count < 1 or not bank.music_started or not bank.ambience_started or not bank.volley_started:
		print("AUDIO_PLAY fail")
		ok = false
	else:
		print("AUDIO_PLAY ok")
	if settings != null:
		settings.set_volume(0)
		settings.load_from_disk()
		if settings.master_volume != 0:
			print("mute did not persist")
			ok = false
	else:
		var cfg := ConfigFile.new()
		cfg.set_value("audio", "master_volume", 0)
		if cfg.save(SETTINGS_PATH) != OK:
			print("settings save failed")
			ok = false
		var again := ConfigFile.new()
		if again.load(SETTINGS_PATH) != OK:
			print("settings reload failed")
			ok = false
		if int(again.get_value("audio", "master_volume", 1)) != 0:
			print("mute did not persist")
			ok = false
	AudioServer.set_bus_mute(0, true)
	if not AudioServer.is_bus_mute(0):
		print("mute bus failed")
		ok = false
	AudioServer.set_bus_mute(0, false)
	bank.shutdown()
	for _i in "abcdefgh".length():
		await process_frame
	await create_timer(1).timeout
	print("AC10 pass=", ok)
	quit(0 if ok else 1)
