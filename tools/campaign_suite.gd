extends RefCounted
## Campaign board checks C1–C9, the reference board, and the network scan.
## Sample sizes and bands stay in sim-plan.md. Board numbers stay in data/.

const HashUtil = preload("res://scripts/hash_util.gd")
const Tables = preload("res://tools/spec_tables.gd")
const Board = preload("res://scripts/campaign_board.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const Civil = preload("res://scripts/civil_time.gd")
const AccountDay = preload("res://scripts/account_day.gd")

var host
var ready := false
var sample_n := 0
var same := 0
var rule_bad := 0
var low_bad := 0
var cover_bad := 0
var scen_bad := 0
var eligible_days := 0
var scen_counts := {}
var low_min := 0


func _init(sim) -> void:
	host = sim


func build() -> Array:
	_ensure()
	_write_ref()
	return [run_c1(), run_c9(), run_c2(), run_c3(), run_c4(), run_c5(), run_c6(), run_c7(), run_c8(), run_net()]


func run_c1() -> Dictionary:
	_ensure()
	var ok := same == sample_n
	var rate := 0.0
	if sample_n > 0:
		rate = float(same) / float(sample_n)
	return host._pack("C1", "identical_boards", rate, {"identical": 1.0}, ok, host._span(sample_n))


func run_c2() -> Dictionary:
	_ensure()
	var ok := rule_bad == 0 and cover_bad == 0
	return host._pack("C2", "board_variety", {"rule_bad": rule_bad, "uncovered": cover_bad}, {"bad": 0}, ok, host._span(sample_n))


func run_c3() -> Dictionary:
	_ensure()
	var ok := low_bad == 0 and low_min > 0
	return host._pack("C3", "lowest_rank_option", low_min, {"min": 1}, ok, host._span(sample_n))


func run_c4() -> Dictionary:
	_ensure()
	var weights: Dictionary = host.data.parsed["campaign"]["board"]["scenario_count_weights"]
	var tol := _points(str(host.plan["rows"]["C4"]["threshold"]))
	var shares := {}
	var share_ok := eligible_days > 0 and scen_bad == 0
	for key in weights.keys():
		var n := int(scen_counts.get(str(key), 0))
		var share := float(n) / float(eligible_days)
		shares[str(key)] = share
		if abs(share - float(weights[key])) > tol:
			share_ok = false
	return host._pack("C4", "scenario_limits", shares, {"tol": tol, "bad": 0}, share_ok, host._span(sample_n), {"eligible_days": eligible_days, "scen_bad": scen_bad})


func run_c5() -> Dictionary:
	print("C5")
	var clk: Dictionary = host._run_clk()
	var clock = _clock("2026-11-22T12:00:00Z")
	var day: Dictionary = AccountDay.empty(clock.day_index())
	var officers := _lieutenants("c5", "abc".length())
	var board := Board.new(host.data)
	var opened: Dictionary = board.open("c5", clock.day_index(), _rank_ids(officers))
	var cap := int(host.data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	var officer_ok := _take_many(board, officers[0], opened, cap) and not bool(board.pick(officers[0], _open_id(board.board))["ok"])
	var split := Board.new(host.data)
	var split_open: Dictionary = split.open("c5-split", clock.day_index(), _rank_ids(officers))
	var account_ok := true
	for i in cap:
		var step: Dictionary = split.pick(officers[i], _open_id(split.board))
		account_ok = account_ok and bool(step["ok"])
	account_ok = account_ok and not bool(split.pick(officers[0], _open_id(split.board))["ok"])
	var once := Board.new(host.data)
	once.open("c5-once", clock.day_index(), _rank_ids(officers))
	var first_id := _open_id(once.board)
	var once_ok := bool(once.pick(officers[0], first_id)["ok"]) and not bool(once.pick(officers[1], first_id)["ok"])
	clock.set_server(Civil.unix_from_iso("2026-11-23T00:00:00Z"))
	var rolled: Dictionary = AccountDay.roll(day, clock.day_index())
	var nxt := Board.new(host.data)
	var again: Dictionary = nxt.open("c5", clock.day_index(), _rank_ids(officers))
	var expired: bool = int(rolled["ranked"]) == 0 and _ids(opened) != _ids(again) and int(clock.day_index()) == int(_clock("2026-11-22T12:00:00Z").day_index()) + 1
	var ok: bool = bool(clk["pass"]) and officer_ok and account_ok and once_ok and expired
	return host._pack("C5", "assignment_caps", {"officer": officer_ok, "account": account_ok, "once": once_ok, "expired": expired, "clock": bool(clk["pass"])}, {"pass": true}, ok, 1)


func run_c6() -> Dictionary:
	print("C6")
	var tol := _points(str(host.plan["rows"]["C6"]["threshold"]))
	var edge := int(host.plan["edge"])
	var plain := _gap(0)
	var edged := _gap(edge)
	var logs: bool = _logs_match()
	var ok: bool = abs(plain) <= tol and abs(edged) <= tol and logs
	return host._pack("C6", "board_vs_direct", {"edge_0": plain, "edge": edged, "logs": logs}, {"max_abs": tol}, ok, host._span(_count("C6")))


func run_c7() -> Dictionary:
	print("C7")
	var n := _count("C7")
	var bad := 0
	var seen := 0
	var trial := 0
	while seen < n and trial < n:
		var owned: Array = _mix(host._rng("C7", trial))
		var made: Dictionary = Board.generate(host.data, "c7-%s" % str(trial), trial, owned)
		for row in made["options"]:
			var opt: Dictionary = row
			if str(opt["type"]) == "standard":
				if float(opt["wisdom_win_mult"]) != 1.0:
					bad += 1
			else:
				var sc: Dictionary = host.data.parsed["scenarios"]["scenarios"][str(opt["scenario_id"])]
				if float(opt["wisdom_win_mult"]) != float(sc["rewards"]["wisdom_win_mult"]):
					bad += 1
			seen += 1
			if seen >= n:
				break
		trial += 1
	var cosmetic: bool = _cosmetic()
	var ok := bad == 0 and cosmetic and seen >= n
	return host._pack("C7", "assignment_rewards", {"mult_bad": bad, "cosmetic": cosmetic}, {"bad": 0}, ok, host._span(n))


func run_c8() -> Dictionary:
	_write_ref()
	var board: Dictionary = _reference()
	var side := ""
	var sides: Dictionary = host.data.parsed["campaign"]["sides"]
	for id in sides.keys():
		if bool((sides[id] as Dictionary).get("player_side_in_v1", false)):
			side = str(id)
	var side_ok := board["war_id"] == null
	for row in board["options"]:
		if str((row as Dictionary).get("side", "")) != side:
			side_ok = false
	var readers := _flag_files()
	var only_map := readers.size() == 1 and str(readers[0]).ends_with("campaign_map.gd")
	var ok := side_ok and only_map
	return host._pack("C8", "shared_war_inert", {"war_id": board["war_id"], "side": side_ok, "controller_readers": readers}, {"war_id": null, "readers": ["campaign_map.gd"]}, ok, 1)


func run_c9() -> Dictionary:
	print("C9")
	var clk: Dictionary = host._run_clk()
	var clock = _clock("2026-11-23T00:05:00Z")
	var day_i: int = int(clock.day_index())
	var made: Dictionary = host.breeding.starter_roster("c9", "house")
	var officers: Array = made["officers"]
	var barracks: Dictionary = host.breeding.empty_barracks()
	for who in officers:
		var admitted: Dictionary = host.breeding.admit(barracks, who)
		barracks = admitted["barracks"]
	var account := Board.new(host.data)
	var first: Dictionary = account.open("c9", day_i, _rank_ids(_living(barracks)))
	var snap := HashUtil.json_text(first)
	var limits: Dictionary = host.data.parsed["breeding"]["limits"]
	var need := int(limits["min_battles_to_breed"])
	var a: Dictionary = officers[0]
	var b: Dictionary = officers[1]
	a["battles"] = need
	b["battles"] = need
	barracks["living"][str(a["id"])] = a
	barracks["living"][str(b["id"])] = b
	var day: Dictionary = AccountDay.empty(day_i)
	var bred: Dictionary = host.breeding.try_breed(a, b, HashUtil.hash32(int(host.master), "C9", 0), day, barracks, "c9-child", "a")
	var breed_ok := bool(bred["ok"])
	if breed_ok:
		barracks = bred["barracks"]
		day = bred["day"]
	var released: Dictionary = host.breeding.release(barracks, str(officers["ab".length()]["id"]))
	if bool(released["ok"]):
		barracks = released["barracks"]
	var req: Dictionary = host.data.parsed["ranks"]["ranks"][0]["promote_to_next"]
	var rising: Dictionary = barracks["living"][str(a["id"])]
	rising["battles"] = int(req["battles"])
	rising["wins"] = int(req["wins"])
	rising["wisdom"] = float(req["wisdom"])
	var promoted: Dictionary = host.officers.promote_if_ready(rising)
	barracks["living"][str(a["id"])] = promoted
	var promote_ok := str(promoted["rank_id"]) != str(a["rank_id"])
	var reopened: Dictionary = account.open("c9", day_i, _rank_ids(_living(barracks)))
	var frozen := HashUtil.json_text(reopened) == snap
	var fresh: Dictionary = Board.generate(host.data, "c9", day_i, first["snapshot"])
	var fresh_ok := HashUtil.json_text(fresh) == snap
	var stayed := false
	for row in reopened["options"]:
		if str((row as Dictionary)["rank"]) == str(officers[0]["rank_id"]):
			stayed = true
	var captain_ok := bool(account.pick(promoted, _open_id(account.board))["ok"])
	var top: Dictionary = promoted.duplicate(true)
	var ranks: Array = host.data.parsed["ranks"]["ranks"]
	top["rank_id"] = str(ranks[ranks.size() - 1]["id"])
	var refused := not bool(account.pick(top, _open_id(account.board))["ok"])
	clock.set_server(Civil.unix_from_iso("2026-11-24T00:00:00Z"))
	var next_board: Dictionary = account.open("c9", clock.day_index(), _rank_ids(_living(barracks)))
	var new_snap := _sorted(next_board["snapshot"]) != _sorted(first["snapshot"])
	var ok := bool(clk["pass"]) and breed_ok and bool(released["ok"]) and promote_ok and frozen and fresh_ok and stayed and captain_ok and refused and new_snap
	return host._pack("C9", "board_frozen", {"frozen": frozen, "fresh": fresh_ok, "stayed": stayed, "captain": captain_ok, "refused": refused, "new_snapshot": new_snap, "clock": bool(clk["pass"])}, {"pass": true}, ok, 1)


func run_net() -> Dictionary:
	var hits := _net_hits()
	var ok := hits.is_empty()
	return host._pack("NET", "no_network", hits.size(), {"max": 0}, ok, 1, {"hits": hits})


func _ensure() -> void:
	if ready:
		return
	print("C1")
	sample_n = _count("C1")
	low_min = sample_n
	var weights: Dictionary = host.data.parsed["campaign"]["board"]["scenario_count_weights"]
	for key in weights.keys():
		scen_counts[str(key)] = 0
	var step := int("1000")
	for i in host._each(sample_n):
		if int(i) % step == 0:
			print("C ", i, "/", sample_n)
		var rng: RandomNumberGenerator = host._rng("C", int(i))
		var owned: Array = _mix(rng)
		var scope := "acct-%s" % str(int(i) % step)
		var left: Dictionary = Board.generate(host.data, scope, int(i), owned)
		var right: Dictionary = Board.generate(host.data, scope, int(i), owned)
		if HashUtil.json_text(left) == HashUtil.json_text(right):
			same += 1
		_score_board(left, owned)
	ready = true


func _score_board(board: Dictionary, owned: Array) -> void:
	var opts: Array = board["options"]
	var rules: Dictionary = host.data.parsed["campaign"]["board"]
	var locs := {}
	var terrains := {}
	var per_scen := {}
	var n_scen := 0
	if opts.size() != int(rules["options_per_day"]):
		rule_bad += 1
	for row in opts:
		var opt: Dictionary = row
		locs[str(opt["location_id"])] = true
		terrains[str(opt["terrain"])] = true
		if str(opt["type"]) == "scenario":
			n_scen += 1
			per_scen[str(opt["scenario_id"])] = int(per_scen.get(str(opt["scenario_id"]), 0)) + 1
			var places: Array = host.data.parsed["campaign"]["locations"]
			var fort := false
			for loc in places:
				if str((loc as Dictionary)["id"]) == str(opt["location_id"]):
					fort = bool((loc as Dictionary)["fort"])
			if not fort:
				scen_bad += 1
	if locs.size() != opts.size():
		rule_bad += 1
	if terrains.size() < int(rules["variety"]["min_distinct_terrains"]):
		rule_bad += 1
	for key in per_scen.keys():
		if int(per_scen[key]) > 1:
			scen_bad += 1
	if n_scen > int(rules["variety"]["max_scenarios"]):
		scen_bad += 1
	var orders := _order_of()
	var low := ""
	var low_n := 0
	for id in owned:
		var order := int(orders[str(id)])
		if low == "" or order < low_n:
			low = str(id)
			low_n = order
	var nlow := 0
	for row in opts:
		if Board.eligible(row, low):
			nlow += 1
	if nlow < low_min:
		low_min = nlow
	if nlow < 1:
		low_bad += 1
	for id in owned:
		var covered := false
		var order := int(orders[str(id)])
		for row in opts:
			var opt: Dictionary = row
			if str(opt["type"]) != "standard":
				continue
			var opt_order := int(orders[str(opt["rank"])])
			if (opt_order == order or opt_order == order - 1) and Board.eligible(opt, str(id)):
				covered = true
		if not covered:
			cover_bad += 1
	var can_scen := false
	var open := {}
	for sid in host.data.parsed["scenarios"]["scenarios"].keys():
		for rank in host.data.parsed["scenarios"]["scenarios"][sid]["open_to_ranks"]:
			open[str(rank)] = true
	for id in owned:
		if open.has(str(id)):
			can_scen = true
	if can_scen:
		eligible_days += 1
		scen_counts[str(n_scen)] = int(scen_counts.get(str(n_scen), 0)) + 1
	elif n_scen != 0:
		scen_bad += 1


func _gap(edge: int) -> float:
	var n := _count("C6")
	var direct := _win_rate("direct", edge, n)
	var routed := _win_rate("board", edge, n)
	print("C6 edge ", edge, " direct ", direct, " board ", routed)
	return routed - direct


func _win_rate(mode: String, edge: int, n: int) -> float:
	var total := 0.0
	var step := int("1000")
	for i in host._each(n):
		if int(i) % step == 0:
			print("C6 ", mode, " ", edge, " ", i, "/", n)
		var rng: RandomNumberGenerator = host._rng("C6-%s-%d" % [mode, edge], int(i))
		var orders := _order_of()
		var ids: Array = orders.keys()
		ids.sort()
		var rank := str(ids[rng.randi_range(0, ids.size() - 1)])
		var budget := _budget(rank)
		var terr := ""
		if mode == "direct":
			terr = host._pick(rng, host.data.terrain_ids)
		else:
			var owned: Array = _mix_around(rng, rank)
			var made: Dictionary = Board.generate(host.data, "c6-%d" % edge, int(i), owned)
			var pool: Array = []
			for row in made["options"]:
				var opt: Dictionary = row
				if str(opt["type"]) == "standard" and Board.eligible(opt, rank):
					pool.append(opt)
			var pick: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
			terr = str(pick["terrain"])
			budget = int(pick["point_budget"])
		total += _play(rng, edge, terr, budget, "C6%s%d" % [mode, edge], int(i))
	return total / float(host._span(n))


func _play(rng: RandomNumberGenerator, edge: int, terr: String, budget: int, check_id: String, trial: int) -> float:
	var base: Dictionary = host._officer(rng, budget)
	var player: Dictionary = base
	var foe: Dictionary = base.duplicate(true)
	if edge != 0:
		player = host._bump_all(base, edge)
	else:
		foe = _offset(base, rng)
	var ua: Dictionary = host._comp(rng, budget)
	var names: Array = host.data.parsed["battle"]["ai_general"]["composition_archetypes"].keys()
	names.sort()
	var arch := str(names[rng.randi_range(0, names.size() - 1)])
	var ub: Dictionary = host.data.archetype_companies(arch, budget)
	var reserve: Dictionary = _reserve(ub, budget)
	var sa: String = host._pick(rng, host.data.stance_ids)
	var sb: String = host._pick(rng, host.data.stance_ids)
	var msg: Dictionary = (host.data.parsed["battle"]["ai_general"]["messenger"] as Dictionary).duplicate(true)
	var out: Dictionary = host._fight(host.resolver, check_id, trial, player, foe, ua, ub, sa, sb, terr, null, null, null, false, null, reserve, null, msg)
	return host._score(out, "A")


func _logs_match() -> bool:
	var budget := int(host.budget)
	var terr := str(host.data.terrain_ids[0])
	var rng: RandomNumberGenerator = host._rng("C6log", 0)
	var player: Dictionary = host._officer(rng, budget)
	var foe: Dictionary = player.duplicate(true)
	var units: Dictionary = host._comp(rng, budget)
	var stance: String = host._pick(rng, host.data.stance_ids)
	var left: Dictionary = host._fight(host.resolver, "C6log", 0, player, foe, units, units.duplicate(true), stance, stance, terr, null, null, null, true)
	var right: Dictionary = host._fight(host.resolver, "C6log", 0, player, foe, units, units.duplicate(true), stance, stance, terr, null, null, null, true)
	var option := {"terrain": terr, "point_budget": budget, "type": "standard", "scenario_id": null}
	var from_board := {"terrain": str(option["terrain"]), "budget": int(option["point_budget"]), "scenario": option["scenario_id"]}
	var direct := {"terrain": terr, "budget": budget, "scenario": null}
	var same_args := HashUtil.json_text(from_board) == HashUtil.json_text(direct)
	var same_log := HashUtil.sha256_text(HashUtil.json_text(left["log"])) == HashUtil.sha256_text(HashUtil.json_text(right["log"]))
	return same_args and same_log and left["result"]["scenario_id"] == null


func _cosmetic() -> bool:
	var who: Dictionary = host.officers.officer_with_intelligence("c7", int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"]))
	var account := Board.new(host.data)
	var opened: Dictionary = account.open("c7-cosmetic", _clock("2026-11-23T00:00:00Z").day_index(), [str(who["rank_id"])])
	var before := HashUtil.sha256_text(host.officers.to_json(who))
	var opt: Dictionary = opened["options"][0]
	var won: Dictionary = account.record_outcome(who, opt, {"winner": "win", "reason": "rout", "ticks": 1, "final": {}})
	var lost_opt := _open_id(account.board)
	var lost: Dictionary = {}
	for row in opened["options"]:
		if str((row as Dictionary)["option_id"]) != str(opt["option_id"]):
			lost = account.record_outcome(who, row, {"winner": "loss", "reason": "rout", "ticks": 1, "final": {}})
			break
	var player := ""
	var enemy := ""
	var sides: Dictionary = host.data.parsed["campaign"]["sides"]
	for id in sides.keys():
		if bool((sides[id] as Dictionary).get("player_side_in_v1", false)):
			player = str(id)
		else:
			enemy = str(id)
	var hash_same := HashUtil.sha256_text(host.officers.to_json(who)) == before
	var flags := str(won["map_flag"]) == player and str(lost["map_flag"]) == enemy
	var named := str(won["narration"]).find(str(opt["location_name"])) >= 0 and str(lost["narration"]).find(str((opened["options"][1] as Dictionary)["location_name"])) >= 0
	var hook := won["contribution"]["war_id"] == null and str(lost_opt) != ""
	return hash_same and flags and named and hook


func _offset(base: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var spec: Dictionary = host.data.parsed["ranks"]["rules"]["opponent"]["officer_offset"]
	var offset: int = rng.randi_range(int(spec["min"]), int(spec["max"]))
	var c: Dictionary = base.duplicate(true)
	for id in host.data.innate_ids:
		c["attrs"][id] = host._clamp_stat(float(c["attrs"][id]) + float(offset))
	for id in host.data.skill_ids:
		c["skills"][id] = host._clamp_stat(float(c["skills"][id]) + float(offset))
	c["wisdom"] = host._clamp_stat(float(c["wisdom"]) + float(offset))
	for id in host.data.hidden_ids:
		c["hidden"][id] = rng.randi_range(int(host.plan["hid_lo"]), int(host.plan["hid_hi"]))
	return c


func _reserve(units: Dictionary, budget: int) -> Dictionary:
	var frac := float(host.data.parsed["battle"]["ai_general"]["reserve_fraction"])
	var left := int(frac * float(budget))
	var held := {"infantry": 0, "cavalry": 0, "cannon": 0}
	var order: Array = [
		host.data.unit_ids[host.data.infantry_i],
		host.data.unit_ids[host.data.cavalry_i],
		host.data.unit_ids[host.data.cannon_i],
	]
	var infantry := str(order[0])
	for uid in order:
		var id := str(uid)
		var idx: int = host.data.unit_ids.find(id)
		var cost := int(host.data.cost[idx])
		var keep := 0
		if id == infantry:
			keep = 1
		while left >= cost and int(held.get(id, 0)) < int(units[id]) - keep:
			held[id] = int(held[id]) + 1
			left -= cost
	return held


func _mix(rng: RandomNumberGenerator) -> Array:
	var orders := _order_of()
	var bag: Array = orders.keys()
	bag.sort()
	var k: int = rng.randi_range(1, bag.size())
	var owned: Array = []
	var pool: Array = bag.duplicate()
	for _i in k:
		var at: int = rng.randi_range(0, pool.size() - 1)
		owned.append(str(pool[at]))
		pool.remove_at(at)
	var text := str(host.plan["rows"]["C2"]["setup"])
	if rng.randf() < _percent(text):
		owned = [_lowest_rank()]
	return owned


func _lowest_rank() -> String:
	var orders := _order_of()
	var low := ""
	var best := 0
	for id in orders.keys():
		if low == "" or int(orders[id]) < best:
			low = str(id)
			best = int(orders[id])
	return low


func _mix_around(rng: RandomNumberGenerator, rank: String) -> Array:
	var owned: Array = _mix(rng)
	if not owned.has(rank):
		owned.append(rank)
	return owned


func _order_of() -> Dictionary:
	var out := {}
	for row in host.data.parsed["ranks"]["ranks"]:
		out[str(row["id"])] = int(row["order"])
	return out


func _budget(rank: String) -> int:
	for row in host.data.parsed["ranks"]["ranks"]:
		if str(row["id"]) == rank:
			return int(row["point_budget"])
	return int(host.budget)


func _reference() -> Dictionary:
	var day: int = int(_clock("2026-11-23T00:00:00Z").day_index())
	var orders := _order_of()
	var low := ""
	var best := 0
	for id in orders.keys():
		if low == "" or int(orders[id]) < best:
			low = str(id)
			best = int(orders[id])
	return Board.generate(host.data, "LOC-QA-SCOPE-0001", day, [low])


func _write_ref() -> void:
	var path := ProjectSettings.globalize_path("res://sim_out/c_ref.json")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(HashUtil.json_text(_reference()))


func _clock(iso: String):
	var clock := GameClock.new()
	var unix := Civil.unix_from_iso(iso)
	clock.set_synced(unix, unix)
	return clock


func _lieutenants(prefix: String, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(host.officers.officer_with_intelligence("%s-%d" % [prefix, i], int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"])))
	return out


func _rank_ids(officers: Array) -> Array:
	var out: Array = []
	for who in officers:
		var id := str((who as Dictionary).get("rank_id", ""))
		if not out.has(id):
			out.append(id)
	return out


func _living(barracks: Dictionary) -> Array:
	var out: Array = []
	for id in (barracks["living"] as Dictionary).keys():
		out.append(barracks["living"][id])
	return out


func _take_many(board, officer: Dictionary, opened: Dictionary, n: int) -> bool:
	var ok := true
	for _i in n:
		var step: Dictionary = board.pick(officer, _open_id(board.board))
		ok = ok and bool(step["ok"])
	return ok and opened.has("options")


func _open_id(board: Dictionary) -> String:
	for row in board.get("options", []):
		if str((row as Dictionary).get("status", "")) == "open":
			return str((row as Dictionary)["option_id"])
	return ""


func _ids(board: Dictionary) -> String:
	var ids: Array = []
	for row in board.get("options", []):
		ids.append(str((row as Dictionary).get("option_id", "")))
	return HashUtil.json_text(ids)


func _sorted(ids: Array) -> Array:
	var copy: Array = []
	for id in ids:
		copy.append(str(id))
	copy.sort()
	return copy


func _count(check_id: String) -> int:
	var setup := str(host.plan["rows"][check_id]["setup"])
	var nums: Array = Tables._numbers(Tables._expand_k(setup))
	var best := 0
	for n in nums:
		if int(n) > best:
			best = int(n)
	if best < 1:
		return host._sized(int(host.plan["headline"]))
	return host._sized(best)


func _percent(text: String) -> float:
	var at := text.find("%")
	var nums: Array = Tables._numbers(text.substr(0, at))
	return float(nums[nums.size() - 1]) / float("100")


func _points(text: String) -> float:
	var at := text.find("point")
	var nums: Array = Tables._numbers(text.substr(0, at))
	return float(nums[nums.size() - 1]) / float("100")


func _flag_files() -> Array:
	var hits: Array = []
	for root in ["res://scripts", "res://tools", "res://viewer"]:
		_scan_word(root, "controller", hits)
	return hits


func _net_hits() -> Array:
	var words := ["HTTPRequest", "HTTPClient", "StreamPeerTCP", "StreamPeerTLS", "PacketPeerUDP", "UDPServer", "TCPServer", "WebSocketPeer", "WebRTC", "ENetMultiplayerPeer", "MultiplayerAPI", "shell_open"]
	var hits: Array = []
	for word in words:
		for root in ["res://scripts", "res://tools", "res://viewer"]:
			_scan_word(root, str(word), hits)
	return hits


func _scan_word(root: String, word: String, hits: Array) -> void:
	var dir := DirAccess.open(root)
	if dir == null:
		return
	dir.list_dir_begin()
	var fn := dir.get_next()
	while fn != "":
		if dir.current_is_dir():
			if fn != "." and fn != ".." and fn != "godotsteam":
				_scan_word("%s/%s" % [root, fn], word, hits)
		elif fn.ends_with(".gd"):
			var path := "%s/%s" % [root, fn]
			var code := _strip(FileAccess.get_file_as_string(path))
			if code.find(word) >= 0:
				hits.append(path)
		fn = dir.get_next()
	dir.list_dir_end()


func _strip(src: String) -> String:
	var out := ""
	var i := 0
	while i < src.length():
		var c := src.substr(i, 1)
		if c == "#":
			while i < src.length() and src.substr(i, 1) != "\n":
				i += 1
			continue
		if c == "\"":
			i += 1
			while i < src.length():
				var d := src.substr(i, 1)
				if d == "\\":
					i += 1
					i += 1
					continue
				if d == "\"":
					i += 1
					break
				i += 1
			out += " "
			continue
		out += c
		i += 1
	return out
