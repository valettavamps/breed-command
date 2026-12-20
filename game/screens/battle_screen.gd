extends Control
## Live battle viewer and replay playback. Reads the stored battle log.

const UI = preload("res://game/ui_kit.gd")
const Palette = preload("res://viewer/placeholder_art.gd")
const ART = Palette.ART
const Formations = preload("res://game/formation_layout.gd")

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
var anim_t := 0.0
var entry: Dictionary = {}
var live_hud := false
var replay_hud := false
var continue_btn: Button
var banner: Control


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
	if live_hud and messenger_btn != null:
		UI.grab(messenger_btn)
	elif replay_hud:
		var play := find_child("ReplayPlay", true, false)
		if play is Control:
			UI.grab(play)


func _process(delta: float) -> void:
	anim_t += delta
	if field != null:
		field.queue_redraw()
	if log.is_empty() or ended or not playing:
		return
	acc += delta * speed
	if acc < 0.45:
		return
	acc = 0.0
	_step(1)


func _unhandled_input(event: InputEvent) -> void:
	if ended and (event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel")):
		_leave_battle()
		get_viewport().set_input_as_handled()
		return
	if replay_hud and event.is_action_pressed("ui_cancel"):
		Game.goto("archive")
		get_viewport().set_input_as_handled()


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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	top.add_child(row)
	banner = UI.HeraldryBanner.new()
	banner.custom_minimum_size = Vector2(48, 58)
	row.add_child(banner)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var heading := "First viewing"
	replay_hud = Game.battle_replay or str(entry.get("viewing", "")) != "first"
	if replay_hud:
		heading = "Replay"
	hud_title = UI.label_line("%s    %s    House %s" % [heading, Game.session.label_terrain(str(entry.get("terrain", ""))), Game.session.house], 20)
	col.add_child(hud_title)
	col.add_child(UI.label_line("Blues vs Reds", 16, ART["blue"]))

	live_hud = (not replay_hud) and str(entry.get("viewing", "")) == "first"
	if live_hud:
		messenger_box = PanelContainer.new()
		var mstyle := StyleBoxFlat.new()
		mstyle.bg_color = Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.94)
		mstyle.border_color = Color(0.55, 0.42, 0.22)
		mstyle.set_border_width_all(2)
		mstyle.set_content_margin_all(8)
		messenger_box.add_theme_stylebox_override("panel", mstyle)
		messenger_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
		messenger_box.offset_left = -300
		messenger_box.offset_right = 300
		messenger_box.offset_top = 84
		messenger_box.offset_bottom = 176
		add_child(messenger_box)
		var mrow := HBoxContainer.new()
		mrow.add_theme_constant_override("separation", 10)
		messenger_box.add_child(mrow)
		mrow.add_child(UI.framed_portrait(Game.art, "messenger", Vector2(72, 84)))
		messenger_btn = UI.button(Game.session.rally_label())
		messenger_btn.custom_minimum_size = Vector2(480, 72)
		messenger_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		messenger_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var button: Dictionary = Game.session.messenger_button(Game.battle_index)
		messenger_btn.disabled = not bool(button.get("enabled", false))
		messenger_btn.pressed.connect(_send)
		mrow.add_child(messenger_btn)

	var overlay := PanelContainer.new()
	var ostyle := StyleBoxFlat.new()
	ostyle.bg_color = Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.94)
	ostyle.border_color = Color(0.55, 0.42, 0.22)
	ostyle.set_border_width_all(2)
	ostyle.set_content_margin_all(8)
	overlay.add_theme_stylebox_override("panel", ostyle)
	overlay.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	overlay.offset_left = 12
	overlay.offset_right = -12
	if replay_hud:
		overlay.offset_top = -148
		overlay.offset_bottom = -96
	else:
		overlay.offset_top = -64
		overlay.offset_bottom = -12
	add_child(overlay)
	stats = UI.label_line("", 14)
	overlay.add_child(stats)

	if replay_hud:
		_build_replay_bar()


func field_top() -> float:
	return Formations.play_field_top(live_hud)


func field_bottom() -> float:
	var h := get_viewport().get_visible_rect().size.y
	return Formations.play_field_bottom(h, replay_hud)


func _build_replay_bar() -> void:
	var plate := PanelContainer.new()
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = Color(ART["panel"].r, ART["panel"].g, ART["panel"].b, 0.94)
	pstyle.border_color = Color(0.55, 0.42, 0.22)
	pstyle.set_border_width_all(2)
	pstyle.set_content_margin_all(6)
	plate.add_theme_stylebox_override("panel", pstyle)
	plate.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	plate.offset_left = 12
	plate.offset_right = -12
	plate.offset_top = -88
	plate.offset_bottom = -12
	add_child(plate)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	plate.add_child(bar)
	var back := UI.button("Archive")
	back.custom_minimum_size = Vector2(110, 44)
	back.pressed.connect(func(): Game.goto("archive"))
	bar.add_child(back)
	var play := UI.button("Play")
	play.name = "ReplayPlay"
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
	slider.focus_mode = Control.FOCUS_ALL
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
	if continue_btn == null:
		continue_btn = UI.button("Continue" if not replay_hud else "Back to Archive")
		continue_btn.custom_minimum_size = Vector2(220, 48)
		continue_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		continue_btn.offset_left = -248
		continue_btn.offset_right = -20
		continue_btn.offset_top = 86
		continue_btn.offset_bottom = 134
		continue_btn.pressed.connect(_leave_battle)
		add_child(continue_btn)
	continue_btn.visible = true
	UI.grab(continue_btn)


func _leave_battle() -> void:
	if replay_hud:
		Game.goto("archive")
	else:
		Game.goto("campaign")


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


func anim_state(unit: String, side: String, tick: Dictionary) -> String:
	if _side_routed(side, tick):
		return "rout"
	var events: Array = tick.get("events", [])
	var saw_charge := false
	var saw_fire := false
	var saw_advance := false
	for ev in events:
		if not (ev is Dictionary):
			continue
		var kind := str(ev.get("type", ev.get("event", "")))
		var ev_side := str(ev.get("side", ""))
		if ev_side != "" and ev_side != side:
			continue
		if kind == "charge" or kind == "melee":
			saw_charge = true
		elif kind == "volley" or kind == "cannon" or kind == "canister":
			saw_fire = true
		elif kind == "advance":
			saw_advance = true
	var art_id: String = Game.art.unit_art_id(unit)
	if saw_charge:
		if art_id == "cavalry":
			return "charge"
		return "fire"
	if saw_fire:
		if art_id == "cavalry":
			return "charge"
		return "fire"
	if saw_advance:
		return "advance"
	return "idle"


func _side_routed(side: String, tick: Dictionary) -> bool:
	for ev in tick.get("events", []):
		if ev is Dictionary and str(ev.get("type", "")) == "rout" and str(ev.get("side", side)) == side:
			return true
	var state: Dictionary = tick.get("state", {}).get(side, {})
	return bool(state.get("routed", false))


func engage_gap(w: float) -> float:
	var ticks: Array = log.get("ticks", [])
	if ticks.is_empty():
		return w * 0.42
	var cur: Dictionary = ticks[tick_i]
	var dist := float(cur.get("distance", 0))
	var far := dist
	for tick in ticks:
		far = maxf(far, float((tick as Dictionary).get("distance", 0)))
	var prev := dist
	if tick_i > 0:
		prev = float((ticks[tick_i - 1] as Dictionary).get("distance", dist))
	var blend := 0.0
	if playing and not ended:
		blend = clampf(acc / 0.45, 0.0, 1.0)
	var shown := lerpf(prev, dist, blend)
	var margin := 220.0
	var full_gap := w - 2.0 * margin
	if full_gap < 0.0:
		full_gap = 0.0
	var min_gap := 260.0
	if min_gap > full_gap:
		min_gap = full_gap
	var gap := min_gap
	if far > 0.0:
		gap = min_gap + (shown / far) * (full_gap - min_gap)
	return gap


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

	func _draw_side(side: String, reds: bool, w: float, h: float, tick: Dictionary) -> void:
		var row: Array = viewer.slots.get(side, [])
		var n: int = row.size()
		if n == 0:
			return
		var top: float = viewer.field_top()
		var bottom: float = viewer.field_bottom()
		var state: Dictionary = tick.get("state", {}).get(side, {})
		var routed: bool = viewer._side_routed(side, tick)
		var gap: float = viewer.engage_gap(w)
		var front_x := (w - gap) * 0.5
		var rear_x := front_x - 118.0
		if reds:
			front_x = (w + gap) * 0.5
			rear_x = front_x + 118.0
		if routed:
			if reds:
				front_x = w - 210.0
				rear_x = w - 92.0
			else:
				front_x = 210.0
				rear_x = 92.0
		var fid: String = Formations.formation_id(viewer.log, side)
		var seed: int = Formations.battle_seed(viewer.log, viewer.entry)
		var laid: Dictionary = Formations.layout(row, fid, reds, front_x, rear_x, top, bottom, routed, seed)
		var flag_rel := "map/map_flag_reds_00.png" if reds else "map/map_flag_blues_00.png"
		var flag_tex: Texture2D = Game.art.tex_for_side(flag_rel, reds)
		if flag_tex != null:
			var fsz: Vector2 = Game.art.size_of(flag_rel)
			var fw := fsz.x * 0.28
			var fh := fsz.y * 0.28
			var banner: Vector2 = laid.get("banner", Vector2(rear_x, (top + bottom) * 0.5))
			draw_texture_rect(flag_tex, Rect2(banner.x - fw * 0.5, banner.y - fh - 8.0, fw, fh), false)
		var sprite_h := 78.0
		for point in laid.get("points", []):
			var item: Dictionary = point
			var i := int(item.get("index", 0))
			if i < 0 or i >= n:
				continue
			var slot: Dictionary = row[i]
			var frac: float = viewer.slot_frac(side, slot, state)
			if frac <= 0.0:
				continue
			var pos: Vector2 = item.get("pos", Vector2.ZERO)
			var x := pos.x
			var y := pos.y
			var unit := str(slot.get("unit", "infantry"))
			var anim: String = viewer.anim_state(unit, side, tick)
			var frames: int = Game.art.unit_frame_count(unit, anim)
			if frames <= 0:
				frames = 1
			var frame := 1 + (int(viewer.tick_i + viewer.anim_t * 6.0) % frames)
			var rel: String = Game.art.unit_frame_path(unit, anim, frame)
			var tex: Texture2D = Game.art.tex_for_side(rel, reds)
			if tex != null:
				var canvas: Vector2 = Game.art.size_of(rel)
				var fit := 0.34
				if canvas.y > 0.0:
					fit = minf(sprite_h / canvas.y, 0.36)
				var dw := canvas.x * fit
				var dh := canvas.y * fit
				var modulate := Color(1, 1, 1, 0.45 + 0.55 * frac)
				draw_texture_rect(tex, Rect2(x - dw * 0.5, y - dh, dw, dh), false, modulate)
			var label := "%d" % int(round(frac * 100.0))
			var lx := x - 28.0 if not reds else x + 10.0
			draw_string(ThemeDB.fallback_font, Vector2(lx, y + 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, 40, 12, ART["ink"])
