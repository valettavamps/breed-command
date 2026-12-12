extends RefCounted
## Breeding core (spec §7). Pure: callers pass the seed, the pedigree and the
## day. The same seed reproduces the same child. Inbreeding is applied only
## from the recorded pedigree handed in.

const HashUtil = preload("res://scripts/hash_util.gd")
const PortableMath = preload("res://scripts/portable_math.gd")
const AccountDay = preload("res://scripts/account_day.gd")

var _d
var _off


func _init(balance, officers) -> void:
	_d = balance
	_off = officers


func slots() -> Array:
	return ["strength", "weakness", "hidden"]


func empty_barracks() -> Dictionary:
	return {"living": {}, "ghosts": {}}


func empty_day(day_index: int) -> Dictionary:
	return AccountDay.empty(day_index)


func pedigree(barracks: Dictionary) -> Dictionary:
	var ped: Dictionary = {}
	for id in (barracks["ghosts"] as Dictionary).keys():
		ped[str(id)] = barracks["ghosts"][id]
	for id in (barracks["living"] as Dictionary).keys():
		ped[str(id)] = barracks["living"][id]
	return ped


func shaped(officer_id: String, innate: int, hidden_value: int) -> Dictionary:
	var attrs := {}
	for id in _d.innate_ids:
		attrs[id] = innate
	var hidden := {}
	for id in _d.hidden_ids:
		hidden[id] = hidden_value
	var officer: Dictionary = _off.finish_bred(officer_id, attrs, hidden, 0)
	officer["parents"] = []
	officer["alleles"] = _placeholder_alleles()
	officer["traits"] = _expressed_homo(officer["alleles"])
	officer["house"] = ""
	officer["name"] = officer_id
	officer["rank_id"] = str(_d.parsed["breeding"]["offspring_rank"])
	return officer


func founder(seed: int, officer_id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return _from_rng(rng, officer_id, true)


func starter_roster(account_id: String, house: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = HashUtil.fnv32("%s|%s" % [_starter_label(), account_id])
	var count := int(_d.parsed["breeding"]["starter_roster"]["count"])
	var cap_tries := _max_tries()
	var officers: Array = []
	var max_draws := 0
	for i in count:
		var draws := 0
		var made: Dictionary = {}
		while draws < cap_tries:
			draws += 1
			made = _from_rng(rng, "%s-%d" % [account_id, i], true)
			made["house"] = house
			if _variety_ok(officers, made):
				break
		if draws > max_draws:
			max_draws = draws
		officers.append(made)
	return {"officers": officers, "max_draws": max_draws}


func visible_from_noise(p1: float, p2: float, noise: float, add: float) -> int:
	var spec: Dictionary = _d.parsed["breeding"]["attributes"]
	var mid: float = (p1 + p2) * _d.half
	var center: float = mid + float(spec["regression_strength"]) * (float(spec["regression_target"]) - mid)
	var raw: float = center + noise + add
	var innate: Dictionary = _d.parsed["attributes"]["innate"]
	if bool(spec["apply_soft_cap"]) and raw > float(innate["soft_cap"]):
		var base := float(innate["soft_cap"])
		if mid > base:
			base = mid
		if raw > base:
			raw = base + (raw - base) * float(innate["soft_cap_compression"])
	return _clamp_stat(_off.round_half(raw), int(innate["min"]), int(innate["hard_cap"]))


func preview(a: Dictionary, b: Dictionary, ped: Dictionary) -> Dictionary:
	# p10/p50/p90 of the child formula, read off the normal quantile.
	# The soft cap and the round are the same ones conceive applies.
	var rel := relation(a, b, ped)
	var penalty: Dictionary = _penalty(rel)
	var add := float(penalty["attribute_add"])
	var sdm := float(penalty["noise_sd_mult"])
	var noise: Dictionary = _d.parsed["breeding"]["attributes"]["noise"]
	var hidden_noise: Dictionary = _d.parsed["breeding"]["hidden_attributes"]["noise"]
	var marks: Array = _d.parsed["breeding"]["preview"]["show_percentiles"]
	var zs := {}
	for mark in marks:
		zs[int(mark)] = _inv_norm(_as_fraction(float(mark)))
	var attributes := {}
	for id in _d.innate_ids:
		var row := {}
		for mark in marks:
			var draw: float = _clamp_mag(float(zs[int(mark)]) * float(noise["sd"]) * sdm, float(noise["clamp"]) * sdm)
			row[int(mark)] = visible_from_noise(float(a["attrs"][id]), float(b["attrs"][id]), draw, add)
		attributes[str(id)] = row
	var hidden := {}
	for id in _d.hidden_ids:
		var row := {}
		for mark in marks:
			var draw: float = _clamp_mag(float(zs[int(mark)]) * float(hidden_noise["sd"]), float(hidden_noise["clamp"]))
			row[int(mark)] = hidden_from_noise(float(a["hidden"][id]), float(b["hidden"][id]), draw)
		hidden[str(id)] = row
	return {"attributes": attributes, "hidden": hidden, "trait_odds": _trait_odds(a, b, ped)}


func carrier_text(officer: Dictionary, ped: Dictionary, slot: String) -> String:
	var shown := str(officer["traits"][slot])
	var carried := ""
	for allele in officer["alleles"][slot]:
		if str(allele) != shown:
			carried = str(allele)
	if carried == "":
		return ""
	if _allele_known(officer, carried, ped):
		return "carries " + str(_d.trait_by_id[carried]["name"])
	return "carries: " + _unknown_allele()


func hidden_from_noise(p1: float, p2: float, noise: float) -> int:
	var spec: Dictionary = _d.parsed["breeding"]["hidden_attributes"]
	var mid: float = (p1 + p2) * _d.half
	var center: float = mid + float(spec["regression_strength"]) * (float(spec["regression_target"]) - mid)
	var hidden: Dictionary = _d.parsed["attributes"]["hidden"]
	return _clamp_stat(_off.round_half(center + noise), int(hidden["min"]), int(hidden["max"]))


func draw_genes(rng: RandomNumberGenerator) -> Dictionary:
	var alleles := {}
	var shown := {}
	for slot in slots():
		var pair: Array = [draw_allele(slot, rng), draw_allele(slot, rng)]
		alleles[slot] = pair
		shown[slot] = express(pair, rng)
	return {"alleles": alleles, "traits": shown}


func draw_allele(slot: String, rng: RandomNumberGenerator) -> String:
	var ids: PackedStringArray = _ids_for(slot)
	if slot != "hidden":
		return str(ids[rng.randi_range(0, ids.size() - 1)])
	return _draw_hidden(rng)


func inherit_pair(a_pair: Array, b_pair: Array, slot: String, rng: RandomNumberGenerator) -> Array:
	var chance := float(_d.parsed["traits"]["rules"]["mutation_chance_per_allele"])
	var out: Array = []
	for pair in [a_pair, b_pair]:
		var picked := str(pair[rng.randi_range(0, pair.size() - 1)])
		if rng.randf() < chance:
			picked = draw_allele(slot, rng)
		out.append(picked)
	return out


func express(pair: Array, rng: RandomNumberGenerator) -> String:
	var doms: Array = []
	for allele in pair:
		var row: Dictionary = _d.trait_by_id[str(allele)]
		if str(row["dominance"]) == "dominant":
			doms.append(str(allele))
	var pool: Array = pair
	if doms.size() > 0:
		pool = doms
	if pool.size() < "ab".length() or str(pool[0]) == str(pool[1]):
		return str(pool[0])
	return str(pool[rng.randi_range(0, pool.size() - 1)])


func relation(a: Dictionary, b: Dictionary, ped: Dictionary) -> String:
	var ida := str(a["id"])
	var idb := str(b["id"])
	if ida == idb:
		return ""
	var pa := _recorded_parents(ida, ped)
	var pb := _recorded_parents(idb, ped)
	if pa.has(idb) or pb.has(ida):
		return "parent_child_or_siblings"
	if pa.is_empty() or pb.is_empty():
		return ""
	var shared := 0
	for pid in pa:
		if pb.has(pid):
			shared += 1
	if shared >= "ab".length():
		return "parent_child_or_siblings"
	if shared == 1:
		return "half_siblings"
	var ga := _grandparents(pa, ped)
	var gb := _grandparents(pb, ped)
	for gid in ga:
		if gb.has(gid):
			return "cousins"
	return ""


func conceive(a: Dictionary, b: Dictionary, seed: int, ped: Dictionary, child_id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rel := relation(a, b, ped)
	var penalty := _penalty(rel)
	var add := float(penalty["attribute_add"])
	var sdm := float(penalty["noise_sd_mult"])
	var noise: Dictionary = _d.parsed["breeding"]["attributes"]["noise"]
	var hidden_noise: Dictionary = _d.parsed["breeding"]["hidden_attributes"]["noise"]
	var attrs := {}
	for id in _d.innate_ids:
		var n := _noise(rng, float(noise["sd"]) * sdm, float(noise["clamp"]) * sdm)
		attrs[id] = visible_from_noise(float(a["attrs"][id]), float(b["attrs"][id]), n, add)
	var hidden := {}
	for id in _d.hidden_ids:
		var n := _noise(rng, float(hidden_noise["sd"]), float(hidden_noise["clamp"]))
		hidden[id] = hidden_from_noise(float(a["hidden"][id]), float(b["hidden"][id]), n)
	var alleles := {}
	var shown := {}
	for slot in slots():
		var pair: Array = inherit_pair(a["alleles"][slot], b["alleles"][slot], slot, rng)
		alleles[slot] = pair
		shown[slot] = express(pair, rng)
	var gen := int(a.get("generation", 0))
	if int(b.get("generation", 0)) > gen:
		gen = int(b.get("generation", 0))
	gen += 1
	var child: Dictionary = _off.finish_bred(child_id, attrs, hidden, gen)
	child["parents"] = [str(a["id"]), str(b["id"])]
	child["alleles"] = alleles
	child["traits"] = shown
	child["house"] = str(a.get("house", ""))
	child["name"] = child_id
	child["rank_id"] = str(_d.parsed["breeding"]["offspring_rank"])
	return child


func try_breed(a: Dictionary, b: Dictionary, seed: int, day: Dictionary, barracks: Dictionary, child_id: String, house_side: String) -> Dictionary:
	var kept_day: Dictionary = day.duplicate(true)
	var kept_bar: Dictionary = barracks.duplicate(true)
	var ida := str(a.get("id", ""))
	var idb := str(b.get("id", ""))
	if ida == idb:
		return _refuse("same_officer", kept_day, kept_bar)
	var living: Dictionary = barracks["living"]
	if not living.has(ida) or not living.has(idb):
		return _refuse("not_living", kept_day, kept_bar)
	var stored_a: Dictionary = living[ida]
	var stored_b: Dictionary = living[idb]
	if bool(stored_a.get("ghost", false)) or bool(stored_b.get("ghost", false)):
		return _refuse("ghost", kept_day, kept_bar)
	var limits: Dictionary = _d.parsed["breeding"]["limits"]
	if int(day.get("breeds", 0)) >= int(limits["breeds_per_day_account"]):
		return _refuse("daily_account_cap", kept_day, kept_bar)
	if int(stored_a.get("battles", 0)) < int(limits["min_battles_to_breed"]) or int(stored_b.get("battles", 0)) < int(limits["min_battles_to_breed"]):
		return _refuse("needs_battles", kept_day, kept_bar)
	if not _cooled(stored_a, day) or not _cooled(stored_b, day):
		return _refuse("parent_cooldown", kept_day, kept_bar)
	if living.size() >= int(_d.parsed["breeding"]["roster"]["cap"]):
		return _refuse("roster_cap", kept_day, kept_bar)
	var child: Dictionary = conceive(stored_a, stored_b, seed, pedigree(barracks), child_id)
	if str(house_side) == "b":
		child["house"] = str(stored_b.get("house", ""))
	var next: Dictionary = barracks.duplicate(true)
	var copy_a: Dictionary = next["living"][ida]
	var copy_b: Dictionary = next["living"][idb]
	copy_a["last_breed_day"] = int(day["day"])
	copy_b["last_breed_day"] = int(day["day"])
	next["living"][child_id] = child.duplicate(true)
	var next_day: Dictionary = day.duplicate(true)
	next_day["breeds"] = int(next_day.get("breeds", 0)) + 1
	return {
		"ok": true,
		"reason": "",
		"child": child,
		"day": next_day,
		"barracks": next,
	}


func release(barracks: Dictionary, officer_id: String) -> Dictionary:
	var kept: Dictionary = barracks.duplicate(true)
	var living: Dictionary = barracks["living"]
	if not living.has(officer_id):
		return {"ok": false, "reason": "not_living", "barracks": kept}
	var next: Dictionary = barracks.duplicate(true)
	var ghost: Dictionary = (next["living"][officer_id] as Dictionary).duplicate(true)
	ghost["ghost"] = true
	next["living"].erase(officer_id)
	next["ghosts"][officer_id] = ghost
	return {"ok": true, "reason": "", "barracks": next, "ghost": ghost}


func admit(barracks: Dictionary, officer: Dictionary) -> Dictionary:
	var kept: Dictionary = barracks.duplicate(true)
	var oid := str(officer.get("id", ""))
	if bool(officer.get("ghost", false)):
		return {"ok": false, "reason": "ghost", "barracks": kept}
	if (barracks["living"] as Dictionary).has(oid) or (barracks["ghosts"] as Dictionary).has(oid):
		return {"ok": false, "reason": "duplicate", "barracks": kept}
	if (barracks["living"] as Dictionary).size() >= int(_d.parsed["breeding"]["roster"]["cap"]):
		return {"ok": false, "reason": "roster_cap", "barracks": kept}
	var next: Dictionary = barracks.duplicate(true)
	next["living"][oid] = officer.duplicate(true)
	return {"ok": true, "reason": "", "barracks": next}


func mean_innate(officer: Dictionary) -> float:
	var total := 0.0
	for id in _d.innate_ids:
		total += float(officer["attrs"][id])
	return total / float(_d.innate_ids.size())


func _from_rng(rng: RandomNumberGenerator, officer_id: String, founder_rank: bool) -> Dictionary:
	var attrs := {}
	var innate_spec: Dictionary = _d.parsed["attributes"]["innate"]["new_officer"]
	for id in _d.innate_ids:
		attrs[id] = _off.roll_normal(rng, innate_spec)
	var hidden := {}
	var hidden_spec: Dictionary = _d.parsed["attributes"]["hidden"]["new_officer"]
	for id in _d.hidden_ids:
		hidden[id] = _off.roll_normal(rng, hidden_spec)
	var genes: Dictionary = draw_genes(rng)
	var alleles: Dictionary = genes["alleles"]
	var shown: Dictionary = genes["traits"]
	var officer: Dictionary = _off.finish_bred(officer_id, attrs, hidden, 0)
	officer["parents"] = []
	officer["alleles"] = alleles
	officer["traits"] = shown
	officer["house"] = ""
	officer["name"] = officer_id
	if founder_rank:
		officer["rank_id"] = str(_d.parsed["breeding"]["starter_roster"]["rank"])
	return officer


func _noise(rng: RandomNumberGenerator, sd: float, lim: float) -> float:
	return _clamp_mag(_off.unit_gauss(rng) * sd, lim)


func _clamp_mag(x: float, lim: float) -> float:
	if x > lim:
		return lim
	if x < -lim:
		return -lim
	return x


func _clamp_stat(rolled: int, lo: int, hi: int) -> int:
	if rolled < lo:
		return lo
	if rolled > hi:
		return hi
	return rolled


func _penalty(rel: String) -> Dictionary:
	if rel == "":
		return {"attribute_add": 0, "noise_sd_mult": 1}
	return _d.parsed["breeding"]["inbreeding"][rel]


func _cooled(officer: Dictionary, day: Dictionary) -> bool:
	var last = officer.get("last_breed_day", null)
	if last == null:
		return true
	var wait := int(_d.parsed["breeding"]["limits"]["parent_cooldown_days"])
	return int(day["day"]) - int(last) >= wait


func _refuse(reason: String, day: Dictionary, barracks: Dictionary) -> Dictionary:
	return {"ok": false, "reason": reason, "child": null, "day": day, "barracks": barracks}


func _recorded_parents(oid: String, ped: Dictionary) -> Array:
	if not ped.has(oid):
		return []
	var rec = ped[oid]
	if rec is Dictionary:
		var parents = (rec as Dictionary).get("parents", [])
		if parents is Array:
			return parents
	return []


func _grandparents(parent_ids: Array, ped: Dictionary) -> Array:
	var out: Array = []
	for pid in parent_ids:
		for gid in _recorded_parents(str(pid), ped):
			if not out.has(gid):
				out.append(gid)
	return out


func _ids_for(slot: String) -> PackedStringArray:
	if slot == "strength":
		return _d.strength_ids
	if slot == "weakness":
		return _d.weakness_ids
	return _d.hidden_trait_ids


func _draw_hidden(rng: RandomNumberGenerator) -> String:
	var none_id := _none_id()
	var weights: Array = _allele_weights()
	var none_w := int(weights[0])
	var other_w := int(weights[1])
	var total := 0
	var bag: Array = []
	for id in _d.hidden_trait_ids:
		var w := other_w
		if str(id) == none_id:
			w = none_w
		bag.append(w)
		total += w
	var pick := rng.randi_range(0, total - 1)
	var acc := 0
	for i in _d.hidden_trait_ids.size():
		acc += int(bag[i])
		if pick < acc:
			return str(_d.hidden_trait_ids[i])
	return str(_d.hidden_trait_ids[_d.hidden_trait_ids.size() - 1])


func _placeholder_alleles() -> Dictionary:
	return {
		"strength": [str(_d.strength_ids[0]), str(_d.strength_ids[0])],
		"weakness": [str(_d.weakness_ids[0]), str(_d.weakness_ids[0])],
		"hidden": [_none_id(), _none_id()],
	}


func _expressed_homo(alleles: Dictionary) -> Dictionary:
	return {
		"strength": str(alleles["strength"][0]),
		"weakness": str(alleles["weakness"][0]),
		"hidden": str(alleles["hidden"][0]),
	}


func _variety_ok(prior: Array, made: Dictionary) -> bool:
	var strength := str(made["traits"]["strength"])
	var weakness := str(made["traits"]["weakness"])
	for officer in prior:
		if str(officer["traits"]["strength"]) == strength or str(officer["traits"]["weakness"]) == weakness:
			return false
	return true


func _none_id() -> String:
	var text := str(_d.parsed["traits"]["rules"]["new_officer"])
	for id in _d.hidden_trait_ids:
		if text.find(str(id)) >= 0:
			return str(id)
	return ""


func _allele_weights() -> Array:
	return _numbers_in(str(_d.parsed["traits"]["rules"]["new_officer"]))


func _starter_label() -> String:
	var text := str(_d.parsed["breeding"]["starter_roster"]["seed"])
	var quoted := _quoted(text)
	return str(quoted[0])


func _max_tries() -> int:
	var text := str(_d.parsed["breeding"]["starter_roster"]["variety_rule"])
	var at := text.find("max")
	return int(_numbers_in(text.substr(at))[0])


func _quoted(text: String) -> Array:
	var out: Array = []
	var i := 0
	while i < text.length():
		var c := text.substr(i, 1)
		if c == "'" or c == "\"":
			var j := text.find(c, i + 1)
			if j < 0:
				break
			out.append(text.substr(i + 1, j - i - 1))
			i = j + 1
		else:
			i += 1
	return out


func _trait_odds(a: Dictionary, b: Dictionary, ped: Dictionary) -> Dictionary:
	var odds := {}
	for slot in slots():
		var known := {}
		for person in [a, b]:
			var shown := str(person["traits"][slot])
			if shown != "":
				known[shown] = true
			for allele in person["alleles"][slot]:
				if _allele_known(person, str(allele), ped):
					known[str(allele)] = true
		for allele in known.keys():
			var chance: float = _transmit_prob(a["alleles"][slot], b["alleles"][slot], str(allele))
			if chance > 0.0:
				odds[str(allele)] = chance
	return odds


func _transmit_prob(a_pair: Array, b_pair: Array, target: String) -> float:
	var piece: float = _d.half * _d.half
	var total := 0.0
	for i in a_pair.size():
		for j in b_pair.size():
			total += piece * _expression_weight([str(a_pair[i]), str(b_pair[j])], target)
	return total


func _expression_weight(pair: Array, target: String) -> float:
	var doms: Array = []
	for allele in pair:
		var row: Dictionary = _d.trait_by_id[str(allele)]
		if str(row["dominance"]) == "dominant":
			doms.append(str(allele))
	var pool: Array = pair
	if doms.size() > 0:
		pool = doms
	if pool.size() < "ab".length() or str(pool[0]) == str(pool[1]):
		if str(pool[0]) == target:
			return 1.0
		return 0.0
	var hits := 0
	if str(pool[0]) == target:
		hits += 1
	if str(pool[1]) == target:
		hits += 1
	return float(hits) * _d.half


func _allele_known(officer: Dictionary, allele: String, ped: Dictionary) -> bool:
	for slot in slots():
		if str(officer["traits"][slot]) == allele:
			return true
	for relative in _relatives(officer, ped):
		var shown: Dictionary = relative.get("traits", {})
		for slot in slots():
			if str(shown.get(slot, "")) == allele:
				return true
	return false


func _relatives(officer: Dictionary, ped: Dictionary) -> Array:
	var kids := {}
	for id in ped.keys():
		for pid in _recorded_parents(str(id), ped):
			var key := str(pid)
			if not kids.has(key):
				kids[key] = []
			(kids[key] as Array).append(str(id))
	var out: Array = []
	var seen := {str(officer["id"]): true}
	var queue: Array = [str(officer["id"])]
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		var nxt: Array = []
		for pid in _recorded_parents(cur, ped):
			nxt.append(str(pid))
		if kids.has(cur):
			for kid in kids[cur]:
				nxt.append(str(kid))
		for nid in nxt:
			if seen.has(str(nid)):
				continue
			seen[str(nid)] = true
			queue.append(str(nid))
			if ped.has(str(nid)) and ped[str(nid)] is Dictionary:
				out.append(ped[str(nid)])
	return out


func _unknown_allele() -> String:
	var text := str(_d.parsed["traits"]["rules"]["carrier_visibility"]["rule"])
	var i := text.length() - 1
	while i >= 0:
		var c := text.substr(i, 1)
		if c == "'" or c == "\"":
			var j := i - 1
			while j >= 0 and text.substr(j, 1) != c:
				j -= 1
			if j >= 0:
				return text.substr(j + 1, i - j - 1)
		i -= 1
	return ""


func _as_fraction(mark: float) -> float:
	var ten := "0123456789".length()
	return mark / float(ten * ten)


func _inv_norm(p: float) -> float:
	if abs(p - _d.half) <= _d.tiny:
		return 0.0
	var lo := -1.0
	var hi := 1.0
	while _phi(lo) > p:
		lo += lo
	while _phi(hi) < p:
		hi += hi
	for _step in "xxxxxxxxxxxxxxxxxxxx".length():
		var mid: float = (lo + hi) * _d.half
		if _phi(mid) < p:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * _d.half


func _phi(z: float) -> float:
	if z < 0.0:
		return 1.0 - _phi(-z)
	if z == 0.0:
		return _d.half
	var panels := "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx".length()
	var h: float = z / float(panels)
	var two := "ab".length()
	var four := two + two
	var sum: float = _pdf(0.0) + _pdf(z)
	var i := 1
	while i < panels:
		var w := two
		if i % two == 1:
			w = four
		sum += float(w) * _pdf(h * float(i))
		i += 1
	return _d.half + sum * h / float(two + 1)


func _pdf(x: float) -> float:
	return PortableMath.exp(-x * x * _d.half) / sqrt(TAU)


func _numbers_in(text: String) -> Array:
	var digits := "0123456789"
	var out: Array = []
	var i := 0
	while i < text.length():
		var c := text.substr(i, 1)
		if digits.find(c) >= 0:
			var buf := ""
			while i < text.length():
				var d := text.substr(i, 1)
				if digits.find(d) >= 0:
					buf += d
					i += 1
					continue
				if d == "." and i + 1 < text.length() and digits.find(text.substr(i + 1, 1)) >= 0:
					buf += d
					i += 1
					continue
				break
			out.append(float(buf))
			continue
		i += 1
	return out
