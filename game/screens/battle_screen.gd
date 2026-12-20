extends Control
## Live battle viewer and replay playback. Reads the stored battle log.

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART

var log: Dictionary = {}
var slots := {"A": [], "B": []}
var tick_i := 0
var playing := true
var speed := 1.0
var ended := false
var field: Control
var hud_title: Label
var messenger_btn: Button
var messenger_box: Control
var stats: Label
var slider: HSlider
var speed_btn: Button
var acc := 0.0
var entry: Dictionary = {}


func _ready() -> void:
	UI.full_rect(self)
	if Game.battle_index < 0 or Game.battle_index >= Game.session.archive.size():
		add_child(UI.label("No battle to watch.", 22))
		return
	entry = Game.session.archive[Game.battle_index]
	log = Game.session.ensure_battle_log(Game.battle_index)
	entry = Game.session.archive[Game.battle_index]
	_build_slots()
	var terrain := str(entry.get("terrain", "open_field"))
	UI.backdrop(self, Game.art, Game.art.terrain_rel(terrain))
	field = _Field.new()
	field.viewer = self
	UI.full_rect(field)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(field)
	_build_hud()
	if Game.battle_replay or str(entry.get("viewing", "")) != "first":
		playing = true
	_refresh()


func _process(delta: float) -> void:
	if log.is_empty() or ended or not playing:
		return
	acc += delta * speed
	if acc < 0.45:
		return
	acc = 0.0
	_step(1)


func _build_slots() -> void:
	var army_a: Dictionary = entry.get("army_a", {})
	var army_b: Dictionary = entry.get("army_b", {})
	slots["A"] = Game.session.army_slots(army_a.get("units", {}))
	slots["B"] = Game.session.army_slots(army_b.get("units", {}))


func _build_hud() -> void:
	var top := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.94)
	style.set_content_margin_all(8)
	top.add_theme_stylebox_override("panel", style)
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 12
	top.offset_right = -12
	top.offset_top = 8
	top.offset_bottom = 78
	add_child(top)
	var col := VBoxContainer.new()
	top.add_child(col)
	var heading := "First viewing"
	if Game.battle_replay or str(entry.get("viewing", "")) != "first":
		heading = "Replay"
	hud_title = UI.label("%s    %s" % [heading, Game.session.label_terrain(str(entry.get("terrain", "")))], 20)
	col.add_child(hud_title)
	col.add_child(UI.label("Blues vs Reds", 16, ART["blue"]))

	var live: bool = (not Game.battle_replay) and str(entry.get("viewing", "")) == "first"
	if live:
		messenger_box = HBoxContainer.new()
		messenger_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		messenger_box.offset_left = -420
		messenger_box.offset_right = -16
		messenger_box.offset_top = 88
		messenger_box.offset_bottom = 280
		add_child(messenger_box)
		messenger_box.add_child(UI.framed_portrait(Game.art, "messenger", Vector2(110, 140)))
		var mcol := VBoxContainer.new()
		messenger_box.add_child(mcol)
		messenger_btn = UI.button(Game.session.rally_label())
		messenger_btn.custom_minimum_size = Vector2(280, 88)
		messenger_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var button: Dictionary = Game.session.messenger_button(Game.battle_index)
		messenger_btn.disabled = not bool(button.get("enabled", false))
		messenger_btn.pressed.connect(_send)
		mcol.add_child(messenger_btn)

	stats = UI.label("", 14)
	stats.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	stats.offset_left = 16
	stats.offset_right = -16
	stats.offset_top = -150
	stats.offset_bottom = -96
	add_child(stats)

	if Game.battle_replay or str(entry.get("viewing", "")) != "first":
		_build_replay_bar()


func _build_replay_bar() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 12
	bar.offset_right = -12
	bar.offset_top = -84
	bar.offset_bottom = -12
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	var back := UI.button("Archive")
	back.custom_minimum_size = Vector2(110, 44)
	back.pressed.connect(func(): Game.goto("archive"))
	bar.add_child(back)
	var play := UI.button("Play")
	play.custom_minimum_size = Vector2(90, 44)
	play.pressed.connect(func(): playing = true)
	bar.add_child(play)
	var pause := UI.button("Pause")
	pause.custom_minimum_size = Vector2(90, 44)
	pause.pressed.connect(func(): playing = false)
	bar.add_child(pause)
	var step_b := UI.button("Step -")
	step_b.custom_minimum_size = Vector2(90, 44)
	step_b.pressed.connect(func(): _step(-1))
	bar.add_child(step_b)
	var step_f := UI.button("Step +")
	step_f.custom_minimum_size = Vector2(90, 44)
	step_f.pressed.connect(func(): _step(1))
	bar.add_child(step_f)
	speed_btn = UI.button("1x")
	speed_btn.custom_minimum_size = Vector2(70, 44)
	speed_btn.pressed.connect(_cycle_speed)
	bar.add_child(speed_btn)
	slider = HSlider.new()
	slider.min_value = 0
	slider.max_value = max(0, (log.get("ticks", []) as Array).size() - 1)
	slider.step = 1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(v: float):
		tick_i = int(v)
		ended = false
		_refresh()
	)
	bar.add_child(slider)


func _send() -> void:
	var ticks: Array = log.get("ticks", [])
	var tick := 1
	if tick_i >= 0 and tick_i < ticks.size():
		tick = int(ticks[tick_i].get("t", tick_i + 1))
	var step: Dictionary = Game.session.send_messenger(Game.battle_index, tick)
	if bool(step.get("ok", false)):
		Game.persist()
		log = Game.session.ensure_battle_log(Game.battle_index)
		entry = Game.session.archive[Game.battle_index]
		if messenger_btn != null:
			messenger_btn.disabled = true
		_refresh()


func _cycle_speed() -> void:
	if speed < 1.5:
		speed = 2.0
	elif speed < 3.0:
		speed = 4.0
	else:
		speed = 1.0
	if speed_btn != null:
		speed_btn.text = "%dx" % int(speed)


func _step(dir: int) -> void:
	var ticks: Array = log.get("ticks", [])
	if ticks.is_empty():
		return
	tick_i = clampi(tick_i + dir, 0, ticks.size() - 1)
	if dir > 0 and tick_i >= ticks.size() - 1:
		ended = true
		playing = false
		if not Game.battle_replay:
			Game.finish_watch()
	_refresh()


func _refresh() -> void:
	if field != null:
		field.queue_redraw()
	if slider != null:
		slider.set_value_no_signal(tick_i)
	_update_stats()
	_play_tick_audio()
	if ended:
		_show_end()


func _update_stats() -> void:
	var ticks: Array = log.get("ticks", [])
	if ticks.is_empty() or stats == null:
		return
	var cur: Dictionary = ticks[tick_i]
	var bits: PackedStringArray = PackedStringArray()
	for side in ["A", "B"]:
		var state: Dictionary = cur.get("state", {}).get(side, {})
		var troops: Dictionary = state.get("troops", {})
		var line := "%s  infantry %s  cavalry %s  guns %s  morale %s" % [
			"Blues" if side == "A" else "Reds",
			str(int(troops.get("infantry", 0))),
			str(int(troops.get("cavalry", 0))),
			str(int(troops.get("cannon", 0))),
			str(int(state.get("morale", 0))),
		]
		bits.append(line)
	stats.text = "Turn overlay    " + "    ".join(bits)


func _play_tick_audio() -> void:
	var ticks: Array = log.get("ticks", [])
	if ticks.is_empty():
		return
	var cur: Dictionary = ticks[tick_i]
	for ev in cur.get("events", []):
		var kind := str((ev as Dictionary).get("type", ""))
		if kind == "cannon" or kind == "canister":
			AudioBank.play_cannon()
			return
		if kind == "volley":
			AudioBank.play_musket()
			return


func _show_end() -> void:
	var result: Dictionary = log.get("result", {})
	var winner := str(result.get("winner", entry.get("winner", "")))
	var line := "The battle is over."
	if winner == "A":
		line = "Blues win."
	elif winner == "B":
		line = "Reds win."
	elif winner == "draw":
		line = "The field is drawn."
	if hud_title != null:
		hud_title.text = line
	if messenger_box != null:
		messenger_box.visible = false


func slot_frac(side: String, slot: Dictionary, state: Dictionary) -> float:
	var unit := str(slot.get("unit", ""))
	var setup: Dictionary = log.get("setup", {}).get(side, {})
	var troops0: Dictionary = setup.get("troops", {})
	var reserve0: Dictionary = setup.get("reserve", {})
	var initial := float(troops0.get(unit, 0)) + float(reserve0.get(unit, 0))
	if initial <= 0.0:
		return 1.0
	var troops: Dictionary = state.get("troops", {})
	var reserve: Dictionary = state.get("reserve", {})
	var now := float(troops.get(unit, 0)) + float(reserve.get(unit, 0))
	return clampf(now / initial, 0.0, 1.0)


class _Field extends Control:
	var viewer

	func _draw() -> void:
		if viewer == null or viewer.log.is_empty():
			return
		var ticks: Array = viewer.log.get("ticks", [])
		if ticks.is_empty():
			return
		var cur: Dictionary = ticks[viewer.tick_i]
		var w := size.x
		var h := size.y
		_draw_side("A", false, w, h, cur)
		_draw_side("B", true, w, h, cur)
		_draw_heraldry(w, h)

	func _draw_side(side: String, reds: bool, w: float, h: float, tick: Dictionary) -> void:
		var row: Array = viewer.slots.get(side, [])
		var n: int = row.size()
		if n == 0:
			return
		var cols := 2
		var rows := int(ceil(float(n) / float(cols)))
		var top := 96.0
		var bottom := h - 72.0
		var slot_h := (bottom - top) / float(max(rows, 1))
		var state: Dictionary = tick.get("state", {}).get(side, {})
		for i in n:
			var slot: Dictionary = row[i]
			var frac: float = viewer.slot_frac(side, slot, state)
			if frac <= 0.0:
				continue
			var col := i % cols
			var row_i := int(i / cols)
			var x := 90.0 + float(col) * 110.0
			if reds:
				x = w - 200.0 + float(col) * 110.0
			var y := top + float(row_i) * slot_h + slot_h
			var unit := str(slot.get("unit", "infantry"))
			var rel: String = Game.art.unit_frame_path(unit, "idle", 1)
			var tex: Texture2D = Game.art.tex(rel)
			if tex != null:
				var canvas: Vector2 = Game.art.size_of(rel)
				var fit := 0.36
				if canvas.y > 0.0:
					fit = minf((slot_h * 0.78) / canvas.y, 0.38)
				var dw := canvas.x * fit
				var dh := canvas.y * fit
				var modulate := Color(1, 1, 1, 0.45 + 0.55 * frac)
				if reds:
					modulate = Color(1.0, 0.75, 0.72, modulate.a)
				else:
					modulate = Color(0.75, 0.82, 1.0, modulate.a)
				draw_texture_rect(tex, Rect2(x - dw * 0.5, y - dh, dw, dh), false, modulate)
			var label := "%d" % int(round(frac * 100.0))
			draw_string(ThemeDB.fallback_font, Vector2(x - 10, y + 14), label, HORIZONTAL_ALIGNMENT_LEFT, 40, 12, ART["ink"])

	func _draw_heraldry(w: float, h: float) -> void:
		var primary: Color = Game.heraldry_color(str(Game.session.heraldry.get("primary", "navy")))
		var secondary: Color = Game.heraldry_color(str(Game.session.heraldry.get("secondary", "gold")))
		draw_rect(Rect2(16, 88, 36, 48), primary)
		draw_rect(Rect2(34, 88, 18, 48), secondary)
		draw_rect(Rect2(16, 88, 36, 48), Color(0.72, 0.56, 0.22), false, 2.0)
		draw_string(ThemeDB.fallback_font, Vector2(58, 118), str(Game.session.house), HORIZONTAL_ALIGNMENT_LEFT, 180, 14, ART["ink"])
