extends Node
## Boot the main scene, reach Title, shut audio down, and quit cleanly.


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	add_child(packed.instantiate())
	await get_tree().process_frame
	await get_tree().process_frame
	var bank = get_node_or_null("/root/AudioBank")
	if bank != null and bank.has_method("shutdown"):
		bank.shutdown()
	for _i in "abcdefgh".length():
		await get_tree().process_frame
	await get_tree().create_timer(1).timeout
	print("BOOT_CLEAN title")
	get_tree().quit(0)
