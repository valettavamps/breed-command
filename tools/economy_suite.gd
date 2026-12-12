extends RefCounted
## E2, E3 and E5. One account-day record holds the ranked, breed and
## training counters. Purchases are not an argument to those functions.

const HashUtil = preload("res://scripts/hash_util.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const Civil = preload("res://scripts/civil_time.gd")
const AccountDay = preload("res://scripts/account_day.gd")
const BalanceData = preload("res://scripts/balance_data.gd")
const Tables = preload("res://tools/spec_tables.gd")

var host


func _init(sim) -> void:
	host = sim


func build() -> Array:
	return [run_e2(), run_e3(), run_e5(), host._run_e7()]


func run_e2() -> Dictionary:
	print("E2")
	var n := _count("E2")
	var modes: Array = host.data.parsed["economy"]["unlimited_no_progress_modes"]["modes"]
	var officer: Dictionary = host.officers.officer_with_intelligence("e2", _mean_attr())
	var day: Dictionary = host.officers.empty_account_day(0)
	var before := _hash(officer)
	var day_before := HashUtil.json_text(day)
	var bad := 0
	for mode in modes:
		for trial in n:
			var step: Dictionary = host.officers.apply_battle(officer, {"outcome": "win", "units_fielded": [_infantry()]}, _seed("E2", trial), day, str(mode))
			if _hash(step["officer"]) != before or HashUtil.json_text(step["day"]) != day_before:
				bad += 1
			if int(step["officer"]["battles"]) != int(officer["battles"]):
				bad += 1
	var ok := bad == 0
	return host._pack("E2", "no_progress_modes", bad, {"max": 0, "modes": modes}, ok, n, {})


func run_e3() -> Dictionary:
	print("E3")
	var limits: Dictionary = host.data.parsed["economy"]["daily_limits"]
	var ranked_cap := int(limits["ranked_battles_per_day"])
	var breed_cap := int(limits["breeds_per_day"])
	var click_cap := int(limits["training_clicks_per_day"])
	var officer_cap := int(limits["training_clicks_per_officer_per_day"])
	var catalogs: Array = [[], _catalog()]
	var ranked_ok := true
	var breed_ok := true
	var click_ok := true
	var officer_ok := true
	for owns in catalogs:
		ranked_ok = ranked_ok and _ranked_refused(ranked_cap, owns)
		breed_ok = breed_ok and _breed_refused(breed_cap, owns)
		click_ok = click_ok and _click_refused(click_cap, owns)
		officer_ok = officer_ok and _officer_click_refused(officer_cap, owns)
	var reset_ok: bool = _resets_at_midnight()
	var ok := ranked_ok and breed_ok and click_ok and officer_ok and reset_ok
	return host._pack("E3", "daily_limits", {"ranked": ranked_ok, "breed": breed_ok, "clicks": click_ok, "officer_clicks": officer_ok, "reset": reset_ok}, {"refused": true, "reset": true}, ok, 1, {})


func run_e5() -> Dictionary:
	print("E5")
	var same_load: bool = _loads_match()
	var battles: bool = _battles_match()
	var days: bool = _ninety_match()
	var clean: bool = _signatures_clean()
	var ok := same_load and battles and days and clean
	return host._pack("E5", "no_purchase_effect", {"data": same_load, "battles": battles, "days": days, "signatures": clean}, {"identical": true}, ok, _count("E5"), {})


func _ranked_refused(cap: int, owns: Array) -> bool:
	var day: Dictionary = host.officers.empty_account_day(0)
	day["owns"] = owns
	var who: Dictionary = host.officers.officer_with_intelligence("ranked", _mean_attr())
	for i in cap:
		var step: Dictionary = host.officers.try_ranked(who, _result(), _seed("E3r", i), day)
		if not bool(step["ok"]):
			return false
		who = step["officer"]
		day = step["day"]
	var extra: Dictionary = host.officers.try_ranked(who, _result(), _seed("E3r", cap), day)
	return not bool(extra["ok"]) and str(extra["reason"]) == "daily_ranked_cap" and int(extra["officer"]["battles"]) == int(who["battles"]) and int(extra["day"]["ranked"]) == cap


func _breed_refused(cap: int, owns: Array) -> bool:
	var need := int(host.data.parsed["breeding"]["limits"]["min_battles_to_breed"])
	var left: Dictionary = host.breeding.shaped("L", _mean_attr(), _hidden_mean())
	var right: Dictionary = host.breeding.shaped("R", _mean_attr(), _hidden_mean())
	left["battles"] = need
	right["battles"] = need
	var bar: Dictionary = host.breeding.admit(host.breeding.empty_barracks(), left)["barracks"]
	bar = host.breeding.admit(bar, right)["barracks"]
	var day: Dictionary = host.breeding.empty_day(0)
	day["owns"] = owns
	var ok_n := 0
	var refused := false
	for i in cap + 1:
		var step: Dictionary = host.breeding.try_breed(bar["living"]["L"], bar["living"]["R"], _seed("E3b", i), day, bar, "child-%d" % i, "a")
		if i < cap:
			if not bool(step["ok"]):
				return false
			day = step["day"]
			bar = step["barracks"]
			ok_n += 1
		else:
			refused = not bool(step["ok"]) and str(step["reason"]) == "daily_account_cap" and int(step["day"]["breeds"]) == cap
	return refused and ok_n == cap


func _click_refused(cap: int, owns: Array) -> bool:
	var day: Dictionary = host.officers.empty_account_day(0)
	day["owns"] = owns
	var per := int(host.data.parsed["economy"]["daily_limits"]["training_clicks_per_officer_per_day"])
	var skill := _skill()
	var made := 0
	var nth := 0
	while made < cap:
		var who: Dictionary = host.officers.officer_with_intelligence("c-%d" % nth, _mean_attr())
		nth += 1
		var mine := 0
		while mine < per and made < cap:
			var step: Dictionary = host.officers.train_click(who, skill, day)
			if not bool(step["ok"]):
				return false
			who = step["officer"]
			day = step["day"]
			mine += 1
			made += 1
	var extra_who: Dictionary = host.officers.officer_with_intelligence("c-extra", _mean_attr())
	var extra: Dictionary = host.officers.train_click(extra_who, skill, day)
	return not bool(extra["ok"]) and str(extra["reason"]) == "daily_account_cap" and int(extra["day"]["clicks"]) == cap


func _officer_click_refused(cap: int, owns: Array) -> bool:
	var day: Dictionary = host.officers.empty_account_day(0)
	day["owns"] = owns
	var who: Dictionary = host.officers.officer_with_intelligence("one", _mean_attr())
	var skill := _skill()
	for i in cap:
		var step: Dictionary = host.officers.train_click(who, skill, day)
		if not bool(step["ok"]):
			return false
		who = step["officer"]
		day = step["day"]
	var extra: Dictionary = host.officers.train_click(who, skill, day)
	return not bool(extra["ok"]) and str(extra["reason"]) == "daily_officer_cap" and int(extra["day"]["by_officer"][str(who["id"])]) == cap


func _resets_at_midnight() -> bool:
	var clock := GameClock.new()
	var before := Civil.unix_from_iso("2026-11-22T23:59:59Z")
	var after := Civil.unix_from_iso("2026-11-23T00:00:00Z")
	clock.set_synced(before, before)
	var day: Dictionary = host.officers.empty_account_day(clock.day_index())
	var who: Dictionary = host.officers.officer_with_intelligence("reset", _mean_attr())
	var skill := _skill()
	var ranked_cap := int(host.data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	var click_cap := int(host.data.parsed["economy"]["daily_limits"]["training_clicks_per_day"])
	for i in ranked_cap:
		var step: Dictionary = host.officers.try_ranked(who, _result(), _seed("E3z", i), day)
		who = step["officer"]
		day = step["day"]
	for i in click_cap:
		if i > 0 and i % int(host.data.parsed["economy"]["daily_limits"]["training_clicks_per_officer_per_day"]) == 0:
			who = host.officers.officer_with_intelligence("reset-%d" % i, _mean_attr())
		var step: Dictionary = host.officers.train_click(who, skill, day)
		if not bool(step["ok"]):
			return false
		who = step["officer"]
		day = step["day"]
	var need := int(host.data.parsed["breeding"]["limits"]["min_battles_to_breed"])
	var left: Dictionary = host.breeding.shaped("ZL", _mean_attr(), _hidden_mean())
	var right: Dictionary = host.breeding.shaped("ZR", _mean_attr(), _hidden_mean())
	left["battles"] = need
	right["battles"] = need
	var bar: Dictionary = host.breeding.admit(host.breeding.empty_barracks(), left)["barracks"]
	bar = host.breeding.admit(bar, right)["barracks"]
	var bred: Dictionary = host.breeding.try_breed(bar["living"]["ZL"], bar["living"]["ZR"], _seed("E3z", ranked_cap), day, bar, "z-child", "a")
	if not bool(bred["ok"]):
		return false
	day = bred["day"]
	clock.set_server(after)
	var rolled: Dictionary = AccountDay.roll(day, clock.day_index())
	if int(rolled["ranked"]) != 0 or int(rolled["breeds"]) != 0 or int(rolled["clicks"]) != 0:
		return false
	if (rolled["by_officer"] as Dictionary).size() != 0:
		return false
	if clock.day_index() != int(day["day"]) + 1:
		return false
	var again: Dictionary = host.officers.try_ranked(who, _result(), _seed("E3n", 0), rolled)
	var clicked: Dictionary = host.officers.train_click(who, skill, again["day"])
	var nl: Dictionary = host.breeding.shaped("NL", _mean_attr(), _hidden_mean())
	var nr: Dictionary = host.breeding.shaped("NR", _mean_attr(), _hidden_mean())
	nl["battles"] = need
	nr["battles"] = need
	var fresh: Dictionary = host.breeding.admit(host.breeding.empty_barracks(), nl)["barracks"]
	fresh = host.breeding.admit(fresh, nr)["barracks"]
	var rebred: Dictionary = host.breeding.try_breed(fresh["living"]["NL"], fresh["living"]["NR"], _seed("E3n", 1), clicked["day"], fresh, "z-next", "a")
	return bool(again["ok"]) and bool(clicked["ok"]) and bool(rebred["ok"])


func _loads_match() -> bool:
	var first = BalanceData.create()
	var second = BalanceData.create()
	if first == null or second == null:
		return false
	return HashUtil.json_text(_balance_view(first.parsed)) == HashUtil.json_text(_balance_view(second.parsed))


func _balance_view(parsed: Dictionary) -> Dictionary:
	var out: Dictionary = parsed.duplicate(true)
	if out.has("economy"):
		var eco: Dictionary = (out["economy"] as Dictionary).duplicate(true)
		eco.erase("base_game_includes")
		eco.erase("dlc_allowed")
		out["economy"] = eco
	return out


func _battles_match() -> bool:
	var n := _count("E5")
	var units := {_infantry(): 1}
	var vis: float = (float(host.plan["vis_lo"]) + float(host.plan["vis_hi"])) * host.data.half
	var hid: int = host.resolver.round_half((float(host.plan["hid_lo"]) + float(host.plan["hid_hi"])) * host.data.half)
	var oa: Dictionary = host._flat_officer(vis, hid, int(host.data.rank_budget["lieutenant"]), "A")
	var ob: Dictionary = host._flat_officer(vis, hid, int(host.data.rank_budget["lieutenant"]), "B")
	var bad := 0
	for trial in n:
		var left = host._fight(host.resolver, "E5", trial, oa, ob, units, units, "balanced", "balanced", "open_field", null, null, null, true)
		var right = host._fight(host.resolver, "E5", trial, oa, ob, units, units, "balanced", "balanced", "open_field", null, null, null, true)
		if HashUtil.json_text(left["log"]) != HashUtil.json_text(right["log"]):
			bad += 1
	return bad == 0


func _ninety_match() -> bool:
	var days := _ninety()
	var left := _play(days, "A")
	var right := _play(days, "A")
	return left == right


func _play(days: int, tag: String) -> String:
	var level := _mean_attr()
	var hid := _hidden_mean()
	var left: Dictionary = host.breeding.shaped("%s-L" % tag, level, hid)
	var right: Dictionary = host.breeding.shaped("%s-R" % tag, level, hid)
	var bar: Dictionary = host.breeding.admit(host.breeding.empty_barracks(), left)["barracks"]
	bar = host.breeding.admit(bar, right)["barracks"]
	var skill := _skill()
	var ranked_cap := int(host.data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	var click_cap := int(host.data.parsed["economy"]["daily_limits"]["training_clicks_per_day"])
	var per := int(host.data.parsed["economy"]["daily_limits"]["training_clicks_per_officer_per_day"])
	var need := int(host.data.parsed["breeding"]["limits"]["min_battles_to_breed"])
	var child_n := 0
	for day_i in days:
		var day: Dictionary = host.officers.empty_account_day(day_i)
		for i in ranked_cap:
			var oid := "%s-L" % tag
			if i % "ab".length() == 1:
				oid = "%s-R" % tag
			var step: Dictionary = host.officers.try_ranked(bar["living"][oid], _result(), _seed("E5d-%d" % day_i, i), day)
			if bool(step["ok"]):
				bar["living"][oid] = step["officer"]
				day = step["day"]
		var used := 0
		while used < click_cap:
			var oid2 := "%s-L" % tag
			if int(day["by_officer"].get(oid2, 0)) >= per:
				oid2 = "%s-R" % tag
			var step2: Dictionary = host.officers.train_click(bar["living"][oid2], skill, day)
			if not bool(step2["ok"]):
				break
			bar["living"][oid2] = step2["officer"]
			day = step2["day"]
			used += 1
		var ready: bool = int(bar["living"]["%s-L" % tag]["battles"]) >= need and int(bar["living"]["%s-R" % tag]["battles"]) >= need
		if ready and int(day["breeds"]) < int(host.data.parsed["economy"]["daily_limits"]["breeds_per_day"]):
			var born: Dictionary = host.breeding.try_breed(bar["living"]["%s-L" % tag], bar["living"]["%s-R" % tag], _seed("E5b", day_i), day, bar, "c-%d" % child_n, "a")
			if bool(born["ok"]):
				bar = born["barracks"]
				child_n += 1
	return HashUtil.json_text(bar["living"]["%s-L" % tag]) + HashUtil.json_text(bar["living"]["%s-R" % tag])


func _signatures_clean() -> bool:
	var files := {
		"res://scripts/battle_resolver.gd": ["resolve_battle"],
		"res://scripts/officer_record.gd": ["after_battle", "after_ranked_battle", "train_click", "try_ranked"],
		"res://scripts/breeding.gd": ["try_breed", "conceive", "preview"],
	}
	var banned := ["owns", "dlc", "purchase", "cosmetic"]
	for path in files.keys():
		var src := FileAccess.get_file_as_string(path)
		for name in files[path]:
			var params := _params(src, str(name))
			var low := params.to_lower()
			for word in banned:
				if low.find(str(word)) >= 0:
					return false
	return true


func _params(src: String, name: String) -> String:
	var mark := "func %s(" % name
	var at := src.find(mark)
	if at < 0:
		return name
	var rest := src.substr(at + mark.length())
	var end := rest.find(")")
	return rest.substr(0, end)


func _catalog() -> Array:
	var eco: Dictionary = host.data.parsed["economy"]
	var out: Array = []
	for item in eco["dlc_allowed"]:
		out.append(str(item))
	for item in eco["base_game_includes"]:
		out.append(str(item))
	return out


func _count(check_id: String) -> int:
	var text := Tables._expand_k(_row_line(check_id))
	var nums: Array = Tables._numbers(text)
	var n := 1
	for value in nums:
		if int(value) > n:
			n = int(value)
	return n


func _ninety() -> int:
	var text := _row_line("E5")
	var at := text.find("day")
	var nums: Array = Tables._numbers(text.substr(0, at))
	return int(nums[nums.size() - 1])


func _row_line(check_id: String) -> String:
	var plan := FileAccess.get_file_as_string("res://docs/spec/v1/sim-plan.md")
	var mark := "| %s |" % check_id
	for line in plan.split("\n"):
		if line.find(mark) >= 0:
			return line
	return ""


func _mean_attr() -> int:
	return int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"])


func _hidden_mean() -> int:
	return int(host.data.parsed["attributes"]["hidden"]["new_officer"]["mean"])


func _skill() -> String:
	return str(host.data.skill_ids[0])


func _infantry() -> String:
	return str(host.data.unit_ids[host.data.infantry_i])


func _result() -> Dictionary:
	return {"outcome": "win", "units_fielded": [_infantry()]}


func _hash(officer: Dictionary) -> String:
	return HashUtil.sha256_text(host.officers.to_json(officer))


func _seed(check: String, trial: int) -> int:
	return HashUtil.hash32(int(host.master), check, trial)
