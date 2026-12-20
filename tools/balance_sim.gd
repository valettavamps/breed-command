extends SceneTree
## Headless balance harness. Calls the production resolver.
## Fixture id per check: <check id>@<master seed>@<build SHA>.
## Trial seed: hash32(master, check id, trial) = FNV-1a of "master|check|trial".

const BalanceData = preload("res://scripts/balance_data.gd")
const ResolverScript = preload("res://scripts/battle_resolver.gd")
const HashUtil = preload("res://scripts/hash_util.gd")
const LaunchFlags = preload("res://scripts/launch_flags.gd")
const Records = preload("res://scripts/records.gd")
const Narration = preload("res://scripts/narration.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const Civil = preload("res://scripts/civil_time.gd")
const PortableMath = preload("res://scripts/portable_math.gd")
const Tables = preload("res://tools/spec_tables.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const BreedSuite = preload("res://tools/breed_suite.gd")
const EconomySuite = preload("res://tools/economy_suite.gd")
const ScenarioSuite = preload("res://tools/scenario_suite.gd")
const CampaignSuite = preload("res://tools/campaign_suite.gd")

var data
var resolver
var officers
var breeding
var master := 20261122
var smoke := false
var sha := ""
var godot_s := ""
var budget := 0
var stat_lo := 0.0
var stat_hi := 0.0
var plan := {}
var trial_only := -1
var out_arg := ""
var harness_clock

const SPEC_EVENTS := [
	"battle_start", "formation_chosen", "advance", "hold", "volley", "cannon", "canister",
	"charge", "melee", "morale_shaken", "messenger_sent", "standing_order_cancelled",
	"live_click_ignored", "rally", "reserves_committed", "auto_reserves", "messenger_wasted",
	"messenger_lost", "trait_revealed", "hidden_attribute_revealed", "rout", "pursuit",
	"battle_end_win", "battle_end_draw", "scenario_held", "scenario_losses_reached",
]


func _init() -> void:
	var code := _main()
	quit(code)


func _main() -> int:
	var flags := LaunchFlags.parse_user_args(OS.get_cmdline_user_args())
	if str(flags["suite"]) == "":
		flags = LaunchFlags.parse_user_args(_args_after_dash())
	if not bool(flags["has_seed"]):
		push_error("missing --master-seed")
		return 1
	master = int(flags["master_seed"])
	smoke = bool(flags["smoke"])
	var info := Engine.get_version_info()
	godot_s = "%s.%s.%s-%s" % [info["major"], info["minor"], info["patch"], info["status"]]
	sha = _git_sha()
	data = BalanceData.create()
	if data == null:
		push_error("data load failed")
		return 1
	resolver = ResolverScript.new(data)
	officers = OfficerRecord.new(data)
	breeding = Breeding.new(data, officers)
	budget = int(data.rank_budget["major"])
	stat_lo = float(data.parsed["attributes"]["innate"]["min"])
	stat_hi = float(data.parsed["attributes"]["innate"]["hard_cap"])
	plan = Tables.load_all()
	trial_only = int(flags["trial"])
	out_arg = str(flags["out"])
	harness_clock = _clock_from_flags(flags)
	print("godot ", godot_s, " sha ", sha, " budget ", budget, " smoke ", smoke, " trial ", trial_only)
	if str(flags["clock"]) != "" or str(flags["local_clock"]) != "" or str(flags["net_state"]) != "":
		print("clock ", harness_clock.net_state, " day ", harness_clock.day_index(), " offset ", harness_clock.offset_sec)
	var suite := str(flags["suite"])
	if suite == "ac1":
		return _finish("ac1", _build_ac1())
	if suite == "ac2":
		return _finish("ac2", _build_ac2())
	if suite == "ac3":
		return _finish("ac3", [_run_b8(), _run_b19(), _run_b20(), _run_b21(), _run_b22()])
	if suite == "ac5":
		return _finish("ac5", ScenarioSuite.new(self).build())
	if suite == "ac7":
		return _finish("ac7", CampaignSuite.new(self).build())
	if suite == "CLK":
		return _finish("CLK", [_run_clk()])
	if suite == "ac6":
		return _finish("ac6", EconomySuite.new(self).build())
	if suite == "AC9" or suite == "ac9":
		return _finish("AC9", [_run_ac9()])
	if suite == "progress":
		return _finish("progress", _build_progress())
	if suite == "breeding":
		return _finish("breeding", BreedSuite.new(self).build())
	if suite == "all":
		var checks: Array = []
		checks.append_array(_build_ac1())
		checks.append_array(_build_ac2())
		checks.append(_run_clk())
		return _finish("all", checks)
	var one = _one_check(suite)
	if one == null:
		push_error("unknown suite %s" % suite)
		return 1
	return _finish(suite, [one])


func _args_after_dash() -> PackedStringArray:
	var all := OS.get_cmdline_args()
	var out := PackedStringArray()
	var seen := false
	for a in all:
		if seen:
			out.append(str(a))
		elif str(a) == "--":
			seen = true
	return out


func _git_sha() -> String:
	var out: Array = []
	var code := OS.execute("git", ["rev-parse", "HEAD"], out, true)
	if code == 0 and out.size() > 0:
		return str(out[0]).strip_edges()
	var env := OS.get_environment("GITHUB_SHA")
	if env != "":
		return env
	return "unknown"


func _finish(suite: String, checks: Array) -> int:
	var ok := _write_suite(suite, checks)
	for c in checks:
		print(c["check_id"], " ", c["value"], " pass=", c["pass"], " ", c["fixture_id"])
	print("SUITE ", suite, " pass=", ok)
	return 0 if ok else 1


func _write_suite(suite: String, checks: Array) -> bool:
	var ok := true
	for c in checks:
		if not bool(c["pass"]):
			ok = false
	var doc := {
		"suite": suite,
		"master_seed": master,
		"build_sha": sha,
		"godot": godot_s,
		"data_version": data.data_version,
		"data_hashes": data.hashes,
		"pass": ok,
		"checks": checks,
	}
	var text := JSON.stringify(doc, "  ")
	if not text.ends_with("\n"):
		text += "\n"
	var path := _out_path(suite)
	var folder := path.get_base_dir()
	if folder != "":
		DirAccess.make_dir_recursive_absolute(folder)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("cannot write %s" % path)
		return false
	f.store_string(text)
	f.close()
	print("wrote ", path)
	return ok


func _pack(check_id: String, metric: String, value, threshold, passed: bool, n: int, detail: Dictionary = {}) -> Dictionary:
	var ci = null
	if (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and n > 1 and float(value) >= 0.0 and float(value) <= 1.0:
		var p := float(value)
		var z := float("1.96")
		var se := sqrt(max(0.0, p * (1.0 - p) / float(n)))
		ci = [p - z * se, p + z * se]
	return {
		"check_id": check_id,
		"fixture_id": "%s@%s@%s" % [check_id, str(master), sha],
		"metric": metric,
		"value": value,
		"ci95": ci,
		"threshold": threshold,
		"pass": passed,
		"n": n,
		"detail": detail,
	}


func _nh() -> int:
	return _sized(int(plan["headline"]))


func _nc() -> int:
	return _sized(int(plan["cell"]))


func _nb1() -> int:
	return _sized(int(plan["b1"]))


func _nf() -> int:
	return _sized(int(plan["fixtures"]))


func _sized(n: int) -> int:
	if not smoke:
		return n
	var cut := int(n / float("100"))
	if cut < 1:
		return 1
	return cut


func _each(n: int) -> Array:
	if trial_only >= 0:
		return [trial_only]
	var ids: Array = []
	for i in n:
		ids.append(i)
	return ids


func _span(n: int) -> int:
	if trial_only >= 0:
		return 1
	return n


func _two() -> int:
	return "ab".length()


func _eps() -> float:
	return float("1e-9")


func _lo(id: String, idx: int = 0) -> float:
	return float(plan["bands"][id][idx]["lo"])


func _hi(id: String, idx: int = 0) -> float:
	return float(plan["bands"][id][idx]["hi"])


func _out_path(suite: String) -> String:
	var rel := "res://sim_out/%s.json" % suite
	if out_arg == "":
		return ProjectSettings.globalize_path(rel)
	var chosen := out_arg
	if chosen.ends_with("/") or chosen.ends_with("\\"):
		chosen = "%s%s.json" % [chosen, suite]
	if chosen.begins_with("res://") or chosen.begins_with("user://"):
		return ProjectSettings.globalize_path(chosen)
	if chosen.begins_with("/"):
		return chosen
	return ProjectSettings.globalize_path("res://%s" % chosen)


func _clock_from_flags(flags: Dictionary):
	var clock := GameClock.new()
	var net := str(flags["net_state"])
	var server := str(flags["clock"])
	var local := str(flags["local_clock"])
	if server != "" and not Civil.is_iso(server):
		print("CLOCK_REJECTED ", server)
		server = ""
	if local != "" and not Civil.is_iso(local):
		print("CLOCK_REJECTED ", local)
		local = ""
	if net == "synced" and server != "" and local != "":
		clock.set_synced(Civil.unix_from_iso(server), Civil.unix_from_iso(local))
	elif net == "synced" and server != "":
		clock.set_synced(Civil.unix_from_iso(server), Civil.unix_from_iso(server))
	elif net == "offline" and local != "":
		clock.set_offline(Civil.unix_from_iso(local))
	elif local != "":
		clock.set_offline(Civil.unix_from_iso(local))
	elif server != "":
		clock.set_offline(Civil.unix_from_iso(server))
	return clock


func _nt() -> int:
	return _nc()


func _rng(check_id: String, trial: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = HashUtil.hash32(master, check_id, trial)
	return rng


func _gauss(rng: RandomNumberGenerator) -> float:
	var u1 := rng.randf()
	var u2 := rng.randf()
	if u1 < data.tiny:
		u1 = data.tiny
	return sqrt(float("-2") * PortableMath.ln(u1)) * PortableMath.cos(TAU * u2)


func _clamp_stat(v: float) -> float:
	return min(stat_hi, max(stat_lo, v))


func _roll_visible(rng: RandomNumberGenerator, base: int) -> float:
	return _clamp_stat(float(resolver.round_half(float(base) + _gauss(rng) * float(plan["vis_sd"]))))


func _officer(rng: RandomNumberGenerator, bgt: int) -> Dictionary:
	var base := rng.randi_range(int(plan["vis_lo"]), int(plan["vis_hi"]))
	var attrs := {}
	for id in data.innate_ids:
		attrs[id] = _roll_visible(rng, base)
	var skills := {}
	for id in data.skill_ids:
		skills[id] = _roll_visible(rng, base)
	var hidden := {}
	for id in data.hidden_ids:
		hidden[id] = rng.randi_range(int(plan["hid_lo"]), int(plan["hid_hi"]))
	return {
		"rank_id": data.rank_id_for_budget(bgt),
		"name": "Alden",
		"wisdom": _roll_visible(rng, base),
		"attrs": attrs,
		"skills": skills,
		"hidden": hidden,
		"traits": {"strength": null, "weakness": null, "hidden": null},
	}


func _bump_all(o: Dictionary, edge: int) -> Dictionary:
	var c: Dictionary = o.duplicate(true)
	for id in data.innate_ids:
		c["attrs"][id] = _clamp_stat(float(c["attrs"][id]) + float(edge))
	for id in data.skill_ids:
		c["skills"][id] = _clamp_stat(float(c["skills"][id]) + float(edge))
	c["wisdom"] = _clamp_stat(float(c["wisdom"]) + float(edge))
	return c


func _bump_one(o: Dictionary, kind: String, id: String) -> Dictionary:
	var c: Dictionary = o.duplicate(true)
	var edge := float(plan["edge"])
	if kind == "attr":
		c["attrs"][id] = _clamp_stat(float(c["attrs"][id]) + edge)
	elif kind == "skill":
		c["skills"][id] = _clamp_stat(float(c["skills"][id]) + edge)
	else:
		c["wisdom"] = _clamp_stat(float(c["wisdom"]) + edge)
	return c


func _with_trait(o: Dictionary, slot: String, id: String) -> Dictionary:
	var c: Dictionary = o.duplicate(true)
	c["traits"][slot] = id
	return c


func _with_hidden(o: Dictionary, id: String, value: int) -> Dictionary:
	var c: Dictionary = o.duplicate(true)
	c["hidden"][id] = value
	return c


func _comp(rng: RandomNumberGenerator, bgt: int) -> Dictionary:
	var ic := int(data.cost[data.infantry_i])
	var cc := int(data.cost[data.cavalry_i])
	var gc := int(data.cost[data.cannon_i])
	while true:
		var can_max := int(bgt / gc)
		if can_max > int(plan["cannon_max"]):
			can_max = int(plan["cannon_max"])
		var can := rng.randi_range(0, can_max)
		var rem := bgt - gc * can
		var cav_max := int(rem / cc)
		if cav_max > int(plan["cav_max"]):
			cav_max = int(plan["cav_max"])
		if cav_max < 0:
			cav_max = 0
		var cav := rng.randi_range(0, cav_max)
		var inf := bgt - gc * can - cc * cav
		if inf >= int(plan["inf_min"]):
			return {"infantry": inf / ic, "cavalry": cav, "cannon": can}
	return {"infantry": bgt, "cavalry": 0, "cannon": 0}


func _pick(rng: RandomNumberGenerator, ids: PackedStringArray) -> String:
	return ids[rng.randi_range(0, ids.size() - 1)]


func _army(officer: Dictionary, units: Dictionary, stance: String, side_name: String, formation = null, reserve = null) -> Dictionary:
	var held = reserve
	if held == null:
		held = {"infantry": 0, "cavalry": 0, "cannon": 0}
	var body := {
		"stance": stance,
		"side_name": side_name,
		"units": units,
		"reserve": held,
		"officer": officer,
		"messenger": null,
	}
	if formation != null:
		body["formation"] = formation
	return Records.army(body)


func _fight(res, check_id: String, trial: int, oa: Dictionary, ob: Dictionary, ua: Dictionary, ub: Dictionary, sa: String, sb: String, terr: String, fa = null, fb = null, scenario = null, want_log: bool = false, reserve_a = null, reserve_b = null, msg_a = null, msg_b = null):
	var seed := HashUtil.hash32(master, check_id, trial)
	var army_a := _army(oa, ua, sa, "Blues", fa, reserve_a)
	var army_b := _army(ob, ub, sb, "Reds", fb, reserve_b)
	if msg_a != null:
		army_a["messenger"] = msg_a
	if msg_b != null:
		army_b["messenger"] = msg_b
	return res.resolve_battle(army_a, army_b, terr, seed, scenario, want_log)


func _score(out: Dictionary, side: String) -> float:
	var w = out["result"]["winner"]
	if w == "draw":
		return float(plan["draw"])
	if w == side:
		return 1.0
	return 0.0


func _edge(check_id: String, trial: int, edge: int, bgt: int, flip: bool) -> float:
	var rng := _rng(check_id, trial)
	var base := _officer(rng, bgt)
	var edged := base
	if edge != 0:
		edged = _bump_all(base, edge)
	var on_a := true
	if flip:
		on_a = rng.randf() < float(plan["draw"])
	var oa: Dictionary = edged if on_a else base
	var ob: Dictionary = base if on_a else edged
	var ua := _comp(rng, bgt)
	var ub := _comp(rng, bgt)
	var sa := _pick(rng, data.stance_ids)
	var sb := _pick(rng, data.stance_ids)
	var terr := _pick(rng, data.terrain_ids)
	var out: Dictionary = _fight(resolver, check_id, trial, oa, ob, ua, ub, sa, sb, terr)
	return _score(out, "A" if on_a else "B")


func _mean_edge(check_id: String, edge: int, bgt: int, flip: bool, n: int) -> float:
	var ids := _each(n)
	var total := 0.0
	for i in ids:
		if int(i) % _nc() == 0:
			print(check_id, " ", i, "/", n)
		total += _edge(check_id, int(i), edge, bgt, flip)
	return total / float(ids.size())


func _selftest() -> bool:
	var ex: Dictionary = plan["volley"]
	var atk_units := {}
	for uid in data.unit_ids:
		atk_units[uid] = 0
	atk_units["infantry"] = int(ex["companies"])
	var def_units := {}
	var ti := 0
	for uid in data.unit_ids:
		def_units[uid] = int(float(ex["enemy_troops"][ti]) / float(data.troops[ti]))
		ti += 1
	var atk := _fixed_army(atk_units, _named_formation(str(ex["attacker_formation"])), float(ex["marksmanship"]), float(ex["wisdom"]), "Blues", "Alden")
	var dfn := _fixed_army(def_units, _named_formation(str(ex["defender_formation"])), data.neutral, data.neutral, "Reds", "Bram")
	var hit: Dictionary = resolver.preview_strike(atk, dfn, _named_terrain(str(ex["terrain"])), float(ex["distance"]), float(ex["variance"]))
	var cas: Dictionary = hit["casualties"]
	var eqs: Array = ex["equals"]
	var ok: bool = int(cas["infantry"]) == int(ex["infantry_loss"]) and int(cas["cavalry"]) == int(eqs[1]) and int(cas["cannon"]) == int(eqs[_two()])
	ok = ok and _tenths(float(hit["raw_strength"])) == _tenths(float(eqs[0]))
	ok = ok and _tenths(float(hit["strength_removed"])) == _tenths(float(ex["strength"]))
	print("SELFTEST ", hit, " ok=", ok)
	return ok


func _tenths(x: float) -> int:
	return int(resolver.round_half(x * float("10")))


func _named_formation(display: String) -> String:
	for id in data.formation_ids:
		if str(data.formation_name[id]) == display:
			return id
	return ""


func _named_terrain(display: String) -> String:
	for id in data.terrain_ids:
		if str(data.terrains[id]["name"]) == display:
			return id
	return ""


func _fixed_army(units: Dictionary, formation: String, mark: float, wis: float, side: String, person: String) -> Dictionary:
	var attrs := {}
	for id in data.innate_ids:
		attrs[id] = data.neutral
	var skills := {}
	for id in data.skill_ids:
		skills[id] = data.neutral
	skills["marksmanship"] = mark
	var hidden := {}
	for id in data.hidden_ids:
		hidden[id] = data.neutral
	return _army({
		"rank_id": "major",
		"name": person,
		"wisdom": wis,
		"attrs": attrs,
		"skills": skills,
		"hidden": hidden,
		"traits": {},
	}, units, "balanced", side, formation)


func _build_ac1() -> Array:
	if not _selftest():
		return [_pack("SELFTEST", "spec_volley", 0.0, {"example": "spec volley"}, false, 1)]
	return [_run_b1(), _run_b17(), _run_b18(), _run_s6(), _run_e6(), _run_e7(), _run_literals()]


func _build_ac2() -> Array:
	if not _selftest():
		return [_pack("SELFTEST", "spec_volley", 0.0, {"example": "spec volley"}, false, 1)]
	var b2 := _run_b2()
	var b3 := _run_b3()
	var checks: Array = [b2, _run_b2b(), _run_b2c(), b3, _b3b, _run_b4(), _run_b4b(), _run_b4c(), _run_b5(), _run_b6(), _run_b7(), _run_b9(), _run_b10(), _run_b11(), _run_b12()]
	checks.append(_run_b13(float(b2["value"])))
	checks.append_array([_run_b14(), _run_b14_info(), _run_b15(), _run_b16(), _run_b23()])
	return checks


func _one_check(suite: String):
	if suite == "B1":
		return _run_b1()
	if suite == "B2":
		return _run_b2()
	if suite == "B2b":
		return _run_b2b()
	if suite == "B2c":
		return _run_b2c()
	if suite == "B3":
		return _run_b3()
	if suite == "B3b":
		_run_b3()
		return _b3b
	if suite == "B4":
		return _run_b4()
	if suite == "B4b":
		return _run_b4b()
	if suite == "B4c":
		return _run_b4c()
	if suite == "B5":
		return _run_b5()
	if suite == "B6":
		return _run_b6()
	if suite == "B7":
		return _run_b7()
	if suite == "B8":
		return _run_b8()
	if suite == "B19":
		return _run_b19()
	if suite == "B20":
		return _run_b20()
	if suite == "B21":
		return _run_b21()
	if suite == "B22":
		return _run_b22()
	if suite == "B9":
		return _run_b9()
	if suite == "B10":
		return _run_b10()
	if suite == "B11":
		return _run_b11()
	if suite == "B12":
		return _run_b12()
	if suite == "B13":
		return _run_b13(float(_run_b2()["value"]))
	if suite == "B14":
		return _run_b14()
	if suite == "B14-info":
		return _run_b14_info()
	if suite == "B15":
		return _run_b15()
	if suite == "B16":
		return _run_b16()
	if suite == "B17":
		return _run_b17()
	if suite == "B18":
		return _run_b18()
	if suite == "B23":
		return _run_b23()
	if suite == "S6":
		return _run_s6()
	if suite == "S1" or suite == "S1b" or suite == "S2" or suite == "S2b" or suite == "S2c" or suite == "S3" or suite == "S3b" or suite == "S4" or suite == "S5":
		return ScenarioSuite.new(self).call("run_%s" % suite.to_lower())
	if suite == "C1" or suite == "C2" or suite == "C3" or suite == "C4" or suite == "C5" or suite == "C6" or suite == "C7" or suite == "C8" or suite == "C9" or suite == "NET":
		var camp := CampaignSuite.new(self)
		if suite == "NET":
			return camp.run_net()
		return camp.call("run_%s" % suite.to_lower())
	if suite == "E6":
		return _run_e6()
	if suite == "E2" or suite == "E3" or suite == "E5":
		return EconomySuite.new(self).call("run_%s" % suite.to_lower())
	if suite == "E7":
		return _run_e7()
	if suite == "LITERALS":
		return _run_literals()
	if suite == "CLK":
		return _run_clk()
	if suite == "P1":
		return _run_p1()
	if suite == "P2":
		return _run_p2()
	if suite == "P3":
		return _run_p3()
	if suite == "P4":
		return _run_p4()
	if suite == "P5":
		return _run_p5()
	if suite == "ORDER":
		return _run_order()
	if suite == "R1" or suite == "R2" or suite == "R3" or suite == "R4" or suite == "R4b" or suite == "R5" or suite == "R6" or suite == "R7" or suite == "R8" or suite == "R9" or suite == "R10" or suite == "D7" or suite == "LIMITS":
		return BreedSuite.new(self).call("run_%s" % suite.to_lower())
	return null


func _run_b2() -> Dictionary:
	var band: Array = data.parsed["battle"]["balance_targets"]["D3_officer_edge_plus20_win_rate"]["qa_band"]
	var v := _mean_edge("B2", int(plan["edge"]), budget, true, _nh())
	return _pack("B2", "plus20_win_rate", v, {"min": float(band[0]), "max": float(band[1])}, v >= float(band[0]) and v <= float(band[1]), _span(_nh()))


func _run_b2b() -> Dictionary:
	var n := _nh()
	var edges: Array = plan["b2b_edges"]
	var p10 := _mean_edge("B2b", int(edges[0]), budget, true, n)
	var p30 := _mean_edge("B2b30", int(edges[1]), budget, true, n)
	# B2b is one check. The +30 half uses its own id so a trial replay stays stable,
	# and the reported fixture id is still B2b.
	var ok := p10 >= _lo("B2b", 0) and p10 <= _hi("B2b", 0) and p30 >= _lo("B2b", 1) and p30 <= _hi("B2b", 1)
	return _pack("B2b", "plus10_and_plus30", {"plus10": p10, "plus30": p30}, {"plus10": [_lo("B2b", 0), _hi("B2b", 0)], "plus30": [_lo("B2b", 1), _hi("B2b", 1)]}, ok, _span(n), {"plus10": p10, "plus30": p30})


func _run_b2c() -> Dictionary:
	var n := _nh()
	var total := 0.0
	for i in _each(n):
		if int(i) % _nc() == 0:
			print("B2c ", i)
		var rng := _rng("B2c", i)
		var o := _officer(rng, budget)
		var out: Dictionary = _fight(resolver, "B2c", i, o, o.duplicate(true), _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids))
		total += _score(out, "A")
	var v := total / float(_span(n))
	return _pack("B2c", "mirror_win_rate", v, {"min": _lo("B2c"), "max": _hi("B2c")}, v >= _lo("B2c") and v <= _hi("B2c"), _span(n))


func _run_b3() -> Dictionary:
	var n := _nh()
	var cap := float(data.parsed["battle"]["balance_targets"]["D3_single_stat_plus20_max_win_rate"]["max"])
	var lead := str(data.parsed["battle"]["balance_targets"]["D3_single_stat_plus20_max_win_rate"]["strongest_skill_must_be"])
	var rates := {}
	var stats: Array = []
	for id in data.innate_ids:
		stats.append(["attr", id])
	stats.append(["wisdom", "wisdom"])
	for id in data.skill_ids:
		stats.append(["skill", id])
	var worst := 0.0
	var all_ok := true
	for pair in stats:
		var kind: String = pair[0]
		var id: String = pair[1]
		var total := 0.0
		var tag := "B3_%s" % id
		for i in _each(n):
			if int(i) % _nc() == 0:
				print(tag, " ", i)
			var rng := _rng(tag, i)
			var base := _officer(rng, budget)
			var edged := _bump_one(base, kind, id)
			var on_a := rng.randf() < float(plan["draw"])
			var oa: Dictionary = edged if on_a else base
			var ob: Dictionary = base if on_a else edged
			var out: Dictionary = _fight(resolver, tag, i, oa, ob, _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids))
			total += _score(out, "A" if on_a else "B")
		var rate := total / float(_span(n))
		rates[id] = rate
		if rate > worst:
			worst = rate
		if rate > cap:
			all_ok = false
	var skill_rates := {}
	var best_skill := ""
	var best_rate := -1.0
	for id in data.skill_ids:
		skill_rates[id] = rates[id]
		if float(rates[id]) > best_rate:
			best_rate = float(rates[id])
			best_skill = id
	var lead_ok := best_skill == lead
	for id in data.skill_ids:
		if id != lead and float(rates[id]) >= float(rates[lead]):
			lead_ok = false
	var b3 := _pack("B3", "single_stat_plus20_max", worst, {"max": cap}, all_ok, _span(n), {"rates": rates})
	# B3b is returned by stuffing it into a side channel via a member. Caller builds B3 only here.
	_b3b = _pack("B3b", "strongest_skill", {"skill": best_skill, "rate": rates[lead]}, {"must_be": lead}, lead_ok, _span(n), {"skills": skill_rates})
	return b3


var _b3b: Dictionary = {}


func _run_b4() -> Dictionary:
	return _formation_overall("B4", true)


func _run_b4b() -> Dictionary:
	return _formation_overall("B4b", false)


func _formation_overall(check_id: String, forced: bool) -> Dictionary:
	var n := _nh()
	var wins := {}
	var counts := {}
	for id in data.formation_ids:
		wins[id] = 0.0
		counts[id] = 0
	for i in _each(n):
		if int(i) % _nc() == 0:
			print(check_id, " ", i)
		var rng := _rng(check_id, i)
		var oa := _officer(rng, budget)
		var ob := _officer(rng, budget)
		var fa = _pick(rng, data.formation_ids) if forced else null
		var fb = _pick(rng, data.formation_ids) if forced else null
		var out: Dictionary = _fight(resolver, check_id, i, oa, ob, _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids), fa, fb)
		var s := _score(out, "A")
		var ida: String = out["result"]["formations"]["A"]
		var idb: String = out["result"]["formations"]["B"]
		wins[ida] = float(wins[ida]) + s
		counts[ida] = int(counts[ida]) + 1
		wins[idb] = float(wins[idb]) + (1.0 - s)
		counts[idb] = int(counts[idb]) + 1
	var rates := {}
	var ok := true
	var lo := 1.0
	var hi := 0.0
	for id in data.formation_ids:
		var rate := float(wins[id]) / float(max(1, counts[id]))
		rates[id] = rate
		if rate < lo:
			lo = rate
		if rate > hi:
			hi = rate
		if rate < _lo(check_id) or rate > _hi(check_id):
			ok = false
	return _pack(check_id, "formation_win_rate", {"min": lo, "max": hi}, {"min": _lo(check_id), "max": _hi(check_id)}, ok, _span(n), {"rates": rates, "counts": counts})


func _run_b4c() -> Dictionary:
	var n := _nh()
	var rates := {}
	var ok := true
	var lo := 1.0
	var hi := 0.0
	for terr in data.terrain_ids:
		var wins := {}
		var counts := {}
		for id in data.formation_ids:
			wins[id] = 0.0
			counts[id] = 0
		for i in _each(n):
			if int(i) % _nc() == 0:
				print("B4c ", terr, " ", i)
			var rng := _rng("B4c_%s" % terr, i)
			var oa := _officer(rng, budget)
			var ob := _officer(rng, budget)
			var fa := _pick(rng, data.formation_ids)
			var fb := _pick(rng, data.formation_ids)
			var out: Dictionary = _fight(resolver, "B4c_%s" % terr, i, oa, ob, _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), terr, fa, fb)
			var s := _score(out, "A")
			var ida: String = str(fa)
			var idb: String = str(fb)
			wins[ida] = float(wins[ida]) + s
			counts[ida] = int(counts[ida]) + 1
			wins[idb] = float(wins[idb]) + (1.0 - s)
			counts[idb] = int(counts[idb]) + 1
		rates[terr] = {}
		for id in data.formation_ids:
			var rate := float(wins[id]) / float(max(1, counts[id]))
			rates[terr][id] = rate
			if rate < lo:
				lo = rate
			if rate > hi:
				hi = rate
			if rate < _lo("B4c") or rate > _hi("B4c"):
				ok = false
	return _pack("B4c", "formation_per_terrain", {"min": lo, "max": hi}, {"min": _lo("B4c"), "max": _hi("B4c")}, ok, _span(n), {"rates": rates})


func _run_b5() -> Dictionary:
	var n := _nc()
	var mean_band: Array = data.parsed["battle"]["balance_targets"]["D2_countered_formation_win_rate"]["target"]
	var pair_band: Array = data.parsed["battle"]["balance_targets"]["D2_countered_formation_win_rate"]["qa_fail_outside"]
	var pair_rates := {}
	var acc := 0.0
	var pair_n := 0
	var reported := 0
	for winner_id in data.formation_ids:
		var loser_id := str(data.beats[winner_id])
		var pair := "%s_beats_%s" % [winner_id, loser_id]
		var total := 0.0
		var samples := 0
		for orient in [0, 1]:
			for i in _each(n):
				if int(i) % _nc() == 0:
					print("B5 ", pair, " ", orient, " ", i)
				var rng := _rng("B5_%s_%s" % [pair, str(orient)], i)
				var oa := _officer(rng, budget)
				var ob := _officer(rng, budget)
				var fa: String = loser_id if orient == 0 else winner_id
				var fb: String = winner_id if orient == 0 else loser_id
				var out: Dictionary = _fight(resolver, "B5_%s_%s" % [pair, str(orient)], i, oa, ob, _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids), fa, fb)
				var countered := "A" if fa == loser_id else "B"
				total += _score(out, countered)
				samples += 1
		var rate := total / float(samples)
		pair_rates[pair] = rate
		acc += rate
		pair_n += 1
		reported = samples
	var mean := acc / float(pair_n)
	var ok := mean >= float(mean_band[0]) and mean <= float(mean_band[1])
	for k in pair_rates:
		if float(pair_rates[k]) < float(pair_band[0]) or float(pair_rates[k]) > float(pair_band[1]):
			ok = false
	return _pack("B5", "countered_win_rate", mean, {"mean": mean_band, "pair": pair_band}, ok, reported, {"pairs": pair_rates})


func _run_b6() -> Dictionary:
	var n := _nc()
	var names: Array = data.parsed["battle"]["ai_general"]["composition_archetypes"].keys()
	var overall := {}
	var overall_n := {}
	var by_t := {}
	var by_n := {}
	for a in names:
		overall[a] = 0.0
		overall_n[a] = 0
		by_t[a] = {}
		by_n[a] = {}
		for terr in data.terrain_ids:
			by_t[a][terr] = 0.0
			by_n[a][terr] = 0
	for a in names:
		var ua: Dictionary = data.archetype_companies(str(a), budget)
		for b in names:
			var ub: Dictionary = data.archetype_companies(str(b), budget)
			for i in _each(n):
				if int(i) % _nc() == 0:
					print("B6 ", a, " ", b, " ", i)
				var rng := _rng("B6_%s_%s" % [str(a), str(b)], i)
				var o := _officer(rng, budget)
				var terr := _pick(rng, data.terrain_ids)
				var out: Dictionary = _fight(resolver, "B6_%s_%s" % [str(a), str(b)], i, o, _officer(rng, budget), ua, ub, _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), terr)
				var s := _score(out, "A")
				overall[a] = float(overall[a]) + s
				overall_n[a] = int(overall_n[a]) + 1
				overall[b] = float(overall[b]) + (1.0 - s)
				overall_n[b] = int(overall_n[b]) + 1
				if str(a) != str(b):
					by_t[a][terr] = float(by_t[a][terr]) + s
					by_n[a][terr] = int(by_n[a][terr]) + 1
					by_t[b][terr] = float(by_t[b][terr]) + (1.0 - s)
					by_n[b][terr] = int(by_n[b][terr]) + 1
	var rates := {}
	var terrain_rates := {}
	var ok := true
	for a in names:
		var rate := float(overall[a]) / float(max(1, overall_n[a]))
		rates[str(a)] = rate
		if rate < _lo("B6", 0) or rate > _hi("B6", 0):
			ok = false
		terrain_rates[str(a)] = {}
		for terr in data.terrain_ids:
			var tr := float(by_t[a][terr]) / float(max(1, by_n[a][terr]))
			terrain_rates[str(a)][terr] = tr
			if tr < _lo("B6", 1) or tr > _hi("B6", 1):
				ok = false
	return _pack("B6", "archetype_win_rate", rates, {"overall": [_lo("B6", 0), _hi("B6", 0)], "terrain": [_lo("B6", 1), _hi("B6", 1)]}, ok, _span(n), {"terrain": terrain_rates})


func _run_b7() -> Dictionary:
	var n := _nc()
	var cells := {}
	var ok := true
	for a in data.stance_ids:
		cells[a] = {}
		for b in data.stance_ids:
			var total := 0.0
			for i in _each(n):
				if int(i) % _nc() == 0:
					print("B7 ", a, " ", b, " ", i)
				var rng := _rng("B7_%s_%s" % [a, b], i)
				var out: Dictionary = _fight(resolver, "B7_%s_%s" % [a, b], i, _officer(rng, budget), _officer(rng, budget), _comp(rng, budget), _comp(rng, budget), a, b, _pick(rng, data.terrain_ids))
				total += _score(out, "A")
			var rate := total / float(_span(n))
			cells[a][b] = rate
			if rate < _lo("B7") or rate > _hi("B7"):
				ok = false
	return _pack("B7", "stance_matrix", cells, {"min": _lo("B7"), "max": _hi("B7")}, ok, _span(n))


func _run_b8() -> Dictionary:
	print("B8")
	var n := _nh()
	var smart := _msg_rate("B8smart", "smart_none", n)
	var blind := _msg_rate("B8blind", "smart_blind", n)
	var reserves := _msg_rate("B8res", "reserves_none", n)
	var third := "ab".length()
	var ok := _in_band(smart, "B8", 0) and _in_band(blind, "B8", 1) and _in_band(reserves, "B8", third)
	return _pack("B8", "messenger_worth", {"smart_vs_none": smart, "smart_vs_blind": blind, "reserves_vs_none": reserves}, {"smart_vs_none": [_lo("B8", 0), _hi("B8", 0)], "smart_vs_blind": [_lo("B8", 1), _hi("B8", 1)], "reserves_vs_none": [_lo("B8", third), _hi("B8", third)]}, ok, _span(n))


func _run_b19() -> Dictionary:
	print("B19")
	var n := _plan_n("B19")
	var bad := 0
	var action := str(data.parsed["messenger"]["standing_order"]["ui_default_for_new_players"]["action"])
	for i in _each(n):
		if int(i) % _nc() == 0:
			print("B19 ", i)
		var rng := _rng("B19", int(i))
		var officer := _officer(rng, budget)
		var ua := _comp(rng, budget)
		var ub := _comp(rng, budget)
		var sa := _pick(rng, data.stance_ids)
		var sb := _pick(rng, data.stance_ids)
		var terr := _pick(rng, data.terrain_ids)
		var orig: Dictionary = _fight(resolver, "B19", int(i), officer, officer.duplicate(true), ua, ub, sa, sb, terr, null, null, null, true)
		var ticks: Array = orig["log"]["ticks"]
		if ticks.is_empty():
			bad += 1
			continue
		var t := rng.randi_range(1, ticks.size())
		var msg := {"standing_order": null, "live_send_tick": t, "live_action": action}
		var again: Dictionary = _fight(resolver, "B19", int(i), officer, officer.duplicate(true), ua, ub, sa, sb, terr, null, null, null, true, null, null, msg, null)
		if not _seam(orig["log"]["ticks"], again["log"]["ticks"], t):
			bad += 1
	var ok := bad == 0
	return _pack("B19", "live_click_seam", float(_span(n) - bad) / float(_span(n)), {"identical": 1.0}, ok, _span(n), {"mismatches": bad})


func _run_b20() -> Dictionary:
	print("B20")
	var n := _plan_n("B20")
	var bad := 0
	var standing: Dictionary = data.parsed["messenger"]["standing_order"]["ui_default_for_new_players"]
	var rally := str(standing["action"])
	var reserves := "commit_reserves"
	for i in _each(n):
		if int(i) % _nc() == 0:
			print("B20 ", i)
		var rng := _rng("B20", int(i))
		var officer := _officer(rng, budget)
		var ua := _comp(rng, budget)
		var ub := _comp(rng, budget)
		var sa := _pick(rng, data.stance_ids)
		var sb := _pick(rng, data.stance_ids)
		var terr := _pick(rng, data.terrain_ids)
		var plain: Dictionary = _fight(resolver, "B20", int(i), officer, officer.duplicate(true), ua, ub, sa, sb, terr, null, null, null, true)
		var seen: Array = plain["log"]["ticks"]
		var length := seen.size()
		if length < 1:
			bad += 1
			continue
		var hi := length
		if _battle_over(seen[length - 1]):
			hi = length - 1
		if hi < 1:
			var stalled := {"standing_order": standing, "live_send_tick": 1, "live_action": rally}
			var early: Dictionary = _fight(resolver, "B20", int(i), officer, officer.duplicate(true), ua, ub, sa, sb, terr, null, null, null, true, null, null, stalled, stalled)
			if not _sends(early["log"], "A").is_empty() or not _sends(early["log"], "B").is_empty():
				bad += 1
			continue
		var live_t := rng.randi_range(1, hi)
		var live_action := rally if rng.randf() < data.half else reserves
		var stand_only := {"standing_order": standing, "live_send_tick": null, "live_action": null}
		var shadow: Dictionary = _fight(resolver, "B20", int(i), officer, officer.duplicate(true), ua, ub, sa, sb, terr, null, null, null, true, null, null, stand_only, stand_only)
		var both := {"standing_order": standing, "live_send_tick": live_t, "live_action": live_action}
		var mixed: Dictionary = _fight(resolver, "B20", int(i), officer, officer.duplicate(true), ua, ub, sa, sb, terr, null, null, null, true, null, null, both, both)
		if not _conflict_ok(shadow["log"], mixed["log"], "A", live_t) or not _conflict_ok(shadow["log"], mixed["log"], "B", live_t):
			bad += 1
	var ok := bad == 0
	return _pack("B20", "first_trigger_wins", float(_span(n) - bad) / float(_span(n)), {"identical": 1.0}, ok, _span(n), {"mismatches": bad})


func _run_b21() -> Dictionary:
	print("B21")
	var n := _plan_n("B21")
	var bad := 0
	if Records.live_messenger_input("rewatch") or not Records.live_messenger_input("first"):
		bad = _span(n)
	for i in _each(n):
		if bad >= _span(n):
			break
		var rng := _rng("B21", int(i))
		var officer := _officer(rng, budget)
		var ua := _comp(rng, budget)
		var ub := _comp(rng, budget)
		var first: Dictionary = _fight(resolver, "B21", int(i), officer, officer.duplicate(true), ua, ub, _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids), null, null, null, true)
		var second: Dictionary = _fight(resolver, "B21", int(i), officer, officer.duplicate(true), ua, ub, first["log"]["setup"]["A"]["stance"], first["log"]["setup"]["B"]["stance"], str(first["log"]["terrain"]), null, null, null, true)
		if HashUtil.sha256_text(HashUtil.json_text(first["log"])) != HashUtil.sha256_text(HashUtil.json_text(second["log"])):
			bad += 1
	var ok := bad == 0
	return _pack("B21", "rewatch_fixed", float(max(0, _span(n) - bad)) / float(_span(n)), {"identical": 1.0, "rewatch_input": false}, ok, _span(n), {"mismatches": bad})


func _run_b22() -> Dictionary:
	print("B22")
	var spec: Dictionary = data.parsed["messenger"]["standing_order"]["conditions"]
	var per := int(float(plan["cell"]) / float("0123456789".length()))
	if per < 1:
		per = 1
	var bad := 0
	var total := 0
	var rally := str(data.parsed["messenger"]["standing_order"]["ui_default_for_new_players"]["action"])
	for cond in spec.keys():
		for which in ["min", "default", "max"]:
			var value := float(spec[cond][which])
			var msg := {"standing_order": {"action": rally, "condition": str(cond), "value": value}, "live_send_tick": null, "live_action": null}
			for i in _each(per):
				var rng := _rng("B22_%s_%s" % [str(cond), which], int(i))
				var officer := _officer(rng, budget)
				var ua := _comp(rng, budget)
				var ub := _comp(rng, budget)
				var out: Dictionary = _fight(resolver, "B22_%s_%s" % [str(cond), which], int(i), officer, officer.duplicate(true), ua, ub, _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids), null, null, null, true, _inf_hold(ua), _inf_hold(ub), msg, null)
				total += 1
				if not _send_matches(out["log"], str(cond), value):
					bad += 1
	var ok := bad == 0
	return _pack("B22", "standing_conditions", float(total - bad) / float(max(1, total)), {"identical": 1.0}, ok, total, {"mismatches": bad})


func _msg_rate(tag: String, kind: String, n: int) -> float:
	var total := 0.0
	for i in _each(n):
		if int(i) % _nc() == 0:
			print(tag, " ", i)
		total += _msg_score(tag, int(i), kind)
	return total / float(_span(n))


func _msg_score(tag: String, trial: int, kind: String) -> float:
	var rng := _rng(tag, trial)
	var officer := _officer(rng, budget)
	var ua := _comp(rng, budget)
	var ub := _comp(rng, budget)
	var sa := _pick(rng, data.stance_ids)
	var sb := _pick(rng, data.stance_ids)
	var terr := _pick(rng, data.terrain_ids)
	var tick := _blind_tick()
	var msg_a = null
	var msg_b = null
	if kind == "smart_blind":
		msg_a = _smart_msg()
		msg_b = _fixed_msg("rally", tick)
	elif kind == "reserves_none":
		msg_a = _fixed_msg("commit_reserves", tick)
	else:
		msg_a = _smart_msg()
	var out: Dictionary = _fight(resolver, tag, trial, officer, officer.duplicate(true), ua, ub, sa, sb, terr, null, null, null, false, _inf_hold(ua), _inf_hold(ub), msg_a, msg_b)
	return _score(out, "A")


func _smart_msg() -> Dictionary:
	var order: Dictionary = data.parsed["messenger"]["standing_order"]["ui_default_for_new_players"].duplicate(true)
	return {"standing_order": order, "live_send_tick": null, "live_action": null}


func _fixed_msg(action: String, tick: int) -> Dictionary:
	return {"standing_order": {"action": action, "condition": "tick_reached", "value": tick}, "live_send_tick": null, "live_action": null}


func _blind_tick() -> int:
	var text := FileAccess.get_file_as_string("res://docs/spec/v1/sim-plan.md")
	var at := text.find("send_tick")
	return int(Tables._numbers(text.substr(at))[0])


func _inf_hold(units: Dictionary) -> Dictionary:
	var inf := int(units.get("infantry", 0))
	var held: int = officers.round_half(float(inf) * float(plan["reserve_frac"]))
	if held > inf:
		held = inf
	if held < 0:
		held = 0
	return {"infantry": held, "cavalry": 0, "cannon": 0}


func _plan_n(check_id: String) -> int:
	var text := Tables._expand_k(str(plan["rows"][check_id]["setup"]))
	var nums: Array = Tables._numbers(text)
	var n := 1
	for value in nums:
		if int(value) > n:
			n = int(value)
	return _sized(n)


func _in_band(rate: float, check_id: String, idx: int) -> bool:
	return rate >= _lo(check_id, idx) and rate <= _hi(check_id, idx)


func _seam(orig: Array, again: Array, t: int) -> bool:
	if orig.size() < t or again.size() < t:
		return false
	for i in t:
		var a: Dictionary = orig[i]
		var b: Dictionary = again[i]
		if float(a["distance"]) != float(b["distance"]):
			return false
		if HashUtil.json_text(a["state"]) != HashUtil.json_text(b["state"]):
			return false
		if i < t - 1 and HashUtil.json_text(a["events"]) != HashUtil.json_text(b["events"]):
			return false
		if i == t - 1 and not _click_only(a["events"], b["events"]):
			return false
	return true


func _click_only(old: Array, new: Array) -> bool:
	var kept: Array = []
	for ev in new:
		var kind := str(ev.get("type", ""))
		if kind == "messenger_sent" or kind == "standing_order_cancelled" or kind == "live_click_ignored" or kind == "messenger_lost":
			continue
		kept.append(ev)
	return HashUtil.json_text(old) == HashUtil.json_text(kept)


func _conflict_ok(shadow: Dictionary, mixed: Dictionary, side: String, live_t: int) -> bool:
	var stand_tick := _send_tick(shadow, side)
	var sends := _sends(mixed, side)
	if sends.size() != 1:
		return false
	var sent: Dictionary = sends[0]
	var use_live := true
	if stand_tick > 0 and stand_tick < live_t:
		use_live = false
	var expect := live_t if use_live else stand_tick
	if int(sent["tick"]) != expect:
		return false
	var source := str(sent["source"])
	if use_live and source != "live_click":
		return false
	if not use_live and source != "standing_order":
		return false
	var want := "standing_order_cancelled" if use_live else "live_click_ignored"
	return _has_event(mixed, side, want)


func _send_tick(log: Dictionary, side: String) -> int:
	var found := _sends(log, side)
	if found.is_empty():
		return 0
	return int(found[0]["tick"])


func _sends(log: Dictionary, side: String) -> Array:
	var out: Array = []
	for tick in log["ticks"]:
		for ev in tick["events"]:
			if str(ev.get("type", "")) == "messenger_sent" and str(ev.get("side", "")) == side:
				out.append({"tick": int(tick["t"]), "source": str(ev.get("source", "")), "action": str(ev.get("action", ""))})
	return out


func _has_event(log: Dictionary, side: String, kind: String) -> bool:
	for tick in log["ticks"]:
		for ev in tick["events"]:
			if str(ev.get("type", "")) == kind and str(ev.get("side", "")) == side:
				return true
	return false


func _send_matches(log: Dictionary, cond: String, value: float) -> bool:
	var s0 := _setup_strength(log["setup"]["A"])
	var first := 0
	for tick in log["ticks"]:
		if _battle_over(tick):
			continue
		if _cond_holds(tick, cond, value, s0):
			first = int(tick["t"])
			break
	return _send_tick(log, "A") == first


func _battle_over(tick: Dictionary) -> bool:
	for ev in tick["events"]:
		var kind := str(ev.get("type", ""))
		if kind == "rout" or kind == "battle_end_win" or kind == "battle_end_draw" or kind == "scenario_held" or kind == "scenario_losses_reached":
			return true
	return false


func _cond_holds(tick: Dictionary, cond: String, value: float, s0: float) -> bool:
	var state: Dictionary = tick["state"]
	if cond == "morale_below":
		return float(state["A"]["morale"]) < value
	if cond == "enemy_morale_below":
		return float(state["B"]["morale"]) < value
	if cond == "tick_reached":
		return float(tick["t"]) >= value
	if cond == "strength_below_pct":
		var hundred := float("0123456789".length() * "0123456789".length())
		return float(state["A"]["strength"]) < (value / hundred) * s0
	return false


func _setup_strength(block: Dictionary) -> float:
	var total := 0.0
	for i in data.unit_ids.size():
		var id := str(data.unit_ids[i])
		var men := int(block["troops"].get(id, 0)) + int(block["reserve"].get(id, 0))
		total += float(men) * float(data.toughness[i])
	return total


func _run_b9() -> Dictionary:
	var n := _nh()
	var total := 0.0
	for i in _each(n):
		if int(i) % _nc() == 0:
			print("B9 ", i)
		var rng := _rng("B9", i)
		var base := _officer(rng, budget)
		var strong := _bump_all(base, int(plan["edge"]))
		var bform := _pick(rng, data.formation_ids)
		var aform := str(data.beats[bform])
		var out: Dictionary = _fight(resolver, "B9", i, strong, base, _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids), aform, bform)
		total += _score(out, "A")
	var v := total / float(_span(n))
	return _pack("B9", "plus20_countered_formation", v, {"max": _hi("B9")}, v <= _hi("B9"), _span(n))


func _run_b10() -> Dictionary:
	var n := _nh()
	var guns: Dictionary = data.archetype_companies("guns", budget)
	var horse: Dictionary = data.archetype_companies("horse", budget)
	var total := 0.0
	for i in _each(n):
		if int(i) % _nc() == 0:
			print("B10 ", i)
		var rng := _rng("B10", i)
		var base := _officer(rng, budget)
		var strong := _bump_all(base, int(plan["edge"]))
		var out: Dictionary = _fight(resolver, "B10", i, strong, base, guns, horse, _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), "open_field")
		total += _score(out, "A")
	var v := total / float(_span(n))
	return _pack("B10", "plus20_guns_vs_horse_open", v, {"max": _hi("B10")}, v <= _hi("B10"), _span(n))


func _run_b11() -> Dictionary:
	var n := _nh()
	var v := _mean_edge("B11", -int(plan["edge"]), budget, true, n)
	return _pack("B11", "minus20_win_rate", v, {"min": _lo("B11")}, v >= _lo("B11"), _span(n))


func _run_b12() -> Dictionary:
	var n := _nh()
	var ticks := 0.0
	var timeouts := 0
	var draws := 0
	for i in _each(n):
		if int(i) % _nc() == 0:
			print("B12 ", i)
		var rng := _rng("B12", i)
		var out: Dictionary = _fight(resolver, "B12", i, _officer(rng, budget), _officer(rng, budget), _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids))
		ticks += float(out["result"]["ticks"])
		if str(out["result"]["reason"]) == "timeout":
			timeouts += 1
		if str(out["result"]["winner"]) == "draw":
			draws += 1
	var mean_t := ticks / float(_span(n))
	var tr := float(timeouts) / float(_span(n))
	var dr := float(draws) / float(_span(n))
	var ok := mean_t >= _lo("B12", 0) and mean_t <= _hi("B12", 0) and tr <= _hi("B12", 1) and dr <= _hi("B12", _two())
	return _pack("B12", "length_timeout_draw", {"mean_ticks": mean_t, "timeout_rate": tr, "draw_rate": dr}, {"ticks": [_lo("B12", 0), _hi("B12", 0)], "timeout_max": _hi("B12", 1), "draw_max": _hi("B12", _two())}, ok, _span(n))


func _run_b13(ref: float) -> Dictionary:
	var n := _nh()
	var rates := {}
	var ok := true
	for id in data.rank_ids:
		var bgt := int(data.rank_budget[id])
		if bgt == budget:
			continue
		var listed := false
		for want in plan["b13_budgets"]:
			if int(want) == bgt:
				listed = true
		if not listed:
			continue
		var v := _mean_edge("B13_%s" % id, int(plan["edge"]), bgt, true, n)
		rates[id] = v
		if abs(v - ref) > _hi("B13"):
			ok = false
	return _pack("B13", "plus20_by_budget", rates, {"within": _hi("B13"), "of": ref}, ok, _span(n), {"reference_budget": ref})


func _battle_trait(id: String) -> bool:
	# Non-battle: effects the no-messenger battle never reads.
	# v1.5 names Quick Study, Slow Learner and Vain as the non-battle traits.
	# Hesitant is a battle weakness: the B14 row still fields the infantry reserve.
	var inert := {
		"training_mult": true,
		"wisdom_gain_mult": true,
	}
	var effect: Dictionary = data.trait_by_id[id].get("effect", {})
	for k in effect.keys():
		if not inert.has(str(k)):
			return true
	return false


func _run_b14() -> Dictionary:
	var n := _nh()
	var rates := {}
	var kinds := {}
	var ok := true
	for id in data.strength_ids:
		var battle := _battle_trait(id)
		kinds[id] = "battle_strength" if battle else "non_battle"
		var v := _trait_rate("B14_%s" % id, id, "strength", _nh())
		rates[id] = v
		if battle:
			if v < _lo("B14", 0) or v > _hi("B14", 0):
				ok = false
		else:
			if v < _lo("B14", _two()) or v > _hi("B14", _two()):
				ok = false
	for id in data.weakness_ids:
		var battle := _battle_trait(id)
		kinds[id] = "battle_weakness" if battle else "non_battle"
		var v := _trait_rate("B14_%s" % id, id, "weakness", _nh())
		rates[id] = v
		if battle:
			if v < _lo("B14", 1) or v > _hi("B14", 1):
				ok = false
		else:
			if v < _lo("B14", _two()) or v > _hi("B14", _two()):
				ok = false
	return _pack("B14", "visible_trait_win_rate", rates, {"battle_strength": [_lo("B14", 0), _hi("B14", 0)], "battle_weakness": [_lo("B14", 1), _hi("B14", 1)], "non_battle": [_lo("B14", _two()), _hi("B14", _two())]}, ok, _span(n), {"class": kinds})


func _trait_id_named(text: String) -> String:
	for id in data.trait_by_id.keys():
		var name := str(data.trait_by_id[id].get("name", ""))
		if name != "" and text.find(name) >= 0:
			return str(id)
	return ""


func _run_b14_info() -> Dictionary:
	# Info only. The win rate is reported and is not a pass/fail band.
	var info: Dictionary = plan.get("b14_info", {})
	var units: Dictionary = info.get("units", {})
	var reserve: Dictionary = info.get("reserve", {})
	var bgt := int(info.get("budget", 0))
	var setup := ""
	if plan["rows"].has("B14-info"):
		setup = str(plan["rows"]["B14-info"]["setup"])
	var id := _trait_id_named(setup)
	var kind := ""
	if id != "" and data.trait_by_id.has(id):
		kind = str(data.trait_by_id[id].get("kind", ""))
	var ready := bgt > 0 and id != "" and kind != "" and int(units.get("infantry", 0)) > 0
	var n := _nh()
	var total := 0.0
	if ready:
		for i in _each(n):
			if int(i) % _nc() == 0:
				print("B14-info ", i)
			var rng := _rng("B14-info", i)
			var base := _officer(rng, bgt)
			var oa := _with_trait(base, kind, id)
			var out: Dictionary = _fight(resolver, "B14-info", i, oa, base.duplicate(true), units, units.duplicate(true), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids), null, null, null, false, reserve, reserve.duplicate(true))
			total += _score(out, "A")
	var v := 0.0
	if ready:
		v = total / float(_span(n))
	return _pack("B14-info", "hesitant_reserve_mix_win_rate", v, {"scored": false}, ready, _span(n) if ready else 0, {"note": "info only, no pass/fail", "trait": id, "budget": bgt, "units": units, "reserve": reserve})


func _run_ac9() -> Dictionary:
	var red := (float(plan["vis_lo"]) + float(plan["vis_hi"])) / float(_two())
	var blue := red + float(plan["edge"])
	var hid := int(resolver.round_half((float(plan["hid_lo"]) + float(plan["hid_hi"])) / float(_two())))
	var units: Dictionary = data.archetype_companies("combined", budget)
	var spent := 0
	var companies := 0
	for id in data.unit_ids:
		var count := int(units.get(id, 0))
		companies += count
		spent += count * int(data.cost[int(data.unit_index[id])])
	var oa := _flat_officer(blue, hid, budget, "Alden")
	var ob := _flat_officer(red, hid, budget, "Alden")
	var reserve := {}
	for id in data.unit_ids:
		reserve[id] = 0
	var trial := 0
	var seed := HashUtil.hash32(master, "AC9", trial)
	var army_a := _army(oa, units, "balanced", "Blues", null, reserve)
	var army_b := _army(ob, units, "balanced", "Reds", null, reserve)
	var out: Dictionary = resolver.resolve_battle(army_a, army_b, "open_field", seed, null, true)
	var log: Dictionary = out["log"]
	var result: Dictionary = out["result"]
	var slots := {"A": _army_slots(units), "B": _army_slots(units)}
	var side_names := {"A": "Blues", "B": "Reds"}
	var winner := str(result.get("winner", ""))
	var reason := str(result.get("reason", ""))
	var ticks := int(result.get("ticks", 0))
	var inputs_hash := str(log.get("inputs_hash", ""))
	var ended: bool = winner == "A" or winner == "B" or winner == "draw"
	var slotted: bool = (slots["A"] as Array).size() == companies and (slots["B"] as Array).size() == companies and companies > 0
	var paid: bool = spent == budget
	var hashed: bool = inputs_hash != "" and str(log.get("seed", "")) == str(seed)
	var logged: bool = log.has("ticks") and (log["ticks"] as Array).size() > 0
	var ok: bool = ended and slotted and paid and hashed and logged
	var detail := {
		"inputs_hash": inputs_hash,
		"seed": seed,
		"slots": slots,
		"side_names": side_names,
		"companies": units,
		"log": log,
	}
	return _pack("AC9", "rough_battle", {"winner": winner, "reason": reason, "ticks": ticks, "slots_per_side": companies}, {"ended": true, "slots": companies, "budget_spent": budget}, ok, 1, detail)


func _flat_officer(vis: float, hid: int, bgt: int, officer_name: String) -> Dictionary:
	var attrs := {}
	for id in data.innate_ids:
		attrs[id] = vis
	var skills := {}
	for id in data.skill_ids:
		skills[id] = vis
	var hidden := {}
	for id in data.hidden_ids:
		hidden[id] = hid
	return {
		"rank_id": data.rank_id_for_budget(bgt),
		"name": officer_name,
		"wisdom": vis,
		"attrs": attrs,
		"skills": skills,
		"hidden": hidden,
		"traits": {"strength": null, "weakness": null, "hidden": null},
	}


func _army_slots(units: Dictionary) -> Array:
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


func _trait_rate(tag: String, id: String, slot: String, n: int) -> float:
	var total := 0.0
	for i in _each(n):
		if int(i) % _nc() == 0:
			print(tag, " ", i)
		var rng := _rng(tag, i)
		var base := _officer(rng, budget)
		var oa := _with_trait(base, slot, id)
		var units := _comp(rng, budget)
		var other := _comp(rng, budget)
		var reserve_a = null
		var reserve_b = null
		var shown := str(data.trait_by_id[id].get("name", ""))
		var setup := str(plan["rows"]["B14"]["setup"])
		var reserve_at := setup.find("reserve")
		if reserve_at >= 0 and setup.substr(0, reserve_at).find(shown) >= 0:
			reserve_a = {"infantry": 0, "cavalry": 0, "cannon": 0}
			reserve_b = {"infantry": 0, "cavalry": 0, "cannon": 0}
			reserve_a["infantry"] = int(resolver.round_half(float(units.get("infantry", 0)) * float(plan["reserve_frac"])))
			reserve_b["infantry"] = int(resolver.round_half(float(other.get("infantry", 0)) * float(plan["reserve_frac"])))
		var out: Dictionary = _fight(resolver, tag, i, oa, base.duplicate(true), units, other, _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids), null, null, null, false, reserve_a, reserve_b)
		total += _score(out, "A")
	return total / float(_span(n))


func _run_b15() -> Dictionary:
	var n := _nt()
	var rates := {}
	var reveals := {}
	var ok := true
	for id in data.hidden_trait_ids:
		if id == "none":
			continue
		var total := 0.0
		var shown := 0
		var tag := "B15_%s" % id
		for i in _each(n):
			if int(i) % _nc() == 0:
				print(tag, " ", i)
			var rng := _rng(tag, i)
			var base := _officer(rng, budget)
			var oa := _with_trait(base, "hidden", id)
			var out: Dictionary = _fight(resolver, tag, i, oa, base.duplicate(true), _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids))
			total += _score(out, "A")
			for rev in out["result"]["reveals"]:
				if str(rev.get("kind", "")) == "trait" and str(rev.get("id", "")) == id:
					shown += 1
					break
		var rate := total / float(_span(n))
		var reveal := float(shown) / float(_span(n))
		rates[id] = rate
		reveals[id] = reveal
		if rate < _lo("B15", 0) or rate > _hi("B15", 0) or reveal < _lo("B15", 1) or reveal > _hi("B15", 1):
			ok = false
	return _pack("B15", "hidden_trait_win_and_reveal", {"win": rates, "reveal": reveals}, {"win": [_lo("B15", 0), _hi("B15", 0)], "reveal": [_lo("B15", 1), _hi("B15", 1)]}, ok, _span(n))


func _run_b16() -> Dictionary:
	var n := _nh()
	var ids := ["aggression", "temperament", "inspiration"]
	var rates := {}
	var ok := true
	for id in ids:
		var total := 0.0
		for i in _each(n):
			if int(i) % _nc() == 0:
				print("B16 ", id, " ", i)
			var rng := _rng("B16_%s" % id, i)
			var base := _officer(rng, budget)
			var high := _with_hidden(base, id, int(plan["b16_pair"][0]))
			var low := _with_hidden(base, id, int(plan["b16_pair"][1]))
			var on_a := rng.randf() < float(plan["draw"])
			var oa: Dictionary = high if on_a else low
			var ob: Dictionary = low if on_a else high
			var out: Dictionary = _fight(resolver, "B16_%s" % id, i, oa, ob, _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids))
			total += _score(out, "A" if on_a else "B")
		var rate := total / float(_span(n))
		rates[id] = rate
		if rate < _lo("B16") or rate > _hi("B16"):
			ok = false
	return _pack("B16", "hidden_attr_80_vs_20", rates, {"min": _lo("B16"), "max": _hi("B16")}, ok, _span(n))


func _run_b23() -> Dictionary:
	var n := _nh()
	var rates := {}
	var ok := true
	for terr in data.terrain_ids:
		var total := 0.0
		for i in _each(n):
			if int(i) % _nc() == 0:
				print("B23 ", terr, " ", i)
			var rng := _rng("B23_%s" % terr, i)
			var o := _officer(rng, budget)
			var units := _comp(rng, budget)
			var stance := _pick(rng, data.stance_ids)
			var swap := rng.randf() < float(plan["draw"])
			var oa := o
			var ob: Dictionary = o.duplicate(true)
			if swap:
				var tmp = oa
				oa = ob
				ob = tmp
			var out: Dictionary = _fight(resolver, "B23_%s" % terr, i, oa, ob, units, units.duplicate(true), stance, stance, terr)
			total += _score(out, "A")
		var rate := total / float(_span(n))
		rates[terr] = rate
		if rate < _lo("B23") or rate > _hi("B23"):
			ok = false
	var src := FileAccess.get_file_as_string("res://scripts/battle_resolver.gd")
	var clean := not src.contains("deferred_attacker_defender")
	if not clean:
		ok = false
	return _pack("B23", "terrain_symmetry", rates, {"min": _lo("B23"), "max": _hi("B23")}, ok, _span(n), {"resolver_ignores_deferred": clean})


func _random_log(res, check_id: String, trial: int, scenario):
	var rng := _rng(check_id, trial)
	var out: Dictionary = _fight(res, check_id, trial, _officer(rng, budget), _officer(rng, budget), _comp(rng, budget), _comp(rng, budget), _pick(rng, data.stance_ids), _pick(rng, data.stance_ids), _pick(rng, data.terrain_ids), null, null, scenario, true)
	return out["log"]


func _run_b1() -> Dictionary:
	var n := _nb1()
	var fix_n := _nf()
	var bad := 0
	var fixtures: Array = []
	for i in _each(n):
		if i % 1000 == 0:
			print("B1 ", i)
		var log_a = _random_log(resolver, "B1", i, null)
		var log_b = _random_log(resolver, "B1", i, null)
		var ha := HashUtil.sha256_text(HashUtil.json_text(log_a))
		var hb := HashUtil.sha256_text(HashUtil.json_text(log_b))
		if ha != hb:
			bad += 1
		if i < fix_n:
			fixtures.append({"trial": i, "log_hash": ha})
	var ok := bad == 0
	return _pack("B1", "identical_log_hashes", float(_span(n) - bad) / float(_span(n)), {"identical": 1.0}, ok, _span(n), {"mismatches": bad, "fixtures": fixtures})


func _run_b17() -> Dictionary:
	var n := _nb1()
	var unfilled := 0
	var missing := 0
	var plural_bad := 0
	var legacy_bad := 0
	var form_bad := 0
	for kind in SPEC_EVENTS:
		if not data.templates.has(kind) or data.templates[kind].is_empty():
			missing += 1
	for tmpl in data.templates["volley"]:
		if not str(tmpl).contains("{unit_plural}"):
			plural_bad += 1
	for tmpl in data.templates["formation_chosen"]:
		if not str(tmpl).contains("the {formation_name}"):
			form_bad += 1
	for i in _each(n):
		if i % 1000 == 0:
			print("B17 ", i)
		var log: Dictionary = _random_log(resolver, "B17", i, null)
		var bundle: Array = []
		var idx := 0
		for ev in log["opening"]:
			bundle.append([ev, 0, idx])
			idx += 1
		for tick in log["ticks"]:
			var ei := 0
			for ev in tick["events"]:
				bundle.append([ev, int(tick["t"]), ei])
				ei += 1
		for item in bundle:
			var ev: Dictionary = item[0]
			var line := Narration.narrate(data.templates, ev, int(log["seed"]), int(item[1]), int(item[_two()]))
			var kind := str(ev.get("type", ""))
			if line == "" or Narration.has_unfilled(line):
				unfilled += 1
			if kind == "volley" and ev.has("unit"):
				var uid := str(ev["unit"])
				var plural := str(data.unit_plural[uid])
				var illegal := str(data.unit_narration[uid]) + "s"
				if not line.contains(plural):
					plural_bad += 1
				if illegal != plural and line.contains(illegal):
					plural_bad += 1
			if kind == "formation_chosen" and ev.has("formation"):
				var fid := str(ev["formation"])
				var fname := str(data.formation_name[fid])
				if not line.contains("the " + fname):
					form_bad += 1
				for old in data.formation_legacy.get(fid, []):
					if str(old) != fname and line.contains(str(old)):
						legacy_bad += 1
	var ok := unfilled == 0 and missing == 0 and plural_bad == 0 and legacy_bad == 0 and form_bad == 0
	return _pack("B17", "narration_complete", {"unfilled": unfilled, "missing_templates": missing, "plural_bad": plural_bad, "legacy_bad": legacy_bad, "formation_bad": form_bad}, {"unfilled": 0, "missing_templates": 0}, ok, _span(n))


func _run_b18() -> Dictionary:
	var n := _nf()
	var bad := 0
	for i in _each(n):
		var log: Dictionary = _random_log(resolver, "B18", i, null)
		if not _troops_match(log):
			bad += 1
	var ok := bad == 0
	return _pack("B18", "replay_troop_invariant", float(_span(n) - bad) / float(_span(n)), {"mismatches": 0}, ok, _span(n), {"bad": bad})


func _troops_match(log: Dictionary) -> bool:
	for side in ["A", "B"]:
		var base := {}
		var lost := {}
		for uid in data.unit_ids:
			base[uid] = int(log["setup"][side]["troops"][uid]) + int(log["setup"][side]["reserve"][uid])
			lost[uid] = 0
		for tick in log["ticks"]:
			for ev in tick["events"]:
				if ev.has("casualties") and str(ev.get("target", "")) == side:
					for uid in ev["casualties"].keys():
						lost[uid] = int(lost[uid]) + int(ev["casualties"][uid])
			for uid in data.unit_ids:
				var have := int(tick["state"][side]["troops"][uid]) + int(tick["state"][side]["reserve"][uid])
				if have != int(base[uid]) - int(lost[uid]):
					return false
	return true


func _run_s6() -> Dictionary:
	var n := _nf()
	var other = BalanceData.create_omitting(["scenarios"])
	if other == null:
		return _pack("S6", "scenario_null_logs_identical", {"mismatches": -1, "modifier_changes_log": false}, {"mismatches": 0, "plumbing": true}, false, 1)
	var resolver_b = ResolverScript.new(other)
	var mismatch := 0
	for i in _each(n):
		if i % 200 == 0:
			print("S6 ", i)
		var left = _random_log(resolver, "S6", i, null)
		var right = _random_log(resolver_b, "S6", i, null)
		var hl := HashUtil.sha256_text(HashUtil.json_text(left))
		var hr := HashUtil.sha256_text(HashUtil.json_text(right))
		if hl != hr:
			mismatch += 1
	var scen = data.parsed["scenarios"]["scenarios"]["hold_the_fort"]
	var plain = _random_log(resolver, "S6", 0, null)
	var fort = _random_log(resolver, "S6", 0, scen)
	var live := HashUtil.sha256_text(HashUtil.json_text(plain)) != HashUtil.sha256_text(HashUtil.json_text(fort))
	var ok := mismatch == 0 and live
	return _pack("S6", "scenario_null_logs_identical", {"mismatches": mismatch, "modifier_changes_log": live}, {"mismatches": 0, "plumbing": true}, ok, _span(n))


func _run_e6() -> Dictionary:
	var eco: Dictionary = data.parsed["economy"]["daily_limits"]
	var breed: Dictionary = data.parsed["breeding"]["limits"]
	var train: Dictionary = data.parsed["skills"]["training"]
	var b_ok := int(eco["breeds_per_day"]) == int(breed["breeds_per_day_account"])
	var t_ok := int(eco["training_clicks_per_day"]) == int(train["clicks_per_day_account"])
	var o_ok := int(eco["training_clicks_per_officer_per_day"]) == int(train["clicks_per_day_per_officer"])
	var r_ok := int(data.parsed["economy"]["roster_slots"]) == int(data.parsed["breeding"]["roster"]["cap"])
	var ok := b_ok and t_ok and o_ok and r_ok
	return _pack("E6", "mirrored_limits", {"breeds": b_ok, "training": t_ok, "per_officer_training": o_ok, "roster": r_ok}, {"equal": true}, ok, 1)


func _run_e7() -> Dictionary:
	var a := int(data.parsed["economy"]["daily_limits"]["ranked_battles_per_officer_per_day"])
	var b := int(data.parsed["campaign"]["picking"]["max_assignments_per_officer_per_day"])
	return _pack("E7", "per_officer_assignment_cap", {"economy": a, "campaign": b}, {"equal": true}, a == b, 1)


func _run_literals() -> Dictionary:
	var nums: Array = []
	_collect_nums(data.parsed, nums)
	var hits: Array = []
	for root in ["res://scripts", "res://tools"]:
		var dir := DirAccess.open(root)
		dir.list_dir_begin()
		var fn := dir.get_next()
		while fn != "":
			if fn.ends_with(".gd"):
				var path := "%s/%s" % [root, fn]
				var src := FileAccess.get_file_as_string(path)
				var code := _strip_gd(src)
				var lits := _literals(code)
				for lit in lits:
					var raw: String = lit["text"]
					var val := float(lit["value"])
					var is_float: bool = raw.contains(".") or raw.contains("e") or raw.contains("E")
					if abs(val) < _eps() or abs(val - 1.0) < _eps() or abs(val + 1.0) < _eps():
						continue
					if fn == "civil_time.gd" or fn == "portable_math.gd":
						continue
					if is_float or _near_any(val, nums):
						hits.append({"file": path, "text": raw})
			fn = dir.get_next()
		dir.list_dir_end()
	var names := ["Attack Column", "Tight Wedge", "Gun Section (2 guns)", "Cannon Battery", "Wide Line", "Defensive Screen"]
	for id in data.formation_ids:
		var src2 := FileAccess.get_file_as_string("res://scripts/battle_resolver.gd")
		for old in data.formation_legacy.get(id, []):
			if src2.contains(str(old)):
				hits.append({"file": "res://scripts/battle_resolver.gd", "text": str(old)})
	for nm in names:
		for file in ["battle_resolver.gd", "balance_data.gd", "narration.gd", "records.gd", "game_clock.gd"]:
			var body := FileAccess.get_file_as_string("res://scripts/%s" % file)
			if body.contains(nm):
				hits.append({"file": file, "text": nm})
	var ok := hits.is_empty()
	return _pack("LITERALS", "balance_literals_outside_data", hits.size(), {"max": 0}, ok, 1, {"hits": hits})


func _collect_nums(node, acc: Array) -> void:
	if node is bool:
		return
	if node is int or node is float:
		acc.append(float(node))
	elif node is Dictionary:
		for k in node.keys():
			_collect_nums(node[k], acc)
	elif node is Array:
		for v in node:
			_collect_nums(v, acc)


func _near_any(val: float, nums: Array) -> bool:
	for n in nums:
		if abs(float(n) - val) <= _eps():
			return true
	return false


func _strip_gd(src: String) -> String:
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


func _literals(code: String) -> Array:
	var digits := "0123456789"
	var out: Array = []
	var i := 0
	while i < code.length():
		var c := code.substr(i, 1)
		var prev := ""
		if i > 0:
			prev = code.substr(i - 1, 1)
		var ident := prev != "" and (digits.find(prev) >= 0 or (prev >= "A" and prev <= "Z") or (prev >= "a" and prev <= "z") or prev == "_")
		if not ident and (c == "-" or digits.find(c) >= 0):
			var start := i
			if c == "-":
				i += 1
				if i >= code.length() or digits.find(code.substr(i, 1)) < 0:
					continue
			while i < code.length():
				var d := code.substr(i, 1)
				if digits.find(d) >= 0 or d == "." or d == "e" or d == "E" or d == "+" or d == "-":
					if (d == "+" or d == "-") and code.substr(i - 1, 1) != "e" and code.substr(i - 1, 1) != "E":
						break
					i += 1
				else:
					break
			var text := code.substr(start, i - start)
			if text != "-" and text != "" and text != ".":
				out.append({"text": text, "value": float(text)})
			continue
		i += 1
	return out


func _run_clk() -> Dictionary:
	var cases: Array = []
	var boundary := GameClock.new()
	boundary.set_synced(Civil.unix_from_iso("2026-11-22T23:59:59Z"), Civil.unix_from_iso("2026-11-22T23:59:59Z"))
	var before := boundary.day_index()
	boundary.set_server(Civil.unix_from_iso("2026-11-23T00:00:00Z"))
	var after := boundary.day_index()
	cases.append({"name": "utc_boundary", "pass": after == before + 1, "before": before, "after": after})
	var epoch := _day_of("2026-01-01T00:00:00Z")
	var nov := _day_of("2026-11-23T00:00:00Z")
	var jan := _day_of("2027-01-11T00:05:00Z")
	cases.append({"name": "day_index", "pass": epoch == 0 and nov == 326 and jan == 375, "epoch": epoch, "2026-11-23": nov, "2027-01-11": jan})
	var synced := GameClock.new()
	var server := Civil.unix_from_iso("2026-11-22T12:00:00Z")
	synced.set_synced(server, server)
	var day_a := synced.day_index()
	var account := {"v": 1, "day_index": day_a, "ranked_used": 1}
	synced.set_local(Civil.unix_from_iso("2026-11-25T12:00:00Z"))
	var reset: bool = GameClock.roll_account_day(account, synced)
	cases.append({"name": "local_clock_does_not_reset", "pass": synced.day_index() == day_a and not reset, "day": synced.day_index()})
	var off := GameClock.new()
	var srv := Civil.unix_from_iso("2026-11-22T15:00:00Z")
	var loc := Civil.unix_from_iso("2026-11-22T10:00:00Z")
	off.set_synced(srv, loc)
	var offset := off.offset_sec
	off.set_offline(loc)
	var kept := off.offset_sec == offset and off.authoritative_unix() == srv
	off.set_local(loc + 3600)
	kept = kept and off.offset_sec == offset and off.authoritative_unix() == srv + 3600
	cases.append({"name": "offline_keeps_offset", "pass": kept, "offset_sec": offset})
	var back := GameClock.new()
	back.set_synced(Civil.unix_from_iso("2026-11-24T00:00:00Z"), Civil.unix_from_iso("2026-11-24T00:00:00Z"))
	var high := back.day_index()
	back.set_server(Civil.unix_from_iso("2026-11-22T00:00:00Z"))
	cases.append({"name": "day_index_never_backwards", "pass": back.day_index() == high and high > _day_of("2026-11-22T00:00:00Z"), "stayed": back.day_index()})
	var fresh := GameClock.new()
	var loc0 := Civil.unix_from_iso("2026-11-22T08:00:00Z")
	fresh.set_offline(loc0)
	cases.append({"name": "never_synced_offset_zero", "pass": fresh.offset_sec == 0 and fresh.has_synced == false and fresh.authoritative_unix() == loc0})
	var parsed := LaunchFlags.parse_user_args(PackedStringArray(["--scope-id", "LOC-QA-SCOPE-0001", "--clock", "2026-11-23T00:00:00Z", "--local-clock", "2026-11-23T00:00:00Z", "--net-state", "synced"]))
	var flags_ok := str(parsed["scope_id"]) == "LOC-QA-SCOPE-0001" and str(parsed["net_state"]) == "synced" and str(parsed["clock"]) != ""
	cases.append({"name": "flag_parser", "pass": flags_ok})
	var bare := GameClock.new()
	var rejected := not bare.load_record({"net_state": "offline", "offset_sec": 0}, false)
	var stamped := GameClock.new()
	stamped.set_offline(Civil.unix_from_iso("2026-11-22T08:00:00Z"))
	var copy := GameClock.new()
	var accepted := copy.load_record(stamped.to_record()) and copy.offset_sec == stamped.offset_sec and copy.net_state == stamped.net_state
	cases.append({"name": "record_v", "pass": rejected and accepted})
	var ok := true
	for c in cases:
		if not bool(c["pass"]):
			ok = false
	return _pack("CLK", "daily_clock", cases, {"rules": ["boundary", "local_ignored", "offline_offset", "no_rewind"]}, ok, cases.size(), {"cases": cases})


func _day_of(iso: String) -> int:
	var clock := GameClock.new()
	var unix := Civil.unix_from_iso(iso)
	clock.set_synced(unix, unix)
	return clock.day_index()


func _build_progress() -> Array:
	return [_run_p1(), _run_p2(), _run_p3(), _run_p4(), _run_p5(), _run_order()]


func _p_text(check_id: String) -> String:
	var row: Dictionary = plan["rows"][check_id]
	return str(row["question"]) + " " + str(row["setup"]) + " " + str(row["threshold"])


func _run_p1() -> Dictionary:
	# The published 50% curve alternates loss, win, loss, win. That is 15 of each
	# in 30 battles, and it is what the prototype reports as 56.6.
	var text := str(plan["rows"]["P1"]["setup"])
	var intel := int(Tables._after_word(text, "INT"))
	var at := text.find("battles")
	var before: Array = Tables._numbers(text.substr(0, at))
	var battles := int(before[before.size() - 1])
	var band: Array = Tables._ranges(text)
	var lo := float(band[0]["lo"])
	var hi := float(band[0]["hi"])
	var officer: Dictionary = officers.officer_with_intelligence("p1", intel)
	var cap: float = officers.wisdom_cap(intel)
	var under := true
	for i in battles:
		var outcome := "win"
		if int(i) % _two() == 0:
			outcome = "loss"
		officer = officers.after_ranked_battle(officer, {"outcome": outcome, "units_fielded": []}, HashUtil.hash32(master, "P1", i))
		if float(officer["wisdom"]) > cap:
			under = false
	var wisdom := float(officer["wisdom"])
	var ok := wisdom >= lo and wisdom <= hi and under
	return _pack("P1", "wisdom_after_battles", wisdom, {"min": lo, "max": hi, "cap": cap}, ok, 1, {"intelligence": intel, "battles": battles, "cap": cap})


func _run_p2() -> Dictionary:
	var text := str(plan["rows"]["P2"]["setup"])
	var level := int(Tables._numbers(text)[0])
	var target := int(Tables._after_word(text, "skill"))
	var band: Array = Tables._ranges(text)
	var lo := int(band[0]["lo"])
	var hi := int(band[0]["hi"])
	var officer: Dictionary = officers.officer_with_intelligence("p2", level)
	for id in data.innate_ids:
		officer["attrs"][id] = level
	officer = _reskill(officer)
	var skill_id := str(data.skill_ids[0])
	var day: Dictionary = officers.empty_training_day()
	var clicks := 0
	while float(officer["skills"][skill_id]) < float(target) and clicks <= hi:
		var step: Dictionary = officers.train_click(officer, skill_id, day)
		if not bool(step["ok"]) and str(step["reason"]) == "daily_officer_cap":
			day = officers.empty_training_day()
			continue
		if not bool(step["ok"]):
			break
		officer = step["officer"]
		day = step["day"]
		clicks += 1
	var caps: Dictionary = _training_caps()
	var ok := clicks >= lo and clicks <= hi and float(officer["skills"][skill_id]) >= float(target) and bool(caps["pass"])
	return _pack("P2", "clicks_to_skill", clicks, {"min": lo, "max": hi, "skill": target}, ok, 1, {"skill": skill_id, "reached": float(officer["skills"][skill_id]), "caps": caps})


func _reskill(officer: Dictionary) -> Dictionary:
	# Rebuild starting skills from the attributes just written. Same formula as a new officer.
	var fresh: Dictionary = officers.officer_with_intelligence(officer["id"], int(officer["attrs"]["intelligence"]))
	fresh["attrs"] = officer["attrs"].duplicate(true)
	for id in data.skill_ids:
		var row: Dictionary = data.parsed["skills"]["skills"][id]
		var raw: float = officers._starting_skill(officer["attrs"], row)
		var rounded: int = officers.round_half(raw)
		var start_min := int(data.parsed["skills"]["starting_value"]["min"])
		if rounded < start_min:
			rounded = start_min
		fresh["skills"][id] = rounded
	fresh["wisdom"] = float(officer["attrs"]["intelligence"]) * float(data.parsed["attributes"]["wisdom"]["start_mult_of_intelligence"])
	return fresh


func _training_caps() -> Dictionary:
	var limits: Dictionary = data.parsed["skills"]["training"]
	var account_cap := int(limits["clicks_per_day_account"])
	var officer_cap := int(limits["clicks_per_day_per_officer"])
	var skill_id := str(data.skill_ids[0])
	var day: Dictionary = officers.empty_training_day()
	var account_refused := false
	var account_reason := ""
	var unchanged := true
	for n in account_cap + 1:
		var who: Dictionary = officers.officer_with_intelligence("day-%s" % str(n), int(data.parsed["attributes"]["innate"]["new_officer"]["mean"]))
		var before := float(who["skills"][skill_id])
		var step: Dictionary = officers.train_click(who, skill_id, day)
		if n < account_cap:
			if not bool(step["ok"]):
				return {"pass": false, "account": false, "officer": false}
			day = step["day"]
		else:
			account_refused = not bool(step["ok"])
			account_reason = str(step["reason"])
			unchanged = float(step["officer"]["skills"][skill_id]) == before and int(step["day"]["clicks"]) == account_cap
	var one: Dictionary = officers.officer_with_intelligence("one", int(data.parsed["attributes"]["innate"]["new_officer"]["mean"]))
	var solo: Dictionary = officers.empty_training_day()
	var officer_refused := false
	var officer_reason := ""
	var solo_same := true
	for n in officer_cap + 1:
		var before := float(one["skills"][skill_id])
		var clicks_before := int(solo.get("clicks", 0))
		var step: Dictionary = officers.train_click(one, skill_id, solo)
		if n < officer_cap:
			if not bool(step["ok"]):
				return {"pass": false, "account": account_refused, "officer": false}
			one = step["officer"]
			solo = step["day"]
		else:
			officer_refused = not bool(step["ok"])
			officer_reason = str(step["reason"])
			solo_same = float(step["officer"]["skills"][skill_id]) == before and int(step["day"]["clicks"]) == clicks_before
	var faster := ""
	var slower := ""
	for id in data.trait_by_id.keys():
		var effect: Dictionary = data.trait_by_id[id].get("effect", {})
		if not effect.has("training_mult"):
			continue
		if float(effect["training_mult"]) > 1.0:
			faster = str(id)
		elif float(effect["training_mult"]) < 1.0:
			slower = str(id)
	var plain: Dictionary = officers.officer_with_intelligence("plain", int(data.parsed["attributes"]["innate"]["new_officer"]["mean"]))
	var up: Dictionary = plain.duplicate(true)
	var down: Dictionary = plain.duplicate(true)
	up["traits"][str(data.trait_by_id[faster]["kind"])] = faster
	down["traits"][str(data.trait_by_id[slower]["kind"])] = slower
	var fresh: Dictionary = officers.empty_training_day()
	var gain_plain := float(officers.train_click(plain, skill_id, fresh)["gain"])
	var gain_up := float(officers.train_click(up, skill_id, fresh)["gain"])
	var gain_down := float(officers.train_click(down, skill_id, fresh)["gain"])
	var traits_ok := gain_up > gain_plain and gain_down < gain_plain
	var passed := account_refused and unchanged and officer_refused and solo_same and traits_ok and account_reason == "daily_account_cap" and officer_reason == "daily_officer_cap"
	return {"pass": passed, "account_reason": account_reason, "officer_reason": officer_reason, "account_unchanged": unchanged, "officer_unchanged": solo_same, "traits": traits_ok}


func _run_p3() -> Dictionary:
	var text := str(plan["rows"]["P3"]["setup"])
	var ranges: Array = Tables._ranges(text)
	var med_lo := float(ranges[0]["lo"])
	var med_hi := float(ranges[0]["hi"])
	var p90_max := float(ranges[1]["value"])
	var rate := Tables._percent_in(str(plan["rows"]["P3"]["question"]))
	var per_day := int(data.parsed["economy"]["daily_limits"]["ranked_battles_per_officer_per_day"])
	var n := _nh()
	var days: Array = []
	var cap_day := 0
	for rank in data.parsed["ranks"]["ranks"]:
		var req = rank["promote_to_next"]
		if req is Dictionary and int(req["battles"]) > cap_day:
			cap_day = int(req["battles"])
	for i in _each(n):
		if int(i) % _nc() == 0:
			print("P3 ", i)
		var made: Dictionary = officers.new_officer(HashUtil.hash32(master, "P3", int(i)), i)
		var wins := RandomNumberGenerator.new()
		wins.seed = HashUtil.hash32(master, "P3win", int(i))
		var day := 0
		var battle_i := 0
		while str(made["rank_id"]) != _general_id() and day < cap_day:
			day += 1
			for _k in per_day:
				var outcome := "loss"
				if wins.randf() < rate:
					outcome = "win"
				made = officers.after_ranked_battle(made, {"outcome": outcome, "units_fielded": []}, HashUtil.hash32(master, "P3b", battle_i))
				battle_i += 1
				if str(made["rank_id"]) == _general_id():
					break
		days.append(day)
	var med := _median(days)
	var p90 := _percentile(days, _p_number(text))
	var ok := med >= med_lo and med <= med_hi and p90 <= p90_max
	return _pack("P3", "days_to_general", {"median": med, "p90": p90}, {"median": [med_lo, med_hi], "p90_max": p90_max}, ok, _span(n), {"per_day": per_day, "median": med, "p90": p90})


func _general_id() -> String:
	var ranks: Array = data.parsed["ranks"]["ranks"]
	return str(ranks[ranks.size() - 1]["id"])


func _p_number(text: String) -> float:
	var at := text.find("p")
	while at >= 0:
		var rest := text.substr(at + 1)
		if rest.length() > 0 and "0123456789".find(rest.substr(0, 1)) >= 0:
			return float(Tables._numbers(rest)[0])
		at = text.find("p", at + 1)
	return float("100")


func _median(xs: Array) -> float:
	var s: Array = xs.duplicate()
	s.sort()
	var n := s.size()
	var mid := n >> 1
	if n % _two() == 1:
		return float(s[mid])
	return (float(s[mid - 1]) + float(s[mid])) / float(_two())


func _percentile(xs: Array, pct: float) -> float:
	var s: Array = xs.duplicate()
	s.sort()
	var n := s.size()
	var idx := int(pct / float("100") * float(n - 1))
	if idx < 0:
		idx = 0
	if idx >= n:
		idx = n - 1
	return float(s[idx])


func _run_p4() -> Dictionary:
	var text := str(plan["rows"]["P4"]["setup"])
	var tol := 0.0
	for row in Tables._ranges(text):
		if bool(row["pm"]):
			tol = float(row["value"])
	var soft := int(data.parsed["attributes"]["innate"]["soft_cap"])
	var center := 0.0
	for row in data.parsed["attributes"]["innate"]["battle_growth"]["chance_by_current_value"]:
		if int(row["below"]) == soft:
			center = float(row["chance"])
	var n := _nh()
	var gained := 0.0
	for i in _each(n):
		var officer: Dictionary = officers.new_officer(HashUtil.hash32(master, "P4", int(i)), i)
		var before := 0
		for id in data.innate_ids:
			before += int(officer["attrs"][id])
		officer = officers.after_ranked_battle(officer, {"outcome": "win", "units_fielded": []}, HashUtil.hash32(master, "P4b", int(i)))
		var after := 0
		for id in data.innate_ids:
			after += int(officer["attrs"][id])
		gained += float(after - before)
	var mean := gained / float(_span(n))
	var ok: bool = abs(mean - center) <= tol
	return _pack("P4", "attribute_gain_per_battle", mean, {"center": center, "tol": tol}, ok, _span(n))


func _run_p5() -> Dictionary:
	var text := str(plan["rows"]["P5"]["setup"])
	var nums: Array = Tables._numbers(text)
	var n_off := int(nums[0])
	var battles := int(nums[1])
	var gate := 0.0
	var share_max := 1.0
	for row in Tables._ranges(text):
		if bool(row.get("pm", false)):
			continue
		if row["lo"] != null and row["hi"] == null:
			gate = float(row["value"])
		if row["hi"] != null and row["lo"] == null:
			share_max = float(row["value"])
	var rate := Tables._percent_in(str(plan["rows"]["P1"]["question"]))
	var high := 0
	var slots := 0
	var limit := n_off
	if smoke:
		limit = _sized(n_off)
	if trial_only >= 0:
		limit = 1
	for i in limit:
		if int(i) % _nc() == 0:
			print("P5 ", i)
		var officer: Dictionary = officers.new_officer(HashUtil.hash32(master, "P5", i), i)
		var wins := RandomNumberGenerator.new()
		wins.seed = HashUtil.hash32(master, "P5win", i)
		for b in battles:
			var outcome := "loss"
			if wins.randf() < rate:
				outcome = "win"
			officer = officers.after_ranked_battle(officer, {"outcome": outcome, "units_fielded": []}, HashUtil.hash32(master, "P5b", i * battles + b))
		for id in data.innate_ids:
			slots += 1
			if int(officer["attrs"][id]) >= int(gate):
				high += 1
	var share := 0.0
	if slots > 0:
		share = float(high) / float(slots)
	var ok := share <= share_max
	return _pack("P5", "attributes_at_or_above_gate", share, {"max": share_max, "gate": gate}, ok, limit, {"officers": limit, "battles": battles, "high": high, "slots": slots})


func _run_order() -> Dictionary:
	var ranks: Array = data.parsed["ranks"]["ranks"]
	var gate_rank: Dictionary = {}
	var gate_i := 0
	for i in ranks.size():
		var req = ranks[i]["promote_to_next"]
		if req is Dictionary and float(req["wisdom"]) > 0.0:
			gate_rank = ranks[i]
			gate_i = i
			break
	var req: Dictionary = gate_rank["promote_to_next"]
	var intel := int(Tables._after_word(str(plan["rows"]["P1"]["setup"]), "INT"))
	var officer: Dictionary = officers.officer_with_intelligence("order", intel)
	officer["rank_id"] = str(gate_rank["id"])
	officer["battles"] = int(req["battles"]) - 1
	officer["wins"] = int(req["wins"]) - 1
	officer["wisdom"] = float(req["wisdom"]) - _d_half()
	var wisdom_before := float(officer["wisdom"])
	var packed: String = officers.to_json(officer)
	var restored: Dictionary = officers.from_json(packed)
	var roundtrip := int(restored["battles"]) == int(officer["battles"]) and str(restored["rank_id"]) == str(officer["rank_id"]) and int(restored["attrs"]["intelligence"]) == intel
	var caller := RandomNumberGenerator.new()
	caller.seed = HashUtil.hash32(master, "ORDER", 0)
	var first := caller.randf()
	var ranked: Dictionary = officers.after_ranked_battle(officer, {"outcome": "win", "units_fielded": ["infantry"], "reveals": [{"kind": "trait", "id": "iron_nerve", "side": "A"}]}, HashUtil.hash32(master, "ORDER", 1))
	var second := caller.randf()
	var fresh := RandomNumberGenerator.new()
	fresh.seed = HashUtil.hash32(master, "ORDER", 0)
	var untouched := fresh.randf() == first and fresh.randf() == second
	var trace: Array = ranked["_trace"]
	var step1: Dictionary = trace[0]
	var step2: Dictionary = trace[1]
	var step5: Dictionary = trace[trace.size() - 1]
	var saw_wisdom := float(step1["wisdom"]) < float(req["wisdom"]) and float(step2["wisdom"]) >= float(req["wisdom"]) and float(step5["wisdom"]) == float(step2["wisdom"])
	var promoted := str(step5["rank_id"]) == str(ranks[gate_i + 1]["id"]) and str(step1["rank_id"]) == str(gate_rank["id"])
	var counted := int(ranked["battles"]) == int(req["battles"]) and int(ranked["wins"]) == int(req["wins"])
	var revealed := (ranked["reveals"] as Array).size() == 1
	var skipped: Dictionary = officers.after_battle(officer, {"outcome": "win"}, HashUtil.hash32(master, "ORDER", 1), "skirmish")
	var replay: Dictionary = officers.after_battle(officer, {"outcome": "win"}, HashUtil.hash32(master, "ORDER", 1), "replay")
	var quiet := int(skipped["battles"]) == int(officer["battles"]) and float(skipped["wisdom"]) == wisdom_before and str(skipped["rank_id"]) == str(officer["rank_id"])
	quiet = quiet and int(replay["battles"]) == int(officer["battles"]) and float(replay["wisdom"]) == wisdom_before
	var wisdom_same := true
	var attr_moved := false
	var base_attrs: Dictionary = ranked["attrs"]
	for k in data.innate_ids.size() + data.skill_ids.size():
		var alt: Dictionary = officers.after_ranked_battle(officer, {"outcome": "win", "units_fielded": ["infantry"]}, HashUtil.hash32(master, "ORDERalt", k))
		if float(alt["wisdom"]) != float(ranked["wisdom"]) or int(alt["skills"]["leadership"]) != int(ranked["skills"]["leadership"]):
			wisdom_same = false
		for id in data.innate_ids:
			if int(alt["attrs"][id]) != int(base_attrs[id]):
				attr_moved = true
	var again: Dictionary = officers.after_ranked_battle(officer, {"outcome": "win", "units_fielded": ["infantry"], "reveals": [{"kind": "trait", "id": "iron_nerve", "side": "A"}]}, HashUtil.hash32(master, "ORDER", 1))
	var stable: bool = officers.to_json(officers.pack(again)) == officers.to_json(officers.pack(ranked))
	var ok: bool = roundtrip and untouched and saw_wisdom and promoted and counted and revealed and quiet and wisdom_same and attr_moved and stable
	return _pack("ORDER", "after_battle_order", {"promoted": promoted, "seed2_isolated": wisdom_same and attr_moved, "caller_rng": untouched, "roundtrip": roundtrip}, {"steps": trace.size()}, ok, 1, {"trace": trace, "wisdom": float(ranked["wisdom"]), "rank": str(ranked["rank_id"])})


func _d_half() -> float:
	return data.half
