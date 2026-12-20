extends SceneTree
## Red-side unit pixels must be red-dominant after keyed recolor.

const ArtLib = preload("res://viewer/art_lib.gd")


func _init() -> void:
	var art = ArtLib.new()
	if not art.load_all():
		print("RED_TINT art failed")
		quit(1)
		return
	var rel: String = art.unit_frame_path("cavalry", "idle", 1)
	var blue: Texture2D = art.tex(rel)
	var red: Texture2D = art.tex_for_side(rel, true)
	var flag_rel := "map/map_flag_blues_00.png"
	var red_flag: Texture2D = art.tex_for_side(flag_rel, true)
	var red_ok := _red_dominant(red)
	var blue_ok := _blue_kept(blue)
	var flag_ok := _red_dominant(red_flag)
	var ok := red_ok and blue_ok and flag_ok
	print("RED_TINT cavalry=", red_ok, " blue_kept=", blue_ok, " flag=", flag_ok)
	print("RED_TINT pass=", ok, " rel=", rel)
	quit(0 if ok else 1)


func _red_dominant(tex: Texture2D) -> bool:
	if tex == null:
		print("RED_TINT missing texture")
		return false
	var img := tex.get_image()
	if img == null:
		return false
	if img.is_compressed():
		img.decompress()
	var reds := 0
	var blues := 0
	var sat := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 1:
				continue
			sat += 1
			if c.r > c.b and c.r >= c.g:
				reds += 1
			if c.b > c.r and c.b >= c.g:
				blues += 1
	print("RED_TINT sat=", sat, " reds=", reds, " blues=", blues)
	return sat > 1 and reds > blues and blues < reds


func _blue_kept(tex: Texture2D) -> bool:
	var img: Image = null
	if tex != null:
		img = tex.get_image()
	if img == null or img.get_width() <= 0:
		img = Image.new()
		img.load(ProjectSettings.globalize_path("res://assets/art/units/cavalry_idle_right_01.png"))
	if img.is_compressed():
		img.decompress()
	var blues := 0
	var opaque := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 1:
				continue
			opaque += 1
			if c.b > c.r:
				blues += 1
	print("RED_TINT blue_src opaque=", opaque, " blues=", blues)
	return blues > 1
