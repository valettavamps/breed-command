extends RefCounted
## Loads the production art pack from assets/art/manifest.json.
## Screens read paths, sizes, and pivots from the manifest.

const ROOT := "res://assets/art/"
const MANIFEST := "res://assets/art/manifest.json"
const HashUtil = preload("res://scripts/hash_util.gd")
const TINT_SHADER := preload("res://viewer/unit_tint.gdshader")

const KEY_BLUE := Color(0.1607843137, 0.2784313725, 0.5490196078)
const TINT_RED := Color(0.5490196078, 0.1803921569, 0.1607843137)

# Painted-map anchors for campaign.locations. Layout only.
const MAP_PINS := {
	"ashford_crossroads": Vector2(610, 390),
	"fort_corwen": Vector2(760, 330),
	"harrow_wood": Vector2(430, 360),
	"kestrel_ridge": Vector2(500, 530),
	"blackwater_ford": Vector2(640, 300),
	"millbrook_bridge": Vector2(700, 250),
	"saint_aubin_redoubt": Vector2(780, 455),
	"greyfriars_heights": Vector2(700, 545),
	"the_thornwood": Vector2(690, 175),
	"castle_varne": Vector2(800, 575),
}

var manifest: Dictionary = {}
var by_path: Dictionary = {}
var textures: Dictionary = {}
var tinted: Dictionary = {}
var missing: PackedStringArray = PackedStringArray()
var portrait_order: Array = []
var unit_canvas: Dictionary = {}
var category_paths: Dictionary = {}


func load_all() -> bool:
	missing = PackedStringArray()
	textures.clear()
	by_path.clear()
	category_paths.clear()
	unit_canvas.clear()
	if not FileAccess.file_exists(MANIFEST):
		push_error("art manifest missing: %s" % MANIFEST)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not (parsed is Dictionary):
		push_error("art manifest is not an object")
		return false
	manifest = parsed
	portrait_order = manifest.get("portrait_layer_order_bottom_to_top", [])
	var assets: Array = manifest.get("assets", [])
	for row in assets:
		if not (row is Dictionary):
			continue
		var rel := str(row.get("path", ""))
		by_path[rel] = row
		var cat := str(row.get("category", ""))
		if not category_paths.has(cat):
			category_paths[cat] = []
		(category_paths[cat] as Array).append(rel)
		if cat == "unit_sprite":
			var unit := str(row.get("unit", ""))
			if not unit_canvas.has(unit):
				unit_canvas[unit] = {
					"width": int(row.get("width", 0)),
					"height": int(row.get("height", 0)),
					"states": {},
				}
			var states: Dictionary = unit_canvas[unit]["states"]
			var state := str(row.get("state", ""))
			if not states.has(state):
				states[state] = []
			(states[state] as Array).append({"frame": int(row.get("frame", 1)), "path": rel})
		_load_tex(rel)
	for unit_id in unit_canvas.keys():
		var states: Dictionary = unit_canvas[unit_id]["states"]
		for state in states.keys():
			var rows: Array = states[state]
			rows.sort_custom(func(a, b): return int(a["frame"]) < int(b["frame"]))
			var paths: Array = []
			for row in rows:
				paths.append(str(row["path"]))
			states[state] = paths
	var expected := int(manifest.get("asset_count", assets.size()))
	if textures.size() != expected or missing.size() > 0:
		push_error("art load %d/%d missing %s" % [textures.size(), expected, str(missing)])
		return false
	print("ART_LOAD ", textures.size(), "/", expected)
	return true


func _load_tex(rel: String) -> void:
	var path := ROOT + rel
	var tex: Texture2D = null
	if _imported_ready(path):
		tex = load(path)
	if tex == null:
		tex = _load_png(path)
	if tex == null:
		missing.append(rel)
		push_error("art failed to load: %s" % path)
		return
	textures[rel] = tex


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


func _load_png(path: String) -> Texture2D:
	# Headless CI can leave .import files without a generated .ctex cache.
	# Load the PNG bytes directly so screens still draw the production art.
	var disk := path
	if disk.begins_with("res://"):
		disk = ProjectSettings.globalize_path(disk)
	if not FileAccess.file_exists(disk):
		return null
	var img := Image.new()
	var err := img.load(disk)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)


func tex(rel: String) -> Texture2D:
	return textures.get(rel, null)


func tex_for_side(rel: String, reds: bool) -> Texture2D:
	if not reds:
		return tex(rel)
	if tinted.has(rel):
		return tinted[rel]
	var src: Texture2D = tex(rel)
	if src == null:
		return null
	var img := src.get_image()
	if img == null:
		return src
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	_recolor_red(img)
	var out := ImageTexture.create_from_image(img)
	tinted[rel] = out
	return out


func _recolor_red(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var key := KEY_BLUE
	var tint := TINT_RED
	var key_luma := maxf(0.299 * key.r + 0.587 * key.g + 0.114 * key.b, 0.001)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a <= 0.01:
				continue
			var d := Vector3(c.r, c.g, c.b).distance_to(Vector3(key.r, key.g, key.b))
			if d < 0.30:
				var luma := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
				var shifted := Color(
					clampf(tint.r * (luma / key_luma), 0.0, 1.0),
					clampf(tint.g * (luma / key_luma), 0.0, 1.0),
					clampf(tint.b * (luma / key_luma), 0.0, 1.0),
					c.a
				)
				var inner := 0.15
				var wgt := 1.0
				if d > inner:
					wgt = 1.0 - clampf((d - inner) / 0.15, 0.0, 1.0)
				c = c.lerp(shifted, wgt)
			if c.b > c.r + 0.04 and c.b >= c.g - 0.02:
				var swapped := Color(c.b, c.g * 0.55, c.r * 0.45, c.a)
				c = swapped
			img.set_pixel(x, y, c)


func meta(rel: String) -> Dictionary:
	return by_path.get(rel, {})


func size_of(rel: String) -> Vector2:
	var row: Dictionary = meta(rel)
	return Vector2(float(row.get("width", 0)), float(row.get("height", 0)))


func variant_count(category: String) -> int:
	return (category_paths.get(category, []) as Array).size()


func unit_art_id(unit_id: String) -> String:
	if unit_id == "cannon":
		return "gun_section"
	return unit_id


func unit_frame_path(unit_id: String, state: String, frame: int) -> String:
	var art := unit_art_id(unit_id)
	var canvas: Dictionary = unit_canvas.get(art, {})
	var states: Dictionary = canvas.get("states", {})
	var use := state
	if not states.has(use):
		if states.has("idle"):
			use = "idle"
		elif states.size() > 0:
			use = str(states.keys()[0])
		else:
			return ""
	var frames: Array = states[use]
	if frames.is_empty():
		return ""
	var idx := frame - 1
	if idx < 0:
		idx = 0
	if idx >= frames.size():
		idx = frames.size() - 1
	return str(frames[idx])


func unit_frame_count(unit_id: String, state: String) -> int:
	var art := unit_art_id(unit_id)
	var canvas: Dictionary = unit_canvas.get(art, {})
	var states: Dictionary = canvas.get("states", {})
	if not states.has(state):
		return 0
	return (states[state] as Array).size()


func icon_rel(kind: String, id: String) -> String:
	return "icons/icon_%s_%s_00.png" % [kind, id]


func rank_icon_rel(rank_id: String) -> String:
	return icon_rel("rank", rank_id)


func rank_portrait_rel(rank_order: int) -> String:
	return "portraits/insignia/portrait_rank_%02d.png" % rank_order


func named_rel(who: String) -> String:
	return "portraits/named/portrait_named_%s_00.png" % who


func terrain_rel(terrain_id: String) -> String:
	return "terrain/terrain_%s_00.png" % terrain_id


func marker_rel(terrain_id: String, fort: bool) -> String:
	if fort:
		return "map/map_marker_fort_00.png"
	if terrain_id == "open_field":
		return "map/map_marker_open_00.png"
	if terrain_id == "river_crossing":
		return "map/map_marker_river_00.png"
	return "map/map_marker_%s_00.png" % terrain_id


func flag_rel(side: String) -> String:
	if side == "reds":
		return "map/map_flag_reds_00.png"
	return "map/map_flag_blues_00.png"


func founder_look(officer_id: String) -> Dictionary:
	return {
		"face": _pick_variant(officer_id, "face", "portrait_face"),
		"coat": 1,
		"collar": _pick_variant(officer_id, "collar", "portrait_collar"),
		"beard": _pick_variant(officer_id, "beard", "portrait_beard"),
		"hair": _pick_variant(officer_id, "hair", "portrait_hair"),
	}


func portrait_look(officer: Dictionary, pedigree: Dictionary) -> Dictionary:
	var oid := str(officer.get("id", ""))
	var parents = officer.get("parents", [])
	var look: Dictionary
	if parents is Array and (parents as Array).size() >= 2:
		var pa: Dictionary = _look_of(str(parents[0]), pedigree)
		var pb: Dictionary = _look_of(str(parents[1]), pedigree)
		look = {
			"face": _inherit_part(oid, "face", pa, pb),
			"coat": 1,
			"collar": _inherit_part(oid, "collar", pa, pb),
			"beard": _inherit_part(oid, "beard", pa, pb),
			"hair": _inherit_part(oid, "hair", pa, pb),
		}
	else:
		look = founder_look(oid)
	look["rank_id"] = str(officer.get("rank_id", ""))
	return look


func _look_of(oid: String, pedigree: Dictionary) -> Dictionary:
	if pedigree.has(oid) and pedigree[oid] is Dictionary:
		return portrait_look(pedigree[oid], pedigree)
	return founder_look(oid)


func _inherit_part(child_id: String, part: String, pa: Dictionary, pb: Dictionary) -> int:
	# Visual hash only. Never touches battle, breeding, or board RNG streams.
	if (HashUtil.fnv32("%s|look|%s" % [child_id, part]) & 1) == 0:
		return int(pa.get(part, 1))
	return int(pb.get(part, 1))


func _pick_variant(officer_id: String, part: String, category: String) -> int:
	var n := variant_count(category)
	if n <= 0:
		return 1
	return 1 + int(HashUtil.fnv32("%s|look|%s" % [officer_id, part]) % n)


func rank_order_of(rank_id: String, ranks: Array) -> int:
	for row in ranks:
		if str(row.get("id", "")) == rank_id:
			return int(row.get("order", 1))
	return 1


func draw_texture_rect(ci: CanvasItem, rel: String, rect: Rect2, tile := false, modulate := Color.WHITE) -> void:
	var t := tex(rel)
	if t == null:
		ci.draw_rect(rect, Color(1, 0, 1, 0.85))
		return
	ci.draw_texture_rect(t, rect, tile, modulate)


func draw_icon(ci: CanvasItem, rel: String, center: Vector2, side: float = 0.0) -> void:
	var sz := size_of(rel)
	if side <= 0.0:
		side = sz.x
	var rect := Rect2(center.x - side * 0.5, center.y - side * 0.5, side, side)
	draw_texture_rect(ci, rel, rect)


func draw_paper(ci: CanvasItem, rect: Rect2) -> void:
	draw_texture_rect(ci, "textures/paper_tile.png", rect, true)


func draw_portrait(ci: CanvasItem, officer: Dictionary, pedigree: Dictionary, ranks: Array, rect: Rect2) -> void:
	var look: Dictionary = portrait_look(officer, pedigree)
	var order := rank_order_of(str(look.get("rank_id", "")), ranks)
	var layers: Array = [
		"portraits/parts/portrait_face_%02d.png" % int(look["face"]),
		"portraits/parts/portrait_coat_01.png",
		"portraits/parts/portrait_collar_%02d.png" % int(look["collar"]),
		"portraits/parts/portrait_beard_%02d.png" % int(look["beard"]),
		"portraits/parts/portrait_hair_%02d.png" % int(look["hair"]),
		rank_portrait_rel(order),
	]
	for rel in layers:
		var modulate := Color.WHITE
		if str(rel).find("portrait_coat_") >= 0:
			modulate = KEY_BLUE
		draw_texture_rect(ci, str(rel), rect, false, modulate)


func draw_named(ci: CanvasItem, who: String, rect: Rect2) -> void:
	draw_texture_rect(ci, named_rel(who), rect)


func make_tint_material(reds: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TINT_SHADER
	mat.set_shader_parameter("key_color", KEY_BLUE)
	mat.set_shader_parameter("tint_color", TINT_RED)
	mat.set_shader_parameter("tint_enabled", reds)
	return mat


func apply_bottom_center(sprite: Sprite2D, rel: String) -> void:
	var sz := size_of(rel)
	sprite.centered = false
	sprite.offset = Vector2(-sz.x * 0.5, -sz.y)
	sprite.texture = tex(rel)
