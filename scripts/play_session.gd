extends RefCounted
## One barracks: starters, training clicks, breeding, and a versioned save.
## The file is the document below. Saving it twice yields the same bytes.

const HashUtil = preload("res://scripts/hash_util.gd")
const Records = preload("res://scripts/records.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const AccountDay = preload("res://scripts/account_day.gd")
const Resolver = preload("res://scripts/battle_resolver.gd")
const Board = preload("res://scripts/campaign_board.gd")
const Civil = preload("res://scripts/civil_time.gd")

var data
var breeding
var officers
var clock
var day: Dictionary = {}
var barracks: Dictionary = {}
var armies: Dictionary = {}
var scope_id := ""
var house := ""
var last_skirmish: Dictionary = {}
var assignments
var archive: Array = []
var heraldry: Dictionary = {}


func _init(balance, breed, offs) -> void:
	data = balance
	breeding = breed
	officers = offs
	clock = GameClock.new()
	day = AccountDay.empty(0)
	barracks = breeding.empty_barracks()
	assignments = Board.new(data)


func new_game(scope: String, house_name: String) -> void:
	scope_id = scope
	house = house_name
	clock = GameClock.new()
	clock.set_offline(0)
	day = AccountDay.empty(clock.day_index())
	barracks = breeding.empty_barracks()
	assignments = Board.new(data)
	heraldry = default_heraldry(house_name)
	archive = []
	armies = {}
	last_skirmish = {}
	var made: Dictionary = breeding.starter_roster(scope, house_name)
	for who in made["officers"]:
		var admitted: Dictionary = breeding.admit(barracks, who)
		barracks = admitted["barracks"]


func default_heraldry(house_name: String) -> Dictionary:
	return {
		"house": house_name,
		"primary": "navy",
		"secondary": "gold",
		"pattern": "per_pale",
		"emblem": "lion",
	}


func document() -> Dictionary:
	return _canon({
		"v": Records.SAVE_VERSION,
		"scope_id": scope_id,
		"house": house,
		"clock": clock.to_record(),
		"day": day.duplicate(true),
		"barracks": barracks.duplicate(true),
		"armies": armies.duplicate(true),
		"assignments": assignments.export_state(),
		"archive": archive.duplicate(true),
		"heraldry": heraldry.duplicate(true),
	})


func text() -> String:
	return HashUtil.json_text(document())


func read_text(body: String) -> bool:
	var parsed = JSON.parse_string(body)
	if not (parsed is Dictionary):
		return false
	return apply_document(parsed)


func apply_document(doc: Dictionary) -> bool:
	if int(doc.get("v", 0)) != Records.SAVE_VERSION:
		return false
	var next := GameClock.new()
	if not next.load_record(doc.get("clock", {})):
		return false
	if not (doc.get("day") is Dictionary) or not (doc.get("barracks") is Dictionary):
		return false
	clock = next
	day = _canon((doc["day"] as Dictionary).duplicate(true))
	barracks = _canon((doc["barracks"] as Dictionary).duplicate(true))
	armies = {}
	if doc.get("armies") is Dictionary:
		armies = _canon((doc["armies"] as Dictionary).duplicate(true))
	scope_id = str(doc.get("scope_id", ""))
	house = str(doc.get("house", ""))
	assignments = Board.new(data)
	if doc.get("assignments") is Dictionary:
		assignments.import_state(_canon((doc["assignments"] as Dictionary).duplicate(true)))
	archive = []
	if doc.get("archive") is Array:
		archive = _canon((doc["archive"] as Array).duplicate(true))
	heraldry = default_heraldry(house)
	if doc.get("heraldry") is Dictionary:
		var incoming: Dictionary = _canon((doc["heraldry"] as Dictionary).duplicate(true))
		for key in incoming.keys():
			heraldry[key] = incoming[key]
		if str(heraldry.get("house", "")) != "":
			house = str(heraldry["house"])
	return true


func living_ids() -> Array:
	var ids: Array = barracks.get("living", {}).keys()
	ids.sort()
	return ids


func ghost_ids() -> Array:
	var ids: Array = barracks.get("ghosts", {}).keys()
	ids.sort()
	return ids


func living(oid: String) -> Dictionary:
	return (barracks["living"] as Dictionary).get(oid, {})


func roster_cap() -> int:
	return int(data.parsed["breeding"]["roster"]["cap"])


func living_count() -> int:
	return (barracks["living"] as Dictionary).size()


func train(oid: String, skill_id: String) -> Dictionary:
	var who: Dictionary = living(oid)
	if who.is_empty():
		return {"ok": false, "reason": "not_living"}
	var step: Dictionary = officers.train_click(who, skill_id, day)
	if bool(step.get("ok", false)):
		barracks["living"][oid] = step["officer"]
		day = step["day"]
	return step


func preview_pair(left_id: String, right_id: String) -> Dictionary:
	return breeding.preview(living(left_id), living(right_id), breeding.pedigree(barracks))


func display_name(officer: Dictionary) -> String:
	var names: Array = data.parsed["narration"]["given_names"]
	if names.is_empty():
		return str(officer.get("house", ""))
	var idx := HashUtil.fnv32(str(officer.get("id", ""))) % names.size()
	return str(names[idx])


func show_whole(value: float) -> String:
	return str(officers.round_half(value))


func show_hundredth(value: float) -> String:
	var scale := int("100")
	var whole: int = officers.round_half(value * float(scale))
	var ip := int(float(whole) / float(scale))
	var frac: int = whole - ip * scale
	if frac < 0:
		frac = -frac
	var digits := str(frac)
	if digits.length() < "ab".length():
		digits = "0" + digits
	return "%d.%s" % [ip, digits]


func show_tenth(value: float) -> String:
	var scale := int("10")
	var whole: int = officers.round_half(value * float(scale))
	var ip := int(float(whole) / float(scale))
	var frac: int = whole - ip * scale
	if frac < 0:
		frac = -frac
	return "%d.%d" % [ip, frac]


func known_carrier_lines(oid: String) -> Array:
	var lines: Array = []
	for line in carrier_lines(oid):
		var text := str(line)
		var mark := text.find(":")
		var body := text
		if mark >= 0:
			body = text.substr(mark + 1).strip_edges()
		if body.begins_with("carries "):
			lines.append(text)
	return lines


func use_clock(iso: String) -> void:
	if not Civil.is_iso(iso):
		print("CLOCK_REJECTED ", iso)
		return
	var unix := Civil.unix_from_iso(iso)
	clock.set_synced(unix, unix)
	var idx: int = clock.day_index()
	if int(day.get("day", idx)) != idx:
		day = AccountDay.empty(idx)
		assignments = Board.new(data)


func open_assignments() -> Dictionary:
	var ranks: Array = []
	for oid in living_ids():
		var rank := str(living(str(oid)).get("rank_id", ""))
		if rank != "" and not ranks.has(rank):
			ranks.append(rank)
	return assignments.open(scope_id, clock.day_index(), ranks)


func take_assignment(oid: String, option_id: String) -> Dictionary:
	var cap := int(data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	if int(day.get("ranked", 0)) >= cap:
		return {"ok": false, "reason": "account_cap", "ranked": int(day.get("ranked", 0))}
	var step: Dictionary = assignments.pick(living(oid), option_id)
	if not bool(step.get("ok", false)):
		return step
	var option: Dictionary = step.get("option", {})
	var fought: Dictionary = _fight_ranked(oid, option)
	var ranked: Dictionary = officers.try_ranked(living(oid), fought["result"], int(fought["seed"]), day)
	if not bool(ranked.get("ok", false)):
		return ranked
	barracks["living"][oid] = ranked["officer"]
	day = ranked["day"]
	archive.append({
		"option_id": option_id,
		"officer_id": oid,
		"location_name": str(option.get("location_name", "")),
		"viewing": "first",
		"sent": false,
		"live_tick": null,
		"terrain": str(option.get("terrain", "")),
		"seed": int(fought["seed"]),
		"army_a": fought["army_a"],
		"army_b": fought["army_b"],
		"winner": str(fought["result"].get("winner", "")),
		"reason": str(fought["result"].get("reason", "")),
		"ticks": int(fought["result"].get("ticks", 0)),
		"log": fought.get("log", {}),
		"day": int(day.get("day", clock.day_index())),
	})
	return {
		"ok": true,
		"reason": "",
		"option": option,
		"ranked": int(day["ranked"]),
		"remaining": cap - int(day["ranked"]),
		"archive_index": archive.size() - 1,
	}


func remaining_ranked() -> int:
	var cap := int(data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	return cap - int(day.get("ranked", 0))


func label_terrain(id: String) -> String:
	var table: Dictionary = data.parsed["terrain"]["terrain"]
	if table.has(id) and table[id] is Dictionary:
		return str(table[id].get("name", id))
	return id


func label_attr(id: String) -> String:
	var short: Dictionary = data.parsed["attributes"]["innate"]["short"]
	return str(short.get(id, id))


func rally_label() -> String:
	var lines: Array = data.parsed["narration"]["templates"]["rally_ui_label"]
	if lines.is_empty():
		return ""
	return str(lines[0])


func messenger_button(index: int) -> Dictionary:
	if index < 0 or index >= archive.size():
		return {"visible": false, "enabled": false, "label": rally_label()}
	var entry: Dictionary = archive[index]
	var visible: bool = Records.live_messenger_input(str(entry.get("viewing", "")))
	var sent: bool = bool(entry.get("sent", false))
	return {"visible": visible, "enabled": visible and not sent, "label": rally_label()}


func send_messenger(index: int, tick: int) -> Dictionary:
	var button: Dictionary = messenger_button(index)
	if not bool(button.get("enabled", false)):
		return {"ok": false, "button": button}
	var entry: Dictionary = archive[index]
	var army_a: Dictionary = (entry["army_a"] as Dictionary).duplicate(true)
	var action := str(data.parsed["messenger"]["standing_order"]["ui_default_for_new_players"]["action"])
	army_a["messenger"] = {"live_send_tick": tick, "live_action": action}
	var fought: Dictionary = Resolver.new(data).resolve_battle(army_a, entry["army_b"], str(entry["terrain"]), int(entry["seed"]), null, true)
	entry["sent"] = true
	entry["live_tick"] = tick
	entry["army_a"] = army_a
	entry["winner"] = str(fought["result"].get("winner", ""))
	entry["reason"] = str(fought["result"].get("reason", ""))
	entry["ticks"] = int(fought["result"].get("ticks", 0))
	entry["log"] = fought.get("log", {})
	archive[index] = entry
	return {"ok": true, "button": messenger_button(index), "sent_in_log": _log_has_messenger(fought.get("log", {}))}


func finish_watch(index: int) -> void:
	if index < 0 or index >= archive.size():
		return
	var entry: Dictionary = archive[index]
	entry["viewing"] = "rewatch"
	archive[index] = entry


func _log_has_messenger(log: Dictionary) -> bool:
	for tick in log.get("ticks", []):
		for ev in (tick as Dictionary).get("events", []):
			if str((ev as Dictionary).get("type", "")) == "messenger_sent":
				return true
	return false


func _fight_ranked(oid: String, option: Dictionary) -> Dictionary:
	var who: Dictionary = living(oid)
	var budget := int(option.get("point_budget", rank_budget(oid)))
	var units: Dictionary = suggest_army(oid)
	var stance := str(data.stance_ids[0])
	if armies.has(oid):
		var mine: Dictionary = army_for(oid)
		if _army_fits(oid, mine.get("units", {})):
			units = mine.get("units", units)
			stance = str(mine.get("stance", stance))
	var player: Dictionary = who.duplicate(true)
	player["name"] = display_name(who)
	var rng := RandomNumberGenerator.new()
	rng.seed = HashUtil.fnv32("%s|%s" % [scope_id, str(option.get("option_id", oid))])
	var foe: Dictionary = _offset_officer(player, rng)
	var names: Array = data.parsed["battle"]["ai_general"]["composition_archetypes"].keys()
	names.sort()
	var arch := str(names[rng.randi_range(0, names.size() - 1)])
	var foe_units: Dictionary = data.archetype_companies(arch, budget, false)
	var foe_stance := str(data.stance_ids[rng.randi_range(0, data.stance_ids.size() - 1)])
	var msg: Dictionary = (data.parsed["battle"]["ai_general"]["messenger"] as Dictionary).duplicate(true)
	var seed := HashUtil.hash32(0, str(option.get("option_id", oid)), clock.day_index())
	var terrain := str(option.get("terrain", data.terrain_ids[0]))
	var army_a: Dictionary = _battle_army(player, units, stance, "Blues", {}, null)
	var army_b: Dictionary = _battle_army(foe, foe_units, foe_stance, "Reds", _reserve(foe_units, budget), msg)
	var fought: Dictionary = Resolver.new(data).resolve_battle(army_a, army_b, terrain, seed, null, true)
	fought["result"]["side"] = "A"
	return {"result": fought["result"], "seed": seed, "army_a": army_a, "army_b": army_b, "log": fought.get("log", {})}


func rank_budget(oid: String) -> int:
	var rank := str(living(oid).get("rank_id", ""))
	return int(data.rank_budget.get(rank, 0))


func army_for(oid: String) -> Dictionary:
	if armies.has(oid) and armies[oid] is Dictionary:
		return (armies[oid] as Dictionary).duplicate(true)
	return {"units": {"infantry": 0, "cavalry": 0, "cannon": 0}, "stance": str(data.stance_ids[0])}


func set_army(oid: String, units: Dictionary, stance: String) -> bool:
	if not data.stance_index.has(stance):
		return false
	if not _army_fits(oid, units):
		return false
	armies[oid] = {"units": units.duplicate(true), "stance": stance}
	return true


func suggest_army(oid: String) -> Dictionary:
	var budget := rank_budget(oid)
	var units := {"infantry": 0, "cavalry": 0, "cannon": 0}
	var cannon_cost := int(data.cost[data.cannon_i])
	var cav_cost := int(data.cost[data.cavalry_i])
	var inf_cost := int(data.cost[data.infantry_i])
	var left := budget
	if left >= cannon_cost:
		units["cannon"] = 1
		left -= cannon_cost
	if left >= cav_cost:
		units["cavalry"] = 1
		left -= cav_cost
	units["infantry"] = int(float(left) / float(inf_cost))
	return units


func skirmish(oid: String) -> Dictionary:
	var who: Dictionary = living(oid)
	if who.is_empty():
		return {"ok": false, "reason": "not_living"}
	var army: Dictionary = army_for(oid)
	if not _army_fits(oid, army.get("units", {})):
		return {"ok": false, "reason": "illegal_army"}
	var before: String = officers.to_json(who)
	var day_before := HashUtil.json_text(day)
	var budget := rank_budget(oid)
	var rng := RandomNumberGenerator.new()
	rng.seed = HashUtil.fnv32("%s|%s" % [scope_id, oid])
	var terrain := "open_field"
	if data.terrain_ids.find(terrain) < 0:
		terrain = str(data.terrain_ids[0])
	var player := who.duplicate(true)
	player["name"] = display_name(who)
	var foe := _offset_officer(player, rng)
	var names: Array = data.parsed["battle"]["ai_general"]["composition_archetypes"].keys()
	names.sort()
	var arch := str(names[rng.randi_range(0, names.size() - 1)])
	var foe_units: Dictionary = data.archetype_companies(arch, budget, false)
	var stance := str(army.get("stance", data.stance_ids[0]))
	var foe_stance := str(data.stance_ids[rng.randi_range(0, data.stance_ids.size() - 1)])
	var msg: Dictionary = (data.parsed["battle"]["ai_general"]["messenger"] as Dictionary).duplicate(true)
	var seed := HashUtil.hash32(0, oid, int(day.get("day", 0)))
	var fought: Dictionary = Resolver.new(data).resolve_battle(
		_battle_army(player, army.get("units", {}), stance, "Blues", {}, null),
		_battle_army(foe, foe_units, foe_stance, "Reds", _reserve(foe_units, budget), msg),
		terrain,
		seed,
		null,
		true
	)
	fought["result"]["side"] = "A"
	var step: Dictionary = officers.apply_battle(who, fought["result"], seed, day, _skirmish_mode())
	var same_officer: bool = officers.to_json(step["officer"]) == before
	var same_day := HashUtil.json_text(step["day"]) == day_before
	last_skirmish = {
		"ok": same_officer and same_day,
		"winner": str(fought["result"].get("winner", "")),
		"reason": str(fought["result"].get("reason", "")),
		"ticks": int(fought["result"].get("ticks", 0)),
		"name": display_name(who),
		"unchanged": same_officer and same_day,
	}
	return last_skirmish


func _army_fits(oid: String, units: Dictionary) -> bool:
	for id in data.unit_ids:
		if int(units.get(id, 0)) < 0:
			return false
	var spent: int = data.army_points(units)
	var budget := rank_budget(oid)
	return spent > 0 and spent <= budget and data.budget_allowed(budget, false)


func _skirmish_mode() -> String:
	var modes: Array = data.parsed["economy"]["unlimited_no_progress_modes"]["modes"]
	for mode in modes:
		if str(mode).find("skirmish") >= 0:
			return str(mode)
	return ""


func _battle_army(officer: Dictionary, units: Dictionary, stance: String, side_name: String, reserve: Dictionary, messenger) -> Dictionary:
	return Records.army({
		"stance": stance,
		"side_name": side_name,
		"units": units,
		"reserve": reserve,
		"officer": officer,
		"messenger": messenger,
	})


func _reserve(units: Dictionary, budget: int) -> Dictionary:
	var frac := float(data.parsed["battle"]["ai_general"]["reserve_fraction"])
	var left := int(frac * float(budget))
	var held := {"infantry": 0, "cavalry": 0, "cannon": 0}
	var order: Array = [
		data.unit_ids[data.infantry_i],
		data.unit_ids[data.cavalry_i],
		data.unit_ids[data.cannon_i],
	]
	var infantry := str(order[0])
	for uid in order:
		var id := str(uid)
		var idx: int = data.unit_ids.find(id)
		var cost := int(data.cost[idx])
		var keep := 0
		if id == infantry:
			keep = 1
		while left >= cost and int(held.get(id, 0)) < int(units.get(id, 0)) - keep:
			held[id] = int(held[id]) + 1
			left -= cost
	return held


func _offset_officer(base: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var spec: Dictionary = data.parsed["ranks"]["rules"]["opponent"]["officer_offset"]
	var offset: int = rng.randi_range(int(spec["min"]), int(spec["max"]))
	var c: Dictionary = base.duplicate(true)
	c["id"] = "%s-foe" % str(base.get("id", ""))
	c["name"] = display_name(c)
	for id in data.innate_ids:
		c["attrs"][id] = _clamp_stat(float(c["attrs"][id]) + float(offset))
	for id in data.skill_ids:
		c["skills"][id] = _clamp_stat(float(c["skills"][id]) + float(offset))
	c["wisdom"] = _clamp_stat(float(c["wisdom"]) + float(offset))
	for id in data.hidden_ids:
		c["hidden"][id] = rng.randi_range(int(data.parsed["attributes"]["hidden"]["min"]), int(data.parsed["attributes"]["hidden"]["max"]))
	return c


func _clamp_stat(value: float) -> float:
	var lo := float(data.parsed["attributes"]["innate"]["min"])
	var hi := float(data.parsed["attributes"]["innate"]["hard_cap"])
	if value < lo:
		return lo
	if value > hi:
		return hi
	return value


func carrier_lines(oid: String) -> Array:
	var who: Dictionary = living(oid)
	if who.is_empty():
		who = (barracks["ghosts"] as Dictionary).get(oid, {})
	var lines: Array = []
	if who.is_empty():
		return lines
	var ped: Dictionary = breeding.pedigree(barracks)
	for slot in breeding.slots():
		var text := str(breeding.carrier_text(who, ped, str(slot)))
		if text != "":
			lines.append("%s: %s" % [str(slot), text])
	return lines


func breed_pair(left_id: String, right_id: String) -> Dictionary:
	var child_id := "%s-child-%d" % [scope_id, living_count()]
	var seed := HashUtil.hash32(0, scope_id, living_count())
	var step: Dictionary = breeding.try_breed(living(left_id), living(right_id), seed, day, barracks, child_id, "a")
	if bool(step.get("ok", false)):
		barracks = step["barracks"]
		day = step["day"]
	return step


func release_officer(oid: String) -> Dictionary:
	var step: Dictionary = breeding.release(barracks, oid)
	if bool(step.get("ok", false)):
		barracks = step["barracks"]
	return step


func _canon(node):
	if node is bool or node == null:
		return node
	if node is int:
		return node
	if node is float:
		var whole := int(node)
		if float(whole) == node:
			return whole
		var snapped = JSON.parse_string(JSON.stringify(node))
		if snapped is float:
			return snapped
		return node
	if node is Dictionary:
		var out := {}
		for key in node.keys():
			out[key] = _canon(node[key])
		return out
	if node is Array:
		var out: Array = []
		for item in node:
			out.append(_canon(item))
		return out
	return node


func army_slots(units: Dictionary) -> Array:
	var slots: Array = []
	var within := {}
	for id in data.unit_ids:
		within[id] = 0
		var count := int(units.get(id, 0))
		for _i in count:
			slots.append({
				"index": slots.size(),
				"unit": id,
				"type_index": int(within[id]),
			})
			within[id] = int(within[id]) + 1
	return slots


func ensure_battle_log(index: int) -> Dictionary:
	if index < 0 or index >= archive.size():
		return {}
	var entry: Dictionary = archive[index]
	if entry.get("log") is Dictionary and (entry["log"] as Dictionary).has("ticks"):
		return entry["log"]
	if not (entry.get("army_a") is Dictionary) or not (entry.get("army_b") is Dictionary):
		return {}
	var fought: Dictionary = Resolver.new(data).resolve_battle(entry["army_a"], entry["army_b"], str(entry.get("terrain", "")), int(entry.get("seed", 0)), null, true)
	entry["log"] = fought.get("log", {})
	archive[index] = entry
	return entry["log"]


func set_heraldry(fields: Dictionary) -> void:
	for key in fields.keys():
		heraldry[key] = fields[key]
	if str(heraldry.get("house", "")) != "":
		house = str(heraldry["house"])


func advance_day() -> void:
	var unix: int = clock.authoritative_unix()
	var span := 86400
	clock.set_offline(unix + span)
	var idx: int = clock.day_index()
	day = AccountDay.empty(idx)
	assignments = Board.new(data)


func sync_system_clock() -> void:
	var unix := int(Time.get_unix_time_from_system())
	clock.set_offline(unix)
	var idx: int = clock.day_index()
	if int(day.get("day", idx)) != idx:
		day = AccountDay.empty(idx)
		assignments = Board.new(data)


func pad_living(target: int) -> int:
	var source := ""
	if not living_ids().is_empty():
		source = str(living_ids()[0])
	var added := 0
	while living_count() < target and living_count() < roster_cap() and source != "":
		var copy: Dictionary = living(source).duplicate(true)
		var n := 0
		var fresh := "%s-pad-%d" % [scope_id, n]
		while (barracks["living"] as Dictionary).has(fresh) or (barracks["ghosts"] as Dictionary).has(fresh):
			n += 1
			fresh = "%s-pad-%d" % [scope_id, n]
		copy["id"] = fresh
		copy["name"] = str(copy["id"])
		var admitted: Dictionary = breeding.admit(barracks, copy)
		if not bool(admitted.get("ok", false)):
			break
		barracks = admitted["barracks"]
		added += 1
	return added
