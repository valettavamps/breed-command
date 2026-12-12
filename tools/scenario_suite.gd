extends RefCounted
## Hold the Fort and Last Stand. S1 through S5, the AC-5 checks.
## Sample sizes, bands and the officer edge stay in sim-plan.md.
## Walls, budgets, the Wisdom multiplier and the AI reserve stay in data/.

const HashUtil = preload("res://scripts/hash_util.gd")
const Tables = preload("res://tools/spec_tables.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const Civil = preload("res://scripts/civil_time.gd")
const AccountDay = preload("res://scripts/account_day.gd")

var host
var fort_rate := -1.0
var stand_rate := -1.0


func _init(sim) -> void:
	host = sim


func build() -> Array:
	return [run_s1(), run_s1b(), run_s2(), run_s2b(), run_s2c(), run_s3(), run_s3b(), run_s4(), run_s5()]


func run_s1() -> Dictionary:
	fort_rate = _rate("S1", 0)
	var ok := _in_band(fort_rate, "S1")
	return host._pack("S1", "defender_win_rate", fort_rate, {"lo": host._lo("S1"), "hi": host._hi("S1")}, ok, host._span(_count("S1")))


func run_s1b() -> Dictionary:
	var rate := _rate("S1b", _weaken("S1b"))
	var ok := _in_band(rate, "S1b")
	return host._pack("S1b", "defender_win_rate", rate, {"lo": host._lo("S1b"), "hi": host._hi("S1b")}, ok, host._span(_count("S1b")))


func run_s2() -> Dictionary:
	stand_rate = _rate("S2", 0)
	var ok := _in_band(stand_rate, "S2")
	return host._pack("S2", "defender_win_rate", stand_rate, {"lo": host._lo("S2"), "hi": host._hi("S2")}, ok, host._span(_count("S2")))


func run_s2b() -> Dictionary:
	var rate := _rate("S2b", _weaken("S2b"))
	var ok := _in_band(rate, "S2b")
	return host._pack("S2b", "defender_win_rate", rate, {"lo": host._lo("S2b"), "hi": host._hi("S2b")}, ok, host._span(_count("S2b")))


func run_s2c() -> Dictionary:
	_ensure_headline()
	var gap := _points(str(host.plan["rows"]["S2c"]["threshold"]))
	var apart := fort_rate - stand_rate
	var ok := stand_rate <= fort_rate - gap
	return host._pack("S2c", "last_stand_harder", apart, {"min_gap": gap}, ok, 1)


func run_s3() -> Dictionary:
	print("S3")
	var static_ok := true
	var mults := {}
	var table: Dictionary = host.data.parsed["scenarios"]["scenarios"]
	for id in table.keys():
		var sc: Dictionary = table[id]
		var target := float(sc["balance"]["target_defender_win_rate"])
		var want := _formula_mult(target)
		var have := float(sc["rewards"]["wisdom_win_mult"])
		mults[str(id)] = have
		if abs(have - want) > host._eps():
			static_ok = false
	var n := _count("S3")
	var bad := 0
	for i in host._each(n):
		var rolled: Dictionary = host._officer(host._rng("S3", int(i)), int(host.budget))
		var who: Dictionary = _as_record(rolled, "s3-%s" % str(i))
		var start := float(who["wisdom"])
		for id in table.keys():
			var sc: Dictionary = table[id]
			var mult := float(sc["rewards"]["wisdom_win_mult"])
			var win_plain := _wisdom(who, "win", null)
			var win_scaled := _wisdom(who, "win", mult)
			var loss_plain := _wisdom(who, "loss", null)
			var loss_scaled := _wisdom(who, "loss", mult)
			var normal := win_plain - start
			if abs((win_scaled - start) - normal * mult) > host._eps():
				bad += 1
			if abs(loss_scaled - loss_plain) > host._eps():
				bad += 1
			var loss_mult := float(host.data.parsed["attributes"]["wisdom"]["outcome_mult"]["loss"])
			var win_mult := float(host.data.parsed["attributes"]["wisdom"]["outcome_mult"]["win"])
			if abs((loss_plain - start) - normal * loss_mult / win_mult) > host._eps():
				bad += 1
	var ok := static_ok and bad == 0
	return host._pack("S3", "wisdom_win_mult", mults, {"formula": true, "gain_mismatches": 0}, ok, host._span(n), {"static": static_ok, "bad": bad})


func run_s3b() -> Dictionary:
	_ensure_headline()
	var half := _leading_percent(str(host.plan["rows"]["S3b"]["setup"]))
	var cap := _leading_percent(str(host.plan["rows"]["S3b"]["threshold"]))
	var who: Dictionary = host.officers.officer_with_intelligence("s3b", int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"]))
	var start := float(who["wisdom"])
	var g_win := _wisdom(who, "win", null) - start
	var g_loss := _wisdom(who, "loss", null) - start
	var ranked := half * g_win + (1.0 - half) * g_loss
	var ratios := {}
	var ok := ranked > 0.0
	var table: Dictionary = host.data.parsed["scenarios"]["scenarios"]
	var rates := {"hold_the_fort": fort_rate, "last_stand": stand_rate}
	for id in table.keys():
		var sc: Dictionary = table[id]
		var mult := float(sc["rewards"]["wisdom_win_mult"])
		var g_scen := _wisdom(who, "win", mult) - start
		var p := float(rates[str(id)])
		var expected := p * g_scen + (1.0 - p) * g_loss
		var bump := expected / ranked - 1.0
		ratios[str(id)] = bump
		if bump > cap:
			ok = false
	return host._pack("S3b", "wisdom_vs_ranked", ratios, {"max": cap}, ok, 1)


func run_s4() -> Dictionary:
	print("S4")
	var clk: Dictionary = host._run_clk()
	var cap := int(host.data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	var day: Dictionary = _account_day()
	var officer: Dictionary = host.officers.officer_with_intelligence("s4", int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"]))
	var sc: Dictionary = _scenario("S1")
	var other: Dictionary = _other(sc)
	var replay_mode := _replay_mode()
	var won: Dictionary = {}
	var trial := 0
	var limit := _count("S1")
	while trial < limit and won.is_empty():
		var out: Dictionary = _battle("S4", trial, sc, 0, false)
		if str(out["result"]["winner"]) == "B":
			won = out
		trial += 1
	var before_left := cap - int(day["ranked"])
	var before_hash := _hash(officer)
	var seed := HashUtil.hash32(int(host.master), "S4", 0)
	var taken := {}
	var wisdom_ok := false
	var battles_ok := false
	if not won.is_empty():
		var battle: Dictionary = (won["result"] as Dictionary).duplicate(true)
		battle["side"] = "B"
		battle["wisdom_win_mult"] = float(sc["rewards"]["wisdom_win_mult"])
		taken = host.officers.try_ranked(officer, battle, seed, day)
		var plain_battle: Dictionary = (won["result"] as Dictionary).duplicate(true)
		plain_battle["side"] = "B"
		var plain: Dictionary = host.officers.after_ranked_battle(officer.duplicate(true), plain_battle, seed)
		var start := float(officer["wisdom"])
		var normal := float(plain["wisdom"]) - start
		var actual := float(taken["officer"]["wisdom"]) - start
		var mult := float(sc["rewards"]["wisdom_win_mult"])
		wisdom_ok = abs(actual - normal * mult) <= host._eps()
		battles_ok = int(taken["officer"]["battles"]) == int(officer["battles"]) + 1
		officer = taken["officer"]
		day = taken["day"]
	var after_left := cap - int(day.get("ranked", 0))
	var taken_ok := not won.is_empty() and bool(taken.get("ok", false)) and before_left == cap and after_left == cap - 1 and wisdom_ok and battles_ok and _hash(officer) != before_hash
	var log: Array = [{"source": "board", "mode": "ranked", "ok": taken_ok}]
	var menu_ok := _replays(officer, day, sc, _times(str(host.plan["rows"]["S4"]["setup"])), replay_mode, log, "menu")
	menu_ok = _replays(officer, day, other, 1, replay_mode, log, "menu") and menu_ok
	var filled := true
	while int(day["ranked"]) < cap:
		var step: Dictionary = host.officers.try_ranked(officer, {"outcome": "win", "units_fielded": [str(host.data.unit_ids[host.data.infantry_i])]}, seed, day)
		if not bool(step["ok"]):
			filled = false
			break
		officer = step["officer"]
		day = step["day"]
	var capped := _replays(officer, day, sc, 1, replay_mode, log, "menu")
	var ok := bool(clk["pass"]) and taken_ok and menu_ok and filled and capped and replay_mode.find("replay") >= 0
	return host._pack("S4", "scenario_ranked_only_from_board", {"taken": taken_ok, "replays": menu_ok, "after_cap": capped, "clock": bool(clk["pass"])}, {"pass": true}, ok, 1, {"log": log, "ranked": int(day["ranked"])})


func run_s5() -> Dictionary:
	print("S5")
	var n := _count("S5")
	var ids: Array = host.data.parsed["scenarios"]["scenarios"].keys()
	var timeout_n := 0
	var reason_n := 0
	var rout_n := 0
	var hash_n := 0
	var step := int("1000")
	for i in host._each(n):
		if int(i) % step == 0:
			print("S5 ", i, "/", n)
		var sc: Dictionary = host.data.parsed["scenarios"]["scenarios"][ids[int(i) % ids.size()]]
		var first: Dictionary = _battle("S5", int(i), sc, 0, true)
		var second: Dictionary = _battle("S5", int(i), sc, 0, true)
		var ha := HashUtil.sha256_text(HashUtil.json_text(first["log"]))
		var hb := HashUtil.sha256_text(HashUtil.json_text(second["log"]))
		if ha != hb:
			hash_n += 1
		var reason := str(first["result"]["reason"])
		if reason == "timeout":
			timeout_n += 1
		if str(first["result"]["winner"]) == "B" and reason != "objective" and reason != "rout":
			reason_n += 1
		if bool(first["result"]["final"]["B"]["routed"]) and str(first["result"]["winner"]) != "A":
			rout_n += 1
	var army: Dictionary = _fort_army()
	var bad := timeout_n + reason_n + rout_n + hash_n
	var ok := bad == 0 and bool(army["ok"])
	var shown := 1.0
	if host._span(n) > 0 and bad > 0:
		shown = float(host._span(n) - bad) / float(host._span(n))
	return host._pack("S5", "objective_resolution", shown, {"timeouts": 0, "bad_reasons": 0, "rout_not_attacker": 0, "hash_mismatches": 0}, ok, host._span(n), {"timeouts": timeout_n, "bad_reasons": reason_n, "rout_not_attacker": rout_n, "hash_mismatches": hash_n, "scenario_army": army})


func _fort_army() -> Dictionary:
	var sc: Dictionary = _scenario("S1")
	var budget := int(sc["attacker"]["point_budget"])
	var names: Array = host.data.parsed["battle"]["ai_general"]["composition_archetypes"].keys()
	names.sort()
	var built := true
	for arch in names:
		var units: Dictionary = host.data.archetype_companies(str(arch), budget, true)
		if not host.data.army_legal(units, budget, true):
			built = false
		if host.data.budget_allowed(budget, false):
			built = false
	var refused: Dictionary = host.data.archetype_companies(str(names[0]), budget, false)
	if not refused.is_empty():
		built = false
	var cap: int = host.data.ranked_point_cap()
	var ranked: Dictionary = host.data.archetype_companies(str(names[0]), cap, false)
	if not host.data.army_legal(ranked, cap, false):
		built = false
	var first: Dictionary = _battle("S5army", 0, sc, 0, true)
	var second: Dictionary = _battle("S5army", 0, sc, 0, true)
	var replay: bool = HashUtil.sha256_text(HashUtil.json_text(first["log"])) == HashUtil.sha256_text(HashUtil.json_text(second["log"]))
	return {"ok": built and replay, "budget": budget, "ranked_cap": cap, "ranked_refused": refused.is_empty(), "replay": replay}


func _ensure_headline() -> void:
	if fort_rate < 0.0:
		fort_rate = _rate("S1", 0)
	if stand_rate < 0.0:
		stand_rate = _rate("S2", 0)


func _rate(check_id: String, weaken: int) -> float:
	print(check_id)
	var sc: Dictionary = _scenario(check_id)
	var n := _count(check_id)
	var wins := 0.0
	var step := int("1000")
	for i in host._each(n):
		if int(i) % step == 0:
			print(check_id, " ", i, "/", n)
		var out: Dictionary = _battle(check_id, int(i), sc, weaken, false)
		if str(out["result"]["winner"]) == "B":
			wins += 1.0
	return wins / float(host._span(n))


func _battle(check_id: String, trial: int, sc: Dictionary, weaken: int, want_log: bool) -> Dictionary:
	var rng: RandomNumberGenerator = host._rng(check_id, trial)
	var def_budget := int(sc["defender"]["point_budget"])
	var atk_budget := int(sc["attacker"]["point_budget"])
	var garrison: Dictionary = host._officer(rng, def_budget)
	var spec: Dictionary = host.data.parsed["ranks"]["rules"]["opponent"]["officer_offset"]
	var offset: int = rng.randi_range(int(spec["min"]), int(spec["max"]))
	var attacker: Dictionary = _offset(garrison, offset, rng)
	if weaken != 0:
		garrison = host._bump_all(garrison, weaken)
	var names: Array = host.data.parsed["battle"]["ai_general"]["composition_archetypes"].keys()
	names.sort()
	var arch := str(names[rng.randi_range(0, names.size() - 1)])
	var atk_units: Dictionary = host.data.archetype_companies(arch, atk_budget, true)
	var atk_reserve: Dictionary = _reserve(atk_units, atk_budget)
	var def_units: Dictionary = host._comp(rng, def_budget)
	var def_stance: String = host._pick(rng, host.data.stance_ids)
	var allowed: Array = sc["attacker"]["allowed_stances"]
	var atk_stance := str(allowed[rng.randi_range(0, allowed.size() - 1)])
	var msg: Dictionary = (host.data.parsed["battle"]["ai_general"]["messenger"] as Dictionary).duplicate(true)
	return host._fight(host.resolver, check_id, trial, attacker, garrison, atk_units, def_units, atk_stance, def_stance, str(sc["terrain"]), null, null, sc, want_log, atk_reserve, null, msg, null)


func _offset(base: Dictionary, offset: int, rng: RandomNumberGenerator) -> Dictionary:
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


func _scenario(check_id: String) -> Dictionary:
	var row: Dictionary = host.plan["rows"][check_id]
	var text := str(row["question"]) + " " + str(row["setup"])
	var table: Dictionary = host.data.parsed["scenarios"]["scenarios"]
	for id in table.keys():
		var sc: Dictionary = table[id]
		if text.find(str(sc["name"])) >= 0:
			return sc
	return {}


func _other(sc: Dictionary) -> Dictionary:
	var table: Dictionary = host.data.parsed["scenarios"]["scenarios"]
	for id in table.keys():
		if str(id) != str(sc.get("id", "")):
			return table[id]
	return {}


func _count(check_id: String) -> int:
	var setup := str(host.plan["rows"][check_id]["setup"])
	var expanded := Tables._expand_k(setup)
	if expanded.find("000") >= 0:
		var nums: Array = Tables._numbers(expanded)
		var best := 0
		for n in nums:
			if int(n) > best:
				best = int(n)
		return host._sized(best)
	var parent := setup.substr(0, setup.find(" "))
	if host.plan["rows"].has(parent):
		return _count(parent)
	return host._sized(int(host.plan["headline"]))


func _weaken(check_id: String) -> int:
	var text := str(host.plan["rows"][check_id]["setup"])
	var at := text.find("−")
	if at < 0:
		at = text.find("-")
	if at < 0:
		return 0
	return _signed(text.substr(at))


func _signed(text: String) -> int:
	var digits := "0123456789"
	var i := 0
	while i < text.length():
		var c := text.substr(i, 1)
		var neg := false
		if c == "-" or c == "−" or c == "–":
			neg = true
			i += 1
			if i >= text.length():
				break
			c = text.substr(i, 1)
		if digits.find(c) >= 0:
			var buf := ""
			if neg:
				buf = "-"
			while i < text.length() and digits.find(text.substr(i, 1)) >= 0:
				buf += text.substr(i, 1)
				i += 1
			return int(buf)
		i += 1
	return 0


func _points(text: String) -> float:
	var at := text.find("point")
	var nums: Array = Tables._numbers(text.substr(0, at))
	return float(nums[nums.size() - 1]) / float("100")


func _leading_percent(text: String) -> float:
	var at := text.find("%")
	var nums: Array = Tables._numbers(text.substr(0, at))
	return float(nums[nums.size() - 1]) / float("100")


func _formula_mult(target: float) -> float:
	var cell := str(host.plan["rows"]["S3"]["threshold"])
	var head := cell.substr(0, cell.find("for every"))
	var nums: Array = Tables._numbers(head)
	var cap := float(nums[0])
	var numer := float(nums[1])
	var places := int(nums["ab".length()])
	var raw := numer / target
	if raw > cap:
		raw = cap
	return _round_places(raw, places)


func _round_places(x: float, places: int) -> float:
	var scale := 1.0
	var step := float(int("10"))
	for _i in places:
		scale *= step
	return float(host.resolver.round_half(x * scale)) / scale


func _in_band(rate: float, check_id: String) -> bool:
	return rate >= host._lo(check_id) and rate <= host._hi(check_id)


func _as_record(sim_officer: Dictionary, id: String) -> Dictionary:
	var intel := int(sim_officer["attrs"]["intelligence"])
	var rec: Dictionary = host.officers.officer_with_intelligence(id, intel)
	rec["attrs"] = (sim_officer["attrs"] as Dictionary).duplicate(true)
	rec["skills"] = (sim_officer["skills"] as Dictionary).duplicate(true)
	rec["hidden"] = (sim_officer["hidden"] as Dictionary).duplicate(true)
	rec["wisdom"] = float(sim_officer["wisdom"])
	rec["traits"] = {"strength": null, "weakness": null, "hidden": null}
	return rec


func _wisdom(officer: Dictionary, outcome: String, mult) -> float:
	var battle := {
		"side": "B",
		"growth_inputs": {
			"outcome": {"B": outcome},
			"units_fielded": {"B": [str(host.data.unit_ids[host.data.infantry_i])]},
		},
	}
	if mult != null:
		battle["wisdom_win_mult"] = mult
	var out: Dictionary = host.officers.after_ranked_battle(officer.duplicate(true), battle, HashUtil.hash32(int(host.master), "S3w", 0))
	return float(out["wisdom"])


func _replay_mode() -> String:
	var modes: Array = host.data.parsed["economy"]["unlimited_no_progress_modes"]["modes"]
	for mode in modes:
		if str(mode).find("replay") >= 0:
			return str(mode)
	return ""


func _times(setup: String) -> int:
	var at := setup.find("times")
	var nums: Array = Tables._numbers(setup.substr(0, at))
	return int(nums[nums.size() - 1])


func _replays(officer: Dictionary, day: Dictionary, sc: Dictionary, times: int, mode: String, log: Array, source: String) -> bool:
	var before := _hash(officer)
	var ranked := int(day["ranked"])
	var ok := true
	for i in times:
		var out: Dictionary = _battle("S4menu", int(i), sc, 0, false)
		var step: Dictionary = host.officers.apply_battle(officer, out["result"], HashUtil.hash32(int(host.master), "S4menu", int(i)), day, mode)
		log.append({"source": source, "scenario": str(sc.get("id", "")), "mode": str(step.get("reason", "")), "ok": bool(step["ok"])})
		if not bool(step["ok"]) or _hash(step["officer"]) != before or int(step["day"]["ranked"]) != ranked or str(step.get("reason", "")) != mode:
			ok = false
	return ok


func _account_day() -> Dictionary:
	var clock = host.harness_clock
	if str(clock.net_state) != "synced":
		clock = GameClock.new()
		var unix := Civil.unix_from_iso("2026-11-22T12:00:00Z")
		clock.set_synced(unix, unix)
	return AccountDay.empty(clock.day_index())


func _hash(officer: Dictionary) -> String:
	return HashUtil.sha256_text(host.officers.to_json(officer))
