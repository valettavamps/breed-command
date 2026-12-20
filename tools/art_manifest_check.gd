extends SceneTree
## Load every manifest row. Expect 130/130.

const ArtLib = preload("res://viewer/art_lib.gd")


func _init() -> void:
	var art = ArtLib.new()
	var ok: bool = art.load_all()
	var expected := 130
	if art.manifest.has("asset_count"):
		expected = int(art.manifest["asset_count"])
	var loaded: int = art.textures.size()
	print("ART_MANIFEST ", loaded, "/", expected, " missing ", art.missing.size())
	quit(0 if ok and loaded == expected and expected == 130 else 1)
