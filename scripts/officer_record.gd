extends RefCounted
## Officer record and the fixed after-ranked-battle order (spec §17).
## resolve_battle is not called. Skirmish and replay pass mode "skirmish" or
## "replay" and leave the record unchanged. A taken scenario may set
## wisdom_win_mult on the result; it scales Wisdom on a win only.

const HashUtil = preload("res://scripts/hash_util.gd")
const PortableMath = preload("res://scripts/portable_math.gd")
const AccountDay = preload("res://scripts/account_day.gd")

var _d


func _init(balance) -> void:
	_d = balance


func round_half(x: float) -> int:
	return int(floor(x + _d.half))


func unit_gauss(rng: RandomNumberGenerator) -> float:
	return _gauss(rng)


func roll_normal(rng: RandomNumberGenerator, spec: Dictionary) -> int:
	return _roll_normal(rng, spec)


func finish_bred(officer_id, attrs: Dictionary, hidden: Dictionary, generation: int) -> Dictionary:
	var officer: Dictionary = _assemble(officer_id, attrs, hidden)
	officer["generation"] = generation
	return officer


func new_officer(seed: int, officer_id) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var spec: Dictionary = _d.parsed["attributes"]["innate"]["new_officer"]
	var hidden_spec: Dictionary = _d.parsed["attributes"]["hidden"]["new_officer"]
	var attrs := {}
	for id in _d.innate_ids:
		attrs[id] = _roll_normal(rng, spec)
	var hidden := {}
	for id in _d.hidden_ids:
		hidden[id] = _roll_normal(rng, hidden_spec)
	return _assemble(officer_id, attrs, hidden)


func officer_with_intelligence(officer_id, intelligence: int) -> Dictionary:
	var spec: Dictionary = _d.parsed["attributes"]["innate"]["new_officer"]
	var fill := round_half(float(spec["mean"]))
	var attrs := {}
	for id in _d.innate_ids:
		attrs[id] = fill
	attrs["intelligence"] = intelligence
	var hidden_spec: Dictionary = _d.parsed["attributes"]["hidden"]["new_officer"]
	var hidden_fill := round_half(float(hidden_spec["mean"]))
	var hidden := {}
	for id in _d.hidden_ids:
		hidden[id] = hidden_fill
	return _assemble(officer_id, attrs, hidden)


func _assemble(officer_id, attrs: Dictionary, hidden: Dictionary) -> Dictionary:
	var innate: Dictionary = _d.parsed["attributes"]["innate"]
	var wis: Dictionary = _d.parsed["attributes"]["wisdom"]
	var intelligence := int(attrs["intelligence"])
	var wisdom := float(intelligence) * float(wis["start_mult_of_intelligence"])
	var skills := {}
	var start: Dictionary = _d.parsed["skills"]["starting_value"]
	var start_min := int(start["min"])
	for id in _d.skill_ids:
		var row: Dictionary = _d.parsed["skills"]["skills"][id]
		var raw := _starting_skill(attrs, row)
		var rounded := round_half(raw)
		if rounded < start_min:
			rounded = start_min
		skills[id] = rounded
	var ranks: Array = _d.parsed["ranks"]["ranks"]
	return {
		"v": 1,
		"id": officer_id,
		"generation": 0,
		"rank_id": str(ranks[0]["id"]),
		"battles": 0,
		"wins": 0,
		"losses": 0,
		"draws": 0,
		"wisdom": wisdom,
		"attrs": attrs,
		"hidden": hidden,
		"skills": skills,
		"traits": {"strength": null, "weakness": null, "hidden": null},
		"reveals": [],
		"reveal_counts": {},
	}


func _starting_skill(attrs: Dictionary, row: Dictionary) -> float:
	# spec §4: round(0.25 * primary + 0.10 * secondary). The two weights are
	# the leading coefficients of skills.starting_value.formula.
	var formula := str(_d.parsed["skills"]["starting_value"]["formula"])
	var weights := _formula_weights(formula)
	var primary := float(attrs[str(row["primary"])])
	var secondary := float(attrs[str(row["secondary"])])
	return weights[0] * primary + weights[1] * secondary


func _formula_weights(formula: String) -> Array:
	var nums: Array = []
	var digits := "0123456789"
	var i := 0
	while i < formula.length():
		var c := formula.substr(i, 1)
		if digits.find(c) >= 0 or c == ".":
			var buf := ""
			while i < formula.length():
				var d := formula.substr(i, 1)
				if digits.find(d) >= 0 or d == ".":
					buf += d
					i += 1
				else:
					break
			nums.append(float(buf))
			continue
		i += 1
	if nums.size() < "ab".length():
		return [0.0, 0.0]
	return [float(nums[0]), float(nums[1])]


func _roll_normal(rng: RandomNumberGenerator, spec: Dictionary) -> int:
	var g := float(spec["mean"]) + _gauss(rng) * float(spec["sd"])
	var rolled := round_half(g)
	var lo := int(spec["min"])
	var hi := int(spec["max"])
	if rolled < lo:
		return lo
	if rolled > hi:
		return hi
	return rolled


func _gauss(rng: RandomNumberGenerator) -> float:
	var u1 := rng.randf()
	var u2 := rng.randf()
	if u1 < _d.tiny:
		u1 = _d.tiny
	return sqrt(float("-2") * PortableMath.ln(u1)) * PortableMath.cos(TAU * u2)


func pack(officer: Dictionary) -> Dictionary:
	var out: Dictionary = officer.duplicate(true)
	out.erase("_trace")
	out.erase("seed2")
	return out


func to_json(officer: Dictionary) -> String:
	return HashUtil.json_text(pack(officer))


func from_json(text: String) -> Dictionary:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {}
	return parsed


func after_ranked_battle(officer: Dictionary, battle_result: Dictionary, seed: int) -> Dictionary:
	return after_battle(officer, battle_result, seed, "ranked")


func after_battle(officer: Dictionary, battle_result: Dictionary, seed: int, mode: String) -> Dictionary:
	var out: Dictionary = officer.duplicate(true)
	if bool(officer.get("ghost", false)):
		out["_trace"] = [{"step": 0, "skipped": "ghost"}]
		out["seed2"] = 0
		return out
	if mode != "ranked":
		out["_trace"] = [{"step": 0, "skipped": mode}]
		out["seed2"] = 0
		return out
	var parts := _result_parts(battle_result)
	var outcome := str(parts["outcome"])
	# 1. Record the result and the reveals.
	out["battles"] = int(out["battles"]) + 1
	if outcome == "win":
		out["wins"] = int(out["wins"]) + 1
	elif outcome == "loss":
		out["losses"] = int(out["losses"]) + 1
	else:
		out["draws"] = int(out["draws"]) + 1
	var reveals: Array = parts["reveals"]
	for rev in reveals:
		if rev is Dictionary:
			var copy: Dictionary = (rev as Dictionary).duplicate(true)
			(out["reveals"] as Array).append(copy)
			var key := "%s:%s" % [str(copy.get("kind", "")), str(copy.get("id", ""))]
			out["reveal_counts"][key] = int(out["reveal_counts"].get(key, 0)) + 1
	var trace: Array = []
	var step_n := 0
	step_n += 1
	trace.append({
		"step": step_n,
		"wisdom": float(out["wisdom"]),
		"battles": int(out["battles"]),
		"wins": int(out["wins"]),
		"rank_id": str(out["rank_id"]),
	})
	# Wisdom growth. Promotion below sees this value.
	out["wisdom"] = _wisdom_after(out, outcome, float(parts["wisdom_win_mult"]))
	step_n += 1
	trace.append({"step": step_n, "wisdom": float(out["wisdom"]), "rank_id": str(out["rank_id"])})
	# Battle practice.
	_practice(out, parts["units_fielded"])
	step_n += 1
	trace.append({"step": step_n, "wisdom": float(out["wisdom"]), "rank_id": str(out["rank_id"])})
	# Attribute growth on its own RNG. seed2 does not touch the other steps
	# except the attributes themselves.
	var seed2 := HashUtil.hash32(seed, str(out["id"]), 0)
	var grown: String = _grow_attribute(out, seed2)
	step_n += 1
	trace.append({
		"step": step_n,
		"wisdom": float(out["wisdom"]),
		"rank_id": str(out["rank_id"]),
		"grown": grown,
		"seed2": seed2,
	})
	# Promotion. It sees this battle's counts and the Wisdom gained above.
	var before_rank := str(out["rank_id"])
	_promote(out)
	step_n += 1
	trace.append({
		"step": step_n,
		"wisdom": float(out["wisdom"]),
		"battles": int(out["battles"]),
		"wins": int(out["wins"]),
		"rank_id": str(out["rank_id"]),
		"rank_before": before_rank,
	})
	out["_trace"] = trace
	out["seed2"] = seed2
	return out


func _result_parts(battle_result: Dictionary) -> Dictionary:
	var outcome := str(battle_result.get("outcome", ""))
	var fielded: Array = []
	var reveals: Array = []
	var mult := 1.0
	if battle_result.has("wisdom_win_mult"):
		mult = float(battle_result["wisdom_win_mult"])
	if battle_result.has("growth_inputs"):
		var side := str(battle_result.get("side", ""))
		var growth: Dictionary = battle_result["growth_inputs"]
		var outcomes: Dictionary = growth.get("outcome", {})
		if side != "" and outcomes.has(side):
			outcome = str(outcomes[side])
		var units: Dictionary = growth.get("units_fielded", {})
		if side != "" and units.has(side):
			fielded = units[side]
		elif battle_result.has("units_fielded"):
			fielded = battle_result["units_fielded"]
	elif battle_result.has("units_fielded"):
		fielded = battle_result["units_fielded"]
	if battle_result.has("reveals"):
		var side_filter := str(battle_result.get("side", ""))
		for rev in battle_result["reveals"]:
			if not (rev is Dictionary):
				continue
			if side_filter != "" and str(rev.get("side", side_filter)) != side_filter:
				continue
			reveals.append(rev)
	return {
		"outcome": outcome,
		"units_fielded": fielded,
		"reveals": reveals,
		"wisdom_win_mult": mult,
	}


func wisdom_cap(intelligence: int) -> float:
	var wis: Dictionary = _d.parsed["attributes"]["wisdom"]
	var cap := float(wis["cap_base"]) + float(wis["cap_per_intelligence_point"]) * float(intelligence)
	var hard := float(wis["hard_cap"])
	if cap > hard:
		return hard
	return cap


func _wisdom_after(officer: Dictionary, outcome: String, win_mult: float) -> float:
	var wis: Dictionary = _d.parsed["attributes"]["wisdom"]
	var intelligence := int(officer["attrs"]["intelligence"])
	var cap := wisdom_cap(intelligence)
	var current := float(officer["wisdom"])
	var room := 1.0 - current / cap
	if room < 0.0:
		room = 0.0
	var gain := (float(wis["base_gain"]) + float(wis["gain_per_intelligence_point"]) * float(intelligence)) * room
	var mults: Dictionary = wis["outcome_mult"]
	gain *= float(mults.get(outcome, mults["draw"]))
	gain *= _trait_mult(officer, "wisdom_gain_mult")
	if outcome == "win":
		gain *= win_mult
	var next := current + gain
	if next > cap:
		return cap
	return next


func empty_account_day(day_index: int) -> Dictionary:
	return AccountDay.empty(day_index)


func empty_training_day() -> Dictionary:
	return empty_account_day(0)


func try_ranked(officer: Dictionary, battle_result: Dictionary, seed: int, day: Dictionary) -> Dictionary:
	var cap := int(_d.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	var kept_officer: Dictionary = officer.duplicate(true)
	var kept_day: Dictionary = day.duplicate(true)
	if int(day.get("ranked", 0)) >= cap:
		return {"ok": false, "reason": "daily_ranked_cap", "officer": kept_officer, "day": kept_day}
	var out := after_ranked_battle(officer, battle_result, seed)
	var next: Dictionary = day.duplicate(true)
	next["ranked"] = int(next.get("ranked", 0)) + 1
	return {"ok": true, "reason": "", "officer": out, "day": next}


func apply_battle(officer: Dictionary, battle_result: Dictionary, seed: int, day: Dictionary, mode: String) -> Dictionary:
	if mode == "ranked":
		return try_ranked(officer, battle_result, seed, day)
	var kept_day: Dictionary = day.duplicate(true)
	var out := after_battle(officer, battle_result, seed, mode)
	return {"ok": true, "reason": mode, "officer": out, "day": kept_day}


func train_click(officer: Dictionary, skill_id: String, day: Dictionary) -> Dictionary:
	# One click adds gain_per_click × aptitude × band × training_mult.
	# The gain stays fractional (§4's example is +1.9). floor(x+0.5) is the
	# round used when a formula says round, not on this running total.
	var limits: Dictionary = _d.parsed["skills"]["training"]
	var account_cap := int(limits["clicks_per_day_account"])
	var officer_cap := int(limits["clicks_per_day_per_officer"])
	var kept_officer: Dictionary = officer.duplicate(true)
	var kept_day: Dictionary = day.duplicate(true)
	if bool(officer.get("ghost", false)):
		return {"ok": false, "reason": "ghost", "officer": kept_officer, "day": kept_day}
	var oid := str(officer.get("id", ""))
	var used := int(day.get("clicks", 0))
	var mine := int((day.get("by_officer", {}) as Dictionary).get(oid, 0))
	if not _d.parsed["skills"]["skills"].has(skill_id):
		return {"ok": false, "reason": "unknown_skill", "officer": kept_officer, "day": kept_day}
	if used >= account_cap:
		return {"ok": false, "reason": "daily_account_cap", "officer": kept_officer, "day": kept_day}
	if mine >= officer_cap:
		return {"ok": false, "reason": "daily_officer_cap", "officer": kept_officer, "day": kept_day}
	var out: Dictionary = officer.duplicate(true)
	var now := float(out["skills"][skill_id])
	var add := float(limits["gain_per_click"]) * _aptitude(out, skill_id) * _band(now) * _trait_mult(out, "training_mult")
	var nxt := now + add
	var cap := float(_d.parsed["skills"]["hard_cap"])
	if nxt > cap:
		nxt = cap
	out["skills"][skill_id] = nxt
	var next_day: Dictionary = day.duplicate(true)
	if not (next_day.get("by_officer") is Dictionary):
		next_day["by_officer"] = {}
	next_day["clicks"] = used + 1
	next_day["by_officer"][oid] = mine + 1
	return {"ok": true, "reason": "", "officer": out, "day": next_day, "gain": add}


func _practice(officer: Dictionary, fielded: Array) -> void:
	var practice: Dictionary = _d.parsed["skills"]["battle_practice"]
	var wanted := {}
	for id in practice["skills_always_practised"]:
		wanted[str(id)] = true
	var by_unit: Dictionary = practice["unit_skills"]
	for unit in fielded:
		var skills = by_unit.get(str(unit), [])
		for id in skills:
			wanted[str(id)] = true
	var trained := _trait_mult(officer, "training_mult")
	var per := float(practice["gain_per_battle"])
	var cap := float(_d.parsed["skills"]["hard_cap"])
	for id in wanted.keys():
		var now := float(officer["skills"][id])
		var add := per * _aptitude(officer, str(id)) * _band(now) * trained
		var nxt := now + add
		if nxt > cap:
			nxt = cap
		officer["skills"][id] = nxt


func _aptitude(officer: Dictionary, skill_id: String) -> float:
	var apt: Dictionary = _d.parsed["skills"]["aptitude"]
	var row: Dictionary = _d.parsed["skills"]["skills"][skill_id]
	var attrs: Dictionary = officer["attrs"]
	var scale := float("100")
	var weighted := float(apt["primary_weight"]) * float(attrs[str(row["primary"])])
	weighted += float(apt["secondary_weight"]) * float(attrs[str(row["secondary"])])
	weighted += float(apt["natural_affinity_weight"]) * float(attrs["natural_affinity"])
	return float(apt["base"]) + weighted / scale


func _band(skill_value: float) -> float:
	for row in _d.parsed["skills"]["bands"]:
		if skill_value < float(row["below"]):
			return float(row["mult"])
	return 0.0


func _grow_attribute(officer: Dictionary, seed2: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed2
	var ids: PackedStringArray = _d.innate_ids
	var pick := rng.randi_range(0, ids.size() - 1)
	var id := str(ids[pick])
	var attrs: Dictionary = officer["attrs"]
	var current := int(attrs[id])
	var chance := _growth_chance(current)
	if rng.randf() < chance:
		var cap := int(_d.parsed["attributes"]["innate"]["hard_cap"])
		var nxt := current + int(_d.parsed["attributes"]["innate"]["battle_growth"]["amount"])
		if nxt > cap:
			nxt = cap
		attrs[id] = nxt
	return id


func _growth_chance(current: int) -> float:
	var rows: Array = _d.parsed["attributes"]["innate"]["battle_growth"]["chance_by_current_value"]
	for row in rows:
		if current < int(row["below"]):
			return float(row["chance"])
	return 0.0


func promote_if_ready(officer: Dictionary) -> Dictionary:
	var out: Dictionary = officer.duplicate(true)
	_promote(out)
	return out


func _promote(officer: Dictionary) -> void:
	var ranks: Array = _d.parsed["ranks"]["ranks"]
	var idx := -1
	for i in ranks.size():
		if str(ranks[i]["id"]) == str(officer["rank_id"]):
			idx = i
	if idx < 0 or idx + 1 >= ranks.size():
		return
	var req = ranks[idx]["promote_to_next"]
	if req == null or not (req is Dictionary):
		return
	if int(officer["battles"]) < int(req["battles"]):
		return
	if int(officer["wins"]) < int(req["wins"]):
		return
	if float(officer["wisdom"]) < float(req["wisdom"]):
		return
	officer["rank_id"] = str(ranks[idx + 1]["id"])


func _trait_mult(officer: Dictionary, key: String) -> float:
	var mult := 1.0
	var traits: Dictionary = officer.get("traits", {})
	for slot in ["strength", "weakness"]:
		var id = traits.get(slot, null)
		if id == null or str(id) == "":
			continue
		var row = _d.trait_by_id.get(str(id), null)
		if row == null or not (row is Dictionary):
			continue
		var effect: Dictionary = row.get("effect", {})
		if effect.has(key):
			mult *= float(effect[key])
	return mult
