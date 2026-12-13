extends RefCounted
## Daily assignment board. The seed is hash32 of the label in campaign.json,
## and the draws use the same PCG32 as a battle. A built board stays frozen
## until the next UTC day.

const HashUtil = preload("res://scripts/hash_util.gd")

var _d
var day := -1
var snapshot: Array = []
var board: Dictionary = {}
var taken := {}
var by_officer := {}
var map_flags := {}
var narration: Array = []
var contributions: Array = []


func _init(data) -> void:
	_d = data


func export_state() -> Dictionary:
	return {
		"day": day,
		"snapshot": snapshot.duplicate(),
		"board": board.duplicate(true),
		"taken": taken.duplicate(true),
		"by_officer": by_officer.duplicate(true),
		"map_flags": map_flags.duplicate(true),
		"narration": narration.duplicate(),
		"contributions": contributions.duplicate(true),
	}


func import_state(state: Dictionary) -> void:
	day = int(state.get("day", -1))
	snapshot = state.get("snapshot", []).duplicate()
	board = {}
	if state.get("board") is Dictionary:
		board = (state["board"] as Dictionary).duplicate(true)
	taken = {}
	if state.get("taken") is Dictionary:
		taken = (state["taken"] as Dictionary).duplicate(true)
	by_officer = {}
	if state.get("by_officer") is Dictionary:
		by_officer = (state["by_officer"] as Dictionary).duplicate(true)
	map_flags = {}
	if state.get("map_flags") is Dictionary:
		map_flags = (state["map_flags"] as Dictionary).duplicate(true)
	narration = []
	if state.get("narration") is Array:
		narration = (state["narration"] as Array).duplicate()
	contributions = []
	if state.get("contributions") is Array:
		contributions = (state["contributions"] as Array).duplicate(true)


func open(scope_id: String, day_index: int, rank_ids: Array) -> Dictionary:
	if day == day_index and not board.is_empty():
		return board.duplicate(true)
	day = day_index
	snapshot = rank_ids.duplicate()
	taken = {}
	by_officer = {}
	board = generate(_d, scope_id, day_index, rank_ids)
	return board.duplicate(true)


func pick(officer: Dictionary, option_id: String) -> Dictionary:
	var kept: Dictionary = board.duplicate(true)
	if board.is_empty():
		return {"ok": false, "reason": "no_board", "board": kept}
	var option := _option(option_id)
	if option.is_empty():
		return {"ok": false, "reason": "unknown_option", "board": kept}
	if str(option.get("status", "")) != "open" or taken.has(option_id):
		return {"ok": false, "reason": "already_taken", "board": kept}
	var rank := str(officer.get("rank_id", ""))
	var allowed: Array = option.get("eligible_ranks", [])
	if not allowed.has(rank):
		return {"ok": false, "reason": "rank", "board": kept}
	var oid := str(officer.get("id", ""))
	var mine := int(by_officer.get(oid, 0))
	var officer_cap := int(_d.parsed["campaign"]["picking"]["max_assignments_per_officer_per_day"])
	if mine >= officer_cap:
		return {"ok": false, "reason": "officer_cap", "board": kept}
	var account_cap := int(_d.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	if taken.size() >= account_cap:
		return {"ok": false, "reason": "account_cap", "board": kept}
	taken[option_id] = oid
	by_officer[oid] = mine + 1
	for i in (board["options"] as Array).size():
		var row: Dictionary = board["options"][i]
		if str(row.get("option_id", "")) == option_id:
			row["status"] = "taken"
	return {"ok": true, "reason": "", "board": board.duplicate(true), "option": option}


func record_outcome(officer: Dictionary, option: Dictionary, battle: Dictionary) -> Dictionary:
	var player := _player_side()
	var enemy := _enemy_side()
	var winner := str(battle.get("winner", ""))
	var won := winner == "B" or winner == "win" or str(battle.get("outcome", "")) == "win"
	var flag := enemy
	var kind := "location_lost"
	if won:
		flag = player
		kind = "location_won"
	var loc := str(option.get("location_id", ""))
	map_flags[loc] = flag
	var line := _narrate(kind, option)
	narration.append(line)
	var entry := {
		"war_id": null,
		"day_index": day,
		"option_id": str(option.get("option_id", "")),
		"location_id": loc,
		"side": player,
		"officer_id": str(officer.get("id", "")),
		"rank": str(officer.get("rank_id", "")),
		"result": winner,
		"reason": str(battle.get("reason", "")),
		"ticks": int(battle.get("ticks", 0)),
		"final_strengths": battle.get("final", {}),
	}
	contributions.append(entry)
	return {"map_flag": flag, "narration": line, "contribution": entry}


static func generate(data, scope_id: String, day_index: int, rank_ids: Array) -> Dictionary:
	var camp: Dictionary = data.parsed["campaign"]
	var rules: Dictionary = camp["board"]
	var seed := _seed(camp, scope_id, day_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var orders := _orders(data)
	var owned: Array = []
	for id in rank_ids:
		var order := int(orders.get(str(id), 0))
		if order > 0 and not owned.has(order):
			owned.append(order)
	owned.sort()
	var needed: Array = _required(owned)
	var slots := int(rules["options_per_day"])
	var scenario_n := 0
	var scenario_ids: Array = []
	if _scenario_eligible(data, owned, orders):
		var drawn := int(_wpick(rng, rules["scenario_count_weights"]))
		var room := slots - needed.size()
		var forts := _forts(camp["locations"]).size()
		var cap := int(rules["variety"]["max_scenarios"])
		scenario_n = drawn
		if scenario_n > room:
			scenario_n = room
		if scenario_n > forts:
			scenario_n = forts
		if scenario_n > cap:
			scenario_n = cap
		if scenario_n < 0:
			scenario_n = 0
		if scenario_n == "ab".length():
			for sid in data.parsed["scenarios"]["scenarios"].keys():
				scenario_ids.append(str(sid))
		elif scenario_n == 1:
			scenario_ids.append(_wpick(rng, rules["scenario_type_weights"]))
	var fill: Array = needed.duplicate()
	var extra := slots - needed.size() - scenario_n
	if extra < 0:
		extra = 0
	for _i in extra:
		fill.append(int(owned[rng.randi_range(0, owned.size() - 1)]))
	var used := {}
	var opts: Array = []
	var forts: Array = _forts(camp["locations"])
	for sid in scenario_ids:
		var loc: Dictionary = _take(rng, forts, used)
		opts.append(_scenario_option(data, str(sid), loc, opts.size()))
	var places: Array = camp["locations"]
	for order in fill:
		var loc: Dictionary = _take(rng, places, used)
		opts.append(_standard_option(data, orders, int(order), loc, opts.size()))
	opts = _vary(rng, opts, places, used, int(rules["variety"]["min_distinct_terrains"]))
	opts = _order_options(opts)
	var briefs: Dictionary = data.parsed["narration"]["templates"]
	var general := str(camp["war_general"]["name"])
	var side := _side_id(camp, true)
	for slot in opts.size():
		var row: Dictionary = opts[slot]
		row["option_id"] = "%d-%d" % [day_index, slot]
		row["side"] = side
		row["status"] = "open"
		row["brief"] = _brief(briefs, general, row, seed, slot)
		row.erase("_order")
		row.erase("_i")
		row.erase("_scenario")
	return {"seed": seed, "war_id": null, "day_index": day_index, "snapshot": rank_ids.duplicate(), "options": opts}


static func eligible(option: Dictionary, rank_id: String) -> bool:
	var allowed: Array = option.get("eligible_ranks", [])
	return allowed.has(rank_id)


func _option(option_id: String) -> Dictionary:
	for row in board.get("options", []):
		if str(row.get("option_id", "")) == option_id:
			return (row as Dictionary).duplicate(true)
	return {}


func _player_side() -> String:
	return _side_id(_d.parsed["campaign"], true)


func _enemy_side() -> String:
	return _side_id(_d.parsed["campaign"], false)


func _narrate(kind: String, option: Dictionary) -> String:
	var templates: Dictionary = _d.parsed["narration"]["templates"]
	var lines: Array = templates[kind]
	var line := str(lines[0])
	return line.replace("{location}", str(option.get("location_name", "")))


static func _seed(camp: Dictionary, scope_id: String, day_index: int) -> int:
	var label := _quoted(str(camp["board"]["seed"]["formula"]))
	return HashUtil.fnv32("%s|%s|%d" % [label, scope_id, day_index])


static func _quoted(text: String) -> String:
	var q := "'"
	var a := text.find(q)
	if a < 0:
		q = "\""
		a = text.find(q)
	var b := text.find(q, a + 1)
	return text.substr(a + 1, b - a - 1)


static func _orders(data) -> Dictionary:
	var out := {}
	for row in data.parsed["ranks"]["ranks"]:
		out[str(row["id"])] = int(row["order"])
	return out


static func _required(owned: Array) -> Array:
	var left: Array = owned.duplicate()
	var req: Array = []
	while not left.is_empty():
		var low := int(left[0])
		for order in left:
			if int(order) < low:
				low = int(order)
		req.append(low)
		left.erase(low)
		left.erase(low + 1)
	return req


static func _scenario_eligible(data, owned: Array, orders: Dictionary) -> bool:
	var open := {}
	for sid in data.parsed["scenarios"]["scenarios"].keys():
		var sc: Dictionary = data.parsed["scenarios"]["scenarios"][sid]
		for rank in sc["open_to_ranks"]:
			open[str(rank)] = true
	for order in owned:
		for rank in open.keys():
			if int(orders.get(str(rank), 0)) == int(order):
				return true
	return false


static func _forts(locations: Array) -> Array:
	var out: Array = []
	for loc in locations:
		if bool((loc as Dictionary)["fort"]):
			out.append(loc)
	return out


static func _wpick(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var keys: Array = weights.keys()
	keys.sort()
	var total := 0.0
	for key in keys:
		total += float(weights[key])
	var roll := rng.randf() * total
	var acc := 0.0
	var last := str(keys[keys.size() - 1])
	for key in keys:
		acc += float(weights[key])
		last = str(key)
		if roll < acc:
			return last
	return last


static func _take(rng: RandomNumberGenerator, locations: Array, used: Dictionary) -> Dictionary:
	var cand: Array = []
	for loc in locations:
		if not used.has(str((loc as Dictionary)["id"])):
			cand.append(loc)
	var pick: Dictionary = cand[rng.randi_range(0, cand.size() - 1)]
	used[str(pick["id"])] = true
	return pick


static func _scenario_option(data, sid: String, loc: Dictionary, index: int) -> Dictionary:
	var sc: Dictionary = data.parsed["scenarios"]["scenarios"][sid]
	var orders := _orders(data)
	var rank := ""
	var best := 0
	for id in orders.keys():
		var order := int(orders[id])
		if rank == "" or order < best:
			rank = str(id)
			best = order
	return {
		"type": "scenario",
		"scenario_id": sid,
		"rank": rank,
		"eligible_ranks": (sc["open_to_ranks"] as Array).duplicate(),
		"location_id": str(loc["id"]),
		"location_name": str(loc["name"]),
		"terrain": str(loc["terrain"]),
		"point_budget": int(sc["defender"]["point_budget"]),
		"wisdom_win_mult": float(sc["rewards"]["wisdom_win_mult"]),
		"_order": best,
		"_i": index,
		"_scenario": true,
	}


static func _standard_option(data, orders: Dictionary, order: int, loc: Dictionary, index: int) -> Dictionary:
	var by_order := {}
	for id in orders.keys():
		by_order[int(orders[id])] = str(id)
	var rank := str(by_order[order])
	var eligible: Array = [rank]
	if by_order.has(order + 1):
		eligible.append(str(by_order[order + 1]))
	var budget := 0
	for row in data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank:
			budget = int(row["point_budget"])
	return {
		"type": "standard",
		"scenario_id": null,
		"rank": rank,
		"eligible_ranks": eligible,
		"location_id": str(loc["id"]),
		"location_name": str(loc["name"]),
		"terrain": str(loc["terrain"]),
		"point_budget": budget,
		"wisdom_win_mult": 1.0,
		"_order": order,
		"_i": index,
		"_scenario": false,
	}


static func _vary(rng: RandomNumberGenerator, opts: Array, locations: Array, used: Dictionary, want: int) -> Array:
	var moved := {}
	var guard := locations.size()
	while _terrains(opts).size() < want and guard > 0:
		guard -= 1
		var present := _terrains(opts)
		var move_at := -1
		for i in opts.size():
			var row: Dictionary = opts[i]
			if bool(row["_scenario"]) or moved.has(i):
				continue
			if i > move_at:
				move_at = i
		if move_at < 0:
			break
		var cand: Array = []
		for loc in locations:
			var id := str((loc as Dictionary)["id"])
			var terr := str((loc as Dictionary)["terrain"])
			if not used.has(id) and not present.has(terr):
				cand.append(loc)
		if cand.is_empty():
			break
		var pick: Dictionary = cand[rng.randi_range(0, cand.size() - 1)]
		var row: Dictionary = opts[move_at]
		used.erase(str(row["location_id"]))
		used[str(pick["id"])] = true
		row["location_id"] = str(pick["id"])
		row["location_name"] = str(pick["name"])
		row["terrain"] = str(pick["terrain"])
		moved[move_at] = true
	return opts


static func _terrains(opts: Array) -> Dictionary:
	var out := {}
	for row in opts:
		out[str((row as Dictionary)["terrain"])] = true
	return out


static func _order_options(opts: Array) -> Array:
	var ordered: Array = []
	for item in opts:
		var at := ordered.size()
		for j in ordered.size():
			if _before(item, ordered[j]):
				at = j
				break
		ordered.insert(at, item)
	return ordered


static func _before(a: Dictionary, b: Dictionary) -> bool:
	var ascen := 1 if bool(a["_scenario"]) else 0
	var bscen := 1 if bool(b["_scenario"]) else 0
	if ascen != bscen:
		return ascen < bscen
	if int(a["_order"]) != int(b["_order"]):
		return int(a["_order"]) < int(b["_order"])
	return int(a["_i"]) < int(b["_i"])


static func _brief(templates: Dictionary, general: String, row: Dictionary, seed: int, slot: int) -> String:
	var key := "briefing_standard"
	if bool(row["_scenario"]):
		key = "briefing_scenario"
	var lines: Array = templates[key]
	var n := lines.size()
	var pick := 0
	if n > 1:
		pick = HashUtil.fnv32("%d|%d" % [seed, slot]) % n
	var line := str(lines[pick])
	line = line.replace("{general}", general)
	line = line.replace("{location}", str(row["location_name"]))
	line = line.replace("{rank}", str(row["rank"]))
	return line


static func _side_id(camp: Dictionary, player: bool) -> String:
	var sides: Dictionary = camp["sides"]
	for id in sides.keys():
		var row: Dictionary = sides[id]
		if bool(row.get("player_side_in_v1", false)) == player:
			return str(id)
	return str(sides.keys()[0])
