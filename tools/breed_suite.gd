extends RefCounted
## R1–R7, R9 and the breeding rules. Numbers come from the sim-plan bands
## and from data/*.json. R2 and R3 follow the published best×best procedure:
## no pedigree is recorded, so the inbreeding term stays at zero. R7 records
## the pedigree and measures that term.

const HashUtil = preload("res://scripts/hash_util.gd")
const Tables = preload("res://tools/spec_tables.gd")

var host
var _tick := 0


func _init(sim) -> void:
	host = sim


func build() -> Array:
	return [
		run_r1(), run_r2(), run_r3(), run_r4(), run_r4b(), run_r5(),
		run_r6(), run_r7(), run_r8(), run_r9(), run_r10(), run_d7(), run_limits(),
	]


func run_r1() -> Dictionary:
	print("R1")
	var mids: Array = _small_nums("R1")
	var n := _n()
	var soft := float(host.data.parsed["attributes"]["innate"]["soft_cap"])
	var window := 0.0
	var within_min := 0.0
	var sd_lo := 0.0
	var sd_hi := 0.0
	var sd_cap := 0.0
	for row in _bands("R1"):
		if bool(row["pm"]):
			window = float(row["value"])
		elif row["lo"] != null and row["hi"] != null:
			sd_lo = float(row["lo"])
			sd_hi = float(row["hi"])
		elif row["hi"] != null and row["lo"] == null:
			sd_cap = float(row["hi"])
		elif row["lo"] != null and row["hi"] == null:
			within_min = float(row["lo"])
	var rows := {}
	var ok := true
	var worst := 1.0
	for mid in mids:
		var xs: Array = []
		var left: Dictionary = host.breeding.shaped("L", int(mid), int(mid))
		var right: Dictionary = host.breeding.shaped("R", int(mid), int(mid))
		for trial in n:
			var child: Dictionary = host.breeding.conceive(left, right, _seed("R1-%d" % int(mid), trial), {}, "c")
			xs.append(int(child["attrs"]["intelligence"]))
		var inside := 0
		for x in xs:
			if abs(float(x) - float(mid)) <= window:
				inside += 1
		var rate := float(inside) / float(n)
		var sd := _pstdev(xs)
		var sd_ok := sd >= sd_lo and sd <= sd_hi
		if float(mid) >= soft:
			sd_ok = sd <= sd_cap
		if rate < within_min or not sd_ok:
			ok = false
		if rate < worst:
			worst = rate
		rows[str(mid)] = {"within": rate, "sd": sd, "mean": _mean(xs), "sd_ok": sd_ok}
	return host._pack("R1", "within_midparent", worst, {"min": within_min, "window": window, "sd": [sd_lo, sd_hi], "sd_at_soft_cap": sd_cap}, ok, n, rows)


func run_r2() -> Dictionary:
	print("R2")
	var nums: Array = _setup_nums("R2")
	var roster_n := int(nums[0])
	var gens := int(nums[1])
	var gain_min := float(_bands("R2")[0]["lo"])
	var trials := int(float(_n()) / float(gens))
	if trials < 1:
		trials = 1
	var by_gen: Array = []
	for _g in gens:
		by_gen.append([])
	for trial in trials:
		var roster: Array = []
		for k in roster_n:
			roster.append(host.breeding.founder(_seed("R2f-%d" % k, trial), "f-%d-%d" % [trial, k]))
		for g in gens:
			roster.sort_custom(Callable(self, "_better"))
			var kid: Dictionary = host.breeding.conceive(roster[0], roster[1], _seed("R2-%d" % g, trial), {}, "k-%d-%d" % [trial, g])
			var nxt: Array = []
			for i in roster.size() - 1:
				nxt.append(roster[i])
			nxt.append(kid)
			roster = nxt
			by_gen[g].append(host.breeding.mean_innate(kid))
	var gain := _mean(by_gen[gens - 1]) - _mean(by_gen[0])
	return host._pack("R2", "newest_child_gain", gain, {"min": gain_min}, gain >= gain_min, trials, {"gen1": _mean(by_gen[0]), "last": _mean(by_gen[gens - 1])})


func run_r3() -> Dictionary:
	print("R3")
	var nums: Array = _setup_nums("R3")
	var gens := int(nums[0])
	var start := int(nums[1])
	var his: Array = []
	for row in _bands("R3"):
		if row["hi"] != null and row["lo"] == null:
			his.append(float(row["hi"]))
	var roster_hi := float(his[0])
	var p90_hi := float(his[1])
	var th := str(host.plan["rows"]["R3"]["threshold"])
	var elite_gens := int(Tables._numbers(th.substr(0, th.find("generations")))[-1])
	var spec := FileAccess.get_file_as_string("res://docs/spec/v1/spec.md")
	var kids_n := int(Tables._numbers(spec.substr(spec.find("best of")))[0])
	var hard := int(host.data.parsed["attributes"]["innate"]["hard_cap"])
	var hid := int(host.data.parsed["attributes"]["hidden"]["new_officer"]["mean"])
	var trials := int(float(_n()) / float(gens))
	if trials < 1:
		trials = 1
	var roster_means: Array = []
	var over := false
	var roster_n := int(_setup_nums("R2")[0])
	for trial in trials:
		var roster: Array = []
		for k in roster_n:
			roster.append(host.breeding.founder(_seed("R3f-%d" % k, trial), "f-%d-%d" % [trial, k]))
		for g in gens:
			roster.sort_custom(Callable(self, "_better"))
			var kid: Dictionary = host.breeding.conceive(roster[0], roster[1], _seed("R3-%d" % g, trial), {}, "k-%d-%d" % [trial, g])
			over = over or _above(kid, hard)
			var nxt: Array = []
			for i in roster.size() - 1:
				nxt.append(roster[i])
			nxt.append(kid)
			roster = nxt
		var total := 0.0
		for officer in roster:
			total += host.breeding.mean_innate(officer)
		roster_means.append(total / float(roster.size()))
	var elite_trials := int(float(_n()) / float(elite_gens))
	if elite_trials < 1:
		elite_trials = 1
	var scores: Array = []
	for trial in elite_trials:
		var left: Dictionary = host.breeding.shaped("L", start, hid)
		var right: Dictionary = host.breeding.shaped("R", start, hid)
		var last := start
		for g in elite_gens:
			var best: Dictionary = {}
			var best_v := -1
			for k in kids_n:
				var kid: Dictionary = host.breeding.conceive(left, right, _seed("R3e-%d-%d" % [g, k], trial), {}, "e")
				over = over or _above(kid, hard)
				var v := int(kid["attrs"]["intelligence"])
				if best.is_empty() or v > best_v:
					best = kid
					best_v = v
			var keep: Dictionary = left
			if int(right["attrs"]["intelligence"]) > int(left["attrs"]["intelligence"]):
				keep = right
			left = best
			right = keep
			last = best_v
		scores.append(last)
	var roster_mean := _mean(roster_means)
	var p90: float = host._percentile(scores, host._p_number(th))
	var elite_max := int(scores[0])
	for s in scores:
		if int(s) > elite_max:
			elite_max = int(s)
	var ok: bool = roster_mean <= roster_hi and p90 <= p90_hi and not over and elite_max <= hard
	return host._pack("R3", "no_runaway", {"roster_mean": roster_mean, "elite_p90": p90, "elite_max": elite_max}, {"roster_mean_max": roster_hi, "elite_p90_max": p90_hi, "hard_cap": hard}, ok, trials, {"elite_mean": _mean(scores), "over_cap": over})


func run_r4() -> Dictionary:
	print("R4")
	var recs: Array = _by_dom("strength", "recessive")
	var doms: Array = _by_dom("strength", "dominant")
	var rec := str(recs[0])
	var p1: Array = [rec, str(doms[0])]
	var p2: Array = [rec, str(doms[1])]
	var n := _n()
	var hits := 0
	for trial in n:
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed("R4", trial)
		var kid: Array = host.breeding.inherit_pair(p1, p2, "strength", rng)
		if host.breeding.express(kid, rng) == rec:
			hits += 1
	var rate := float(hits) / float(n)
	var band: Dictionary = _bands("R4")[0]
	var ok := rate >= float(band["lo"]) and rate <= float(band["hi"])
	return host._pack("R4", "carrier_expression", rate, {"lo": band["lo"], "hi": band["hi"]}, ok, n, {"allele": rec})


func run_r4b() -> Dictionary:
	print("R4b")
	var gens := int(_setup_nums("R4b")[0])
	var rec := str(_by_dom("strength", "recessive")[0])
	var n := _n()
	var first := 0
	var skipped := 0
	for trial in n:
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed("R4b", trial)
		var cur: Array = [rec, rec]
		var seen: Array = []
		for _g in gens:
			var mate: Array = [host.breeding.draw_allele("strength", rng), host.breeding.draw_allele("strength", rng)]
			var kid: Array = host.breeding.inherit_pair(cur, mate, "strength", rng)
			var shown: bool = host.breeding.express(kid, rng) == rec
			seen.append(shown)
			cur = kid
		if bool(seen[0]):
			first += 1
		var later := false
		for i in seen.size():
			if i == 0:
				continue
			if bool(seen[i]):
				later = true
		if not bool(seen[0]) and later:
			skipped += 1
	var child_rate := float(first) / float(n)
	var skip_rate := float(skipped) / float(n)
	var bands: Array = _bands("R4b")
	var ok := _inside(child_rate, bands[0]) and _inside(skip_rate, bands[1])
	return host._pack("R4b", "skip_then_return", {"child": child_rate, "skip": skip_rate}, {"child": [bands[0]["lo"], bands[0]["hi"]], "skip": [bands[1]["lo"], bands[1]["hi"]]}, ok, n, {"allele": rec})


func run_r5() -> Dictionary:
	print("R5")
	var dom := str(_by_dom("strength", "dominant")[0])
	var rec := str(_by_dom("strength", "recessive")[0])
	var het: Array = [dom, rec]
	var n := _n()
	var hits := 0
	for trial in n:
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed("R5", trial)
		var mate: Array = [host.breeding.draw_allele("strength", rng), host.breeding.draw_allele("strength", rng)]
		var kid: Array = host.breeding.inherit_pair(het, mate, "strength", rng)
		if host.breeding.express(kid, rng) == dom:
			hits += 1
	var rate := float(hits) / float(n)
	var band: Dictionary = _bands("R5")[0]
	var ok := _inside(rate, band)
	return host._pack("R5", "dominant_heterozygote", rate, {"lo": band["lo"], "hi": band["hi"]}, ok, n, {"allele": dom})


func run_r6() -> Dictionary:
	print("R6")
	var n := int(Tables._numbers(Tables._expand_k(str(host.plan["rows"]["R6"]["setup"])))[0])
	n = host._sized(n)
	var counts := {}
	for trial in n:
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed("R6", trial)
		var genes: Dictionary = host.breeding.draw_genes(rng)
		for slot in host.breeding.slots():
			var id := str(genes["traits"][slot])
			counts[id] = int(counts.get(id, 0)) + 1
	var bands: Array = _bands("R6")
	var none_id := ""
	var text := str(host.data.parsed["traits"]["rules"]["new_officer"])
	for id in host.data.hidden_trait_ids:
		if text.find(str(id)) >= 0:
			none_id = str(id)
	var dom_lo := 1.0
	var dom_hi := 0.0
	var rec_lo := 1.0
	var rec_hi := 0.0
	var ok := true
	for id in counts.keys():
		var rate := float(counts[id]) / float(n)
		var band: Dictionary = bands[1]
		if str(id) == none_id:
			band = bands[bands.size() - 1]
		elif str(host.data.trait_by_id[str(id)]["dominance"]) == "dominant":
			band = bands[0]
			if rate < dom_lo:
				dom_lo = rate
			if rate > dom_hi:
				dom_hi = rate
		else:
			if rate < rec_lo:
				rec_lo = rate
			if rate > rec_hi:
				rec_hi = rate
		if not _inside(rate, band):
			ok = false
	var none_rate := float(counts.get(none_id, 0)) / float(n)
	var none_band: Dictionary = bands[bands.size() - 1]
	return host._pack("R6", "founder_spread", {"dominant": [dom_lo, dom_hi], "recessive": [rec_lo, rec_hi], "none": none_rate}, {"dominant": [bands[0]["lo"], bands[0]["hi"]], "recessive": [bands[1]["lo"], bands[1]["hi"]], "none": [none_band["lo"], none_band["hi"]]}, ok, n, {})


func run_r7() -> Dictionary:
	print("R7")
	var n := _n()
	var level := int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"])
	var hid := int(host.data.parsed["attributes"]["hidden"]["new_officer"]["mean"])
	var tol := 0.0
	for row in _bands("R7"):
		if bool(row["pm"]):
			tol = float(row["value"])
	var base: Dictionary = _sample_pair("U1", "U2", level, hid, "R7u", n, {})
	var rows := {}
	var ok := true
	for key in host.data.parsed["breeding"]["inbreeding"].keys():
		var built: Dictionary = _related(str(key), level, hid)
		var got: Dictionary = _sample_pair("L", "R", level, hid, "R7-%s" % str(key), n, built["ped"], built["left"], built["right"])
		var spec: Dictionary = host.data.parsed["breeding"]["inbreeding"][key]
		var shift := float(got["mean"]) - float(base["mean"])
		var sd_gap := abs(float(got["sd"]) - float(base["sd"]) * float(spec["noise_sd_mult"]))
		var shift_ok: bool = abs(shift - float(spec["attribute_add"])) <= tol
		var sd_ok: bool = sd_gap <= tol
		if not shift_ok or not sd_ok:
			ok = false
		rows[str(key)] = {"shift": shift, "sd": got["sd"], "base_sd": base["sd"], "sd_gap": sd_gap}
	return host._pack("R7", "inbreeding_shift", rows, {"tolerance": tol}, ok, n, {})


func run_r8() -> Dictionary:
	print("R8")
	var pairs: Array = _table_pairs()
	var n := _r8_children()
	var tol := 0.0
	for row in _bands("R8"):
		if bool(row["pm"]):
			tol = float(row["value"])
	var marks: Array = host.data.parsed["breeding"]["preview"]["show_percentiles"]
	var hid := int(host.data.parsed["attributes"]["hidden"]["new_officer"]["mean"])
	var focus := str(host.data.innate_ids[0])
	var rows := {}
	var ok := true
	for pair in pairs:
		var left: Dictionary = host.breeding.shaped("L", int(pair[0]), hid)
		var right: Dictionary = host.breeding.shaped("R", int(pair[1]), hid)
		var view: Dictionary = host.breeding.preview(left, right, {})
		var samples := {}
		for id in host.data.innate_ids:
			samples[str(id)] = []
		for trial in n:
			var child: Dictionary = host.breeding.conceive(left, right, _seed("R8-%s-%s" % [str(pair[0]), str(pair[1])], trial), {}, "c")
			for id in host.data.innate_ids:
				(samples[str(id)] as Array).append(int(child["attrs"][id]))
		var shown := {}
		var real := {}
		for mark in marks:
			var pred := int(view["attributes"][focus][int(mark)])
			var emp := _order_stat(samples[focus], float(mark))
			shown[int(mark)] = pred
			real[int(mark)] = emp
			if abs(float(emp) - float(pred)) > tol:
				ok = false
			for id in host.data.innate_ids:
				var pred_i := int(view["attributes"][str(id)][int(mark)])
				var emp_i := _order_stat(samples[str(id)], float(mark))
				if abs(float(emp_i) - float(pred_i)) > tol:
					ok = false
		rows["%s/%s" % [str(pair[0]), str(pair[1])]] = {"preview": shown, "real": real}
	return host._pack("R8", "preview_vs_children", rows, {"within": tol, "children": n}, ok, n, {})


func run_d7() -> Dictionary:
	print("D7")
	var spec := FileAccess.get_file_as_string("res://docs/spec/v1/spec.md")
	var shown_name := _phrase_after(spec, "grandson shows ", " but")
	var carried_name := _phrase_after(spec, "really carries ", ".")
	var known_line := _quoted_after(spec, "card says")
	var unknown_line := _quoted_after(spec, "would say")
	var shown_id := _id_named(shown_name)
	var carried_id := _id_named(carried_name)
	var partner := ""
	for id in host.data.strength_ids:
		if str(host.data.trait_by_id[str(id)]["dominance"]) == "dominant" and str(id) != shown_id:
			partner = str(id)
			break
	var level := int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"])
	var hid := int(host.data.parsed["attributes"]["hidden"]["new_officer"]["mean"])
	var known: Dictionary = _carrier_family(level, hid, shown_id, carried_id, partner, true)
	var unknown: Dictionary = _carrier_family(level, hid, shown_id, carried_id, partner, false)
	var slot := "strength"
	var ped: Dictionary = known["ped"]
	var card: String = host.breeding.carrier_text(ped["gs"], ped, slot)
	var view: Dictionary = host.breeding.preview(ped["gs"], ped["other"], ped)
	var odds: float = float(view["trait_odds"].get(carried_id, -1.0))
	var at := spec.find("previews a ")
	var pct := float(Tables._numbers(spec.substr(at))[0])
	var ten := "0123456789".length()
	var expect: float = pct / float(ten * ten)
	var ghost_ok: bool = bool(ped["gm"].get("ghost", false))
	var known_ok: bool = card == known_line and abs(odds - expect) <= host.data.tiny and ghost_ok
	var quiet: String = host.breeding.carrier_text(unknown["ped"]["gs"], unknown["ped"], slot)
	var unknown_ok: bool = quiet == unknown_line
	var ok: bool = known_ok and unknown_ok
	return host._pack("D7", "carrier_visibility", {"card": card, "unknown": quiet, "odds": odds, "ghost": ghost_ok}, {"card": known_line, "unknown": unknown_line, "odds": expect}, ok, 1, {})


func _carrier_family(level: int, hid: int, shown_id: String, carried_id: String, partner: String, grandmother_showed: bool) -> Dictionary:
	var gm: Dictionary = host.breeding.shaped("gm", level, hid)
	if grandmother_showed:
		gm["alleles"]["strength"] = [carried_id, carried_id]
		gm["traits"]["strength"] = carried_id
	else:
		gm["alleles"]["strength"] = [shown_id, shown_id]
		gm["traits"]["strength"] = shown_id
	var bar: Dictionary = host.breeding.admit(host.breeding.empty_barracks(), gm)["barracks"]
	bar = host.breeding.release(bar, "gm")["barracks"]
	var parent: Dictionary = host.breeding.shaped("parent", level, hid)
	parent["parents"] = ["gm", "other"]
	parent["alleles"]["strength"] = [shown_id, shown_id]
	parent["traits"]["strength"] = shown_id
	bar = host.breeding.admit(bar, parent)["barracks"]
	var gs: Dictionary = host.breeding.shaped("gs", level, hid)
	gs["parents"] = ["parent", "mate"]
	gs["alleles"]["strength"] = [shown_id, carried_id]
	gs["traits"]["strength"] = shown_id
	bar = host.breeding.admit(bar, gs)["barracks"]
	var ogm: Dictionary = host.breeding.shaped("ogm", level, hid)
	ogm["alleles"]["strength"] = [carried_id, carried_id]
	ogm["traits"]["strength"] = carried_id
	if not grandmother_showed:
		ogm["alleles"]["strength"] = [shown_id, shown_id]
		ogm["traits"]["strength"] = shown_id
	bar = host.breeding.admit(bar, ogm)["barracks"]
	bar = host.breeding.release(bar, "ogm")["barracks"]
	var other: Dictionary = host.breeding.shaped("other", level, hid)
	other["parents"] = ["ogm", "ox"]
	other["alleles"]["strength"] = [partner, carried_id]
	other["traits"]["strength"] = partner
	bar = host.breeding.admit(bar, other)["barracks"]
	var ped: Dictionary = host.breeding.pedigree(bar)
	return {"ped": ped, "barracks": bar}


func _table_pairs() -> Array:
	var spec := FileAccess.get_file_as_string("res://docs/spec/v1/spec.md")
	var rest := spec.substr(spec.find("p10 / p50 / p90"))
	var pairs: Array = []
	for line in rest.split("\n"):
		if not line.begins_with("|"):
			if pairs.size() > 0:
				break
			continue
		if line.find("Parents") >= 0 or line.find("---") >= 0:
			continue
		var cells := line.split("|")
		var nums: Array = Tables._numbers(str(cells[1]))
		if nums.size() >= "ab".length():
			pairs.append([int(nums[0]), int(nums[1])])
	return pairs


func _r8_children() -> int:
	var text := Tables._expand_k(str(host.plan["rows"]["R8"]["setup"]))
	var nums: Array = Tables._numbers(text)
	return int(nums[nums.size() - 1])


func _order_stat(xs: Array, mark: float) -> int:
	var s: Array = xs.duplicate()
	s.sort()
	var ten := "0123456789".length()
	var idx := int(mark / float(ten * ten) * float(s.size() - 1))
	if idx < 0:
		idx = 0
	if idx >= s.size():
		idx = s.size() - 1
	return int(s[idx])


func _phrase_after(text: String, start: String, stop: String) -> String:
	var at := text.find(start)
	var end := text.find(stop, at + start.length())
	return text.substr(at + start.length(), end - at - start.length())


func _quoted_after(text: String, mark: String) -> String:
	var at := text.find(mark)
	var q := text.find("\"", at)
	var q2 := text.find("\"", q + 1)
	return text.substr(q + 1, q2 - q - 1)


func _id_named(trait_name: String) -> String:
	for id in host.data.trait_by_id.keys():
		var row: Dictionary = host.data.trait_by_id[id]
		if str(row.get("name", "")) == trait_name:
			return str(id)
	return ""


func run_r9() -> Dictionary:
	print("R9")
	var mids: Array = _small_nums("R1")
	var n := _n()
	var spec: Dictionary = host.data.parsed["breeding"]["hidden_attributes"]
	var strength := float(spec["regression_strength"])
	var target := float(spec["regression_target"])
	var tol := 0.0
	for row in _bands("R9"):
		if bool(row["pm"]):
			tol = float(row["value"])
	var worst := 0.0
	var ok := true
	var rows := {}
	for mid in mids:
		var left: Dictionary = host.breeding.shaped("L", int(mid), int(mid))
		var right: Dictionary = host.breeding.shaped("R", int(mid), int(mid))
		var sums := {}
		for id in host.data.hidden_ids:
			sums[str(id)] = 0.0
		for trial in n:
			var child: Dictionary = host.breeding.conceive(left, right, _seed("R9-%d" % int(mid), trial), {}, "c")
			for id in host.data.hidden_ids:
				sums[str(id)] = float(sums[str(id)]) + float(child["hidden"][id])
		var expect := float(mid) + strength * (target - float(mid))
		var errs := {}
		for id in host.data.hidden_ids:
			var mean := float(sums[str(id)]) / float(n)
			var err := abs(mean - expect)
			errs[str(id)] = {"mean": mean, "err": err}
			if err > worst:
				worst = err
			if err > tol:
				ok = false
		rows[str(mid)] = {"expect": expect, "hidden": errs}
	return host._pack("R9", "hidden_pull", worst, {"tolerance": tol}, ok, n, rows)


func run_r10() -> Dictionary:
	print("R10")
	var n: int = host._sized(int(Tables._numbers(Tables._expand_k(str(host.plan["rows"]["R10"]["setup"])))[0]))
	var spec: Dictionary = host.data.parsed["attributes"]["innate"]["new_officer"]
	var lo := int(spec["min"])
	var hi := int(spec["max"])
	var rank := str(host.data.parsed["breeding"]["starter_roster"]["rank"])
	var bad := 0
	var max_draws := 0
	for i in n:
		var account := "acct-%d" % i
		var made: Dictionary = host.breeding.starter_roster(account, "house")
		var again: Dictionary = host.breeding.starter_roster(account, "house")
		var officers: Array = made["officers"]
		if officers.size() != int(host.data.parsed["breeding"]["starter_roster"]["count"]):
			bad += 1
		if int(made["max_draws"]) > max_draws:
			max_draws = int(made["max_draws"])
		if HashUtil.json_text(officers) != HashUtil.json_text(again["officers"]):
			bad += 1
		var strengths := {}
		var weaknesses := {}
		for officer in officers:
			if str(officer["rank_id"]) != rank or int(officer["battles"]) != 0 or int(officer["generation"]) != 0:
				bad += 1
			if not (officer["parents"] as Array).is_empty():
				bad += 1
			if str(officer["traits"]["strength"]) == "" or str(officer["traits"]["weakness"]) == "":
				bad += 1
			strengths[str(officer["traits"]["strength"])] = true
			weaknesses[str(officer["traits"]["weakness"])] = true
			for id in host.data.innate_ids:
				var v := int(officer["attrs"][id])
				if v < lo or v > hi:
					bad += 1
		if strengths.size() != officers.size() or weaknesses.size() != officers.size():
			bad += 1
		var ped := {}
		for officer in officers:
			ped[str(officer["id"])] = officer
		for a in officers.size():
			for b in officers.size():
				if a >= b:
					continue
				if host.breeding.relation(officers[a], officers[b], ped) != "":
					bad += 1
	var scripted := _first_breed()
	var ok := bad == 0 and bool(scripted["pass"])
	return host._pack("R10", "starter_roster", bad, {"max": 0}, ok, n, {"max_draws": max_draws, "scripted": scripted})


func run_limits() -> Dictionary:
	print("LIMITS")
	var level := int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"])
	var hid := int(host.data.parsed["attributes"]["hidden"]["new_officer"]["mean"])
	var example := _soft_example()
	var left: Dictionary = host.breeding.shaped("A", level, hid)
	var right: Dictionary = host.breeding.shaped("B", level, hid)
	var before := HashUtil.json_text(left)
	var seed := _seed("LIM", 0)
	var one: Dictionary = host.breeding.conceive(left, right, seed, {}, "c")
	var two: Dictionary = host.breeding.conceive(left, right, seed, {}, "c")
	var stable := HashUtil.json_text(one) == HashUtil.json_text(two) and HashUtil.json_text(left) == before
	var fresh: Dictionary = host.officers.finish_bred("x", one["attrs"], one["hidden"], int(one["generation"]))
	var child_ok := str(one["rank_id"]) == str(host.data.parsed["breeding"]["offspring_rank"])
	child_ok = child_ok and int(one["battles"]) == 0 and int(one["generation"]) == 1
	child_ok = child_ok and str(one["parents"][0]) == "A" and str(one["parents"][1]) == "B"
	child_ok = child_ok and float(one["wisdom"]) == float(one["attrs"]["intelligence"]) * float(host.data.parsed["attributes"]["wisdom"]["start_mult_of_intelligence"])
	child_ok = child_ok and one["skills"] == fresh["skills"]
	var rules := _rules(level, hid)
	var ghost_train := _ghost_blocked()
	var ok := bool(example["pass"]) and stable and child_ok and bool(rules["pass"]) and ghost_train
	return host._pack("LIMITS", "breed_rules", {"example": example["pass"], "stable": stable, "child": child_ok, "rules": rules["pass"], "ghost": ghost_train}, {"pass": true}, ok, 1, {"example": example, "rules": rules})


func _rules(level: int, hid: int) -> Dictionary:
	var limits: Dictionary = host.data.parsed["breeding"]["limits"]
	var need := int(limits["min_battles_to_breed"])
	var wait := int(limits["parent_cooldown_days"])
	var cap := int(host.data.parsed["breeding"]["roster"]["cap"])
	var bar: Dictionary = host.breeding.empty_barracks()
	for i in cap:
		var officer: Dictionary = host.breeding.shaped("cap-%d" % i, level, hid)
		if i < "ab".length():
			officer["battles"] = need
		var admitted: Dictionary = host.breeding.admit(bar, officer)
		if not bool(admitted["ok"]):
			return {"pass": false, "where": "admit"}
		bar = admitted["barracks"]
	bar["living"]["cap-0"]["house"] = "north"
	bar["living"]["cap-1"]["house"] = "south"
	var released_id := "cap-%d" % (cap - 1)
	var attrs_before := HashUtil.json_text(bar["living"][released_id]["attrs"])
	var extra: Dictionary = host.breeding.admit(bar, host.breeding.shaped("cap-extra", level, hid))
	var day: Dictionary = host.breeding.empty_day(0)
	var full: Dictionary = host.breeding.try_breed(bar["living"]["cap-0"], bar["living"]["cap-1"], _tick_seed("LIM"), day, bar, "full-child", "a")
	var released: Dictionary = host.breeding.release(bar, released_id)
	bar = released["barracks"]
	var opened: Dictionary = host.breeding.try_breed(bar["living"]["cap-0"], bar["living"]["cap-1"], _tick_seed("LIM"), day, bar, "opened-child", "a")
	var again: Dictionary = host.breeding.try_breed(bar["living"]["cap-0"], bar["living"]["cap-1"], _tick_seed("LIM"), opened["day"], opened["barracks"], "second", "a")
	var early: Dictionary = host.breeding.try_breed(opened["barracks"]["living"]["cap-0"], opened["barracks"]["living"]["cap-1"], _tick_seed("LIM"), host.breeding.empty_day(wait - 1), opened["barracks"], "early", "a")
	var roomed: Dictionary = host.breeding.release(opened["barracks"], "opened-child")
	var cooled: Dictionary = host.breeding.try_breed(roomed["barracks"]["living"]["cap-0"], roomed["barracks"]["living"]["cap-1"], _tick_seed("LIM"), host.breeding.empty_day(wait), roomed["barracks"], "cooled", "b")
	var naked: Dictionary = host.breeding.empty_barracks()
	var green: Dictionary = host.breeding.shaped("G", level, hid)
	var blue: Dictionary = host.breeding.shaped("H", level, hid)
	naked = host.breeding.admit(naked, green)["barracks"]
	naked = host.breeding.admit(naked, blue)["barracks"]
	var unready: Dictionary = host.breeding.try_breed(green, blue, _tick_seed("LIM"), host.breeding.empty_day(0), naked, "nope", "a")
	var ghost: Dictionary = released["ghost"]
	var ghost_breed: Dictionary = host.breeding.try_breed(ghost, bar["living"]["cap-0"], _tick_seed("LIM"), day, bar, "ghost-child", "a")
	var ped_bar: Dictionary = host.breeding.empty_barracks()
	var parent: Dictionary = host.breeding.shaped("P", level, hid)
	ped_bar = host.breeding.admit(ped_bar, parent)["barracks"]
	ped_bar = host.breeding.release(ped_bar, "P")["barracks"]
	var sib_a: Dictionary = host.breeding.shaped("S1", level, hid)
	var sib_b: Dictionary = host.breeding.shaped("S2", level, hid)
	sib_a["parents"] = ["P", "Q"]
	sib_b["parents"] = ["Q", "P"]
	ped_bar = host.breeding.admit(ped_bar, sib_a)["barracks"]
	ped_bar = host.breeding.admit(ped_bar, sib_b)["barracks"]
	var rel: String = host.breeding.relation(sib_a, sib_b, host.breeding.pedigree(ped_bar))
	var good := not bool(extra["ok"]) and str(extra["reason"]) == "roster_cap"
	good = good and not bool(full["ok"]) and str(full["reason"]) == "roster_cap"
	good = good and bool(released["ok"]) and bool(ghost.get("ghost", false)) and not (released["barracks"]["living"] as Dictionary).has(released_id)
	good = good and bool(opened["ok"]) and str(opened["child"]["rank_id"]) == str(host.data.parsed["breeding"]["offspring_rank"])
	good = good and not bool(again["ok"]) and str(again["reason"]) == "daily_account_cap" and int(again["day"]["breeds"]) == 1
	good = good and not bool(early["ok"]) and str(early["reason"]) == "parent_cooldown"
	good = good and bool(cooled["ok"]) and str(cooled["child"]["house"]) == "south"
	good = good and not bool(unready["ok"]) and str(unready["reason"]) == "needs_battles"
	good = good and not bool(ghost_breed["ok"]) and str(ghost_breed["reason"]) == "not_living"
	good = good and rel == "parent_child_or_siblings"
	good = good and HashUtil.json_text(released["barracks"]["ghosts"][released_id]["attrs"]) == attrs_before
	good = good and (ped_bar["ghosts"] as Dictionary).has("P")
	return {"pass": good, "reasons": {"full": full["reason"], "again": again["reason"], "early": early["reason"], "unready": unready["reason"], "ghost": ghost_breed["reason"], "relation": rel}}


func _first_breed() -> Dictionary:
	var made: Dictionary = host.breeding.starter_roster("day-account", "house")
	var officers: Array = made["officers"]
	var need := int(host.data.parsed["breeding"]["limits"]["min_battles_to_breed"])
	var bar: Dictionary = host.breeding.empty_barracks()
	for officer in officers:
		bar = host.breeding.admit(bar, officer)["barracks"]
	var id0 := str(officers[0]["id"])
	var id1 := str(officers[1]["id"])
	bar["living"][id0]["battles"] = need
	var days := _breed_days()
	var too_soon: Dictionary = host.breeding.try_breed(bar["living"][id0], bar["living"][id1], _tick_seed("R10d"), host.breeding.empty_day(int(days[0])), bar, "early-child", "a")
	bar["living"][id1]["battles"] = need
	var born: Dictionary = host.breeding.try_breed(bar["living"][id0], bar["living"][id1], _tick_seed("R10d"), host.breeding.empty_day(int(days[1])), bar, "day2-child", "a")
	var ok := not bool(too_soon["ok"]) and str(too_soon["reason"]) == "needs_battles" and bool(born["ok"])
	return {"pass": ok, "day1": too_soon["reason"], "day2": born["ok"]}


func _ghost_blocked() -> bool:
	var level := int(host.data.parsed["attributes"]["innate"]["new_officer"]["mean"])
	var hid := int(host.data.parsed["attributes"]["hidden"]["new_officer"]["mean"])
	var officer: Dictionary = host.breeding.shaped("ghosted", level, hid)
	var bar: Dictionary = host.breeding.admit(host.breeding.empty_barracks(), officer)["barracks"]
	var released: Dictionary = host.breeding.release(bar, "ghosted")
	var ghost: Dictionary = released["ghost"]
	var skill := str(host.data.skill_ids[0])
	var click: Dictionary = host.officers.train_click(ghost, skill, host.officers.empty_training_day())
	var after: Dictionary = host.officers.after_battle(ghost, {"outcome": "win"}, _tick_seed("LIM"), "ranked")
	return not bool(click["ok"]) and str(click["reason"]) == "ghost" and int(after["battles"]) == int(ghost["battles"])


func _soft_example() -> Dictionary:
	var spec := FileAccess.get_file_as_string("res://docs/spec/v1/spec.md")
	var at := spec.find("raw roll of")
	var parents_at := spec.rfind("Parents", at)
	var line_end := spec.find("\n", at)
	var window := spec.substr(parents_at, line_end - parents_at)
	var nums: Array = Tables._numbers(window)
	var p1 := float(nums[0])
	var p2 := float(nums[1])
	var raw := float(Tables._numbers(spec.substr(at))[0])
	var expect := int(nums[nums.size() - 1])
	var mid: float = (p1 + p2) * host.data.half
	var got: int = host.breeding.visible_from_noise(p1, p2, raw - mid, 0.0)
	return {"pass": got == expect, "got": got, "expect": expect, "parents": [p1, p2], "raw": raw}


func _sample_pair(left_id: String, right_id: String, level: int, hid: int, check: String, n: int, ped: Dictionary, left: Dictionary = {}, right: Dictionary = {}) -> Dictionary:
	if left.is_empty():
		left = host.breeding.shaped(left_id, level, hid)
	if right.is_empty():
		right = host.breeding.shaped(right_id, level, hid)
	var xs: Array = []
	for trial in n:
		var child: Dictionary = host.breeding.conceive(left, right, _seed(check, trial), ped, "c")
		xs.append(int(child["attrs"]["intelligence"]))
	return {"mean": _mean(xs), "sd": _pstdev(xs)}


func _related(key: String, level: int, hid: int) -> Dictionary:
	if key == "half_siblings":
		var h1: Dictionary = host.breeding.shaped("H1", level, hid)
		var h2: Dictionary = host.breeding.shaped("H2", level, hid)
		h1["parents"] = ["A", "B"]
		h2["parents"] = ["A", "C"]
		return {"left": h1, "right": h2, "ped": {"H1": h1, "H2": h2}}
	if key == "cousins":
		var p1: Dictionary = host.breeding.shaped("P1", level, hid)
		var p2: Dictionary = host.breeding.shaped("P2", level, hid)
		p1["parents"] = ["G1", "G2"]
		p2["parents"] = ["G1", "G2"]
		var c1: Dictionary = host.breeding.shaped("C1", level, hid)
		var c2: Dictionary = host.breeding.shaped("C2", level, hid)
		c1["parents"] = ["P1", "X"]
		c2["parents"] = ["P2", "Y"]
		return {"left": c1, "right": c2, "ped": {"P1": p1, "P2": p2, "C1": c1, "C2": c2}}
	var s1: Dictionary = host.breeding.shaped("S1", level, hid)
	var s2: Dictionary = host.breeding.shaped("S2", level, hid)
	s1["parents"] = ["A", "B"]
	s2["parents"] = ["B", "A"]
	return {"left": s1, "right": s2, "ped": {"S1": s1, "S2": s2}}


func _above(officer: Dictionary, hard: int) -> bool:
	for id in host.data.innate_ids:
		if int(officer["attrs"][id]) > hard:
			return true
	return false


func _better(a: Dictionary, b: Dictionary) -> bool:
	var sa: float = host.breeding.mean_innate(a)
	var sb: float = host.breeding.mean_innate(b)
	if sa != sb:
		return sa > sb
	return str(a["id"]) < str(b["id"])


func _by_dom(slot: String, dominance: String) -> Array:
	var ids: PackedStringArray = host.data.strength_ids
	if slot == "weakness":
		ids = host.data.weakness_ids
	elif slot == "hidden":
		ids = host.data.hidden_trait_ids
	var out: Array = []
	for id in ids:
		if str(host.data.trait_by_id[str(id)]["dominance"]) == dominance:
			out.append(str(id))
	return out


func _inside(rate: float, band: Dictionary) -> bool:
	return rate >= float(band["lo"]) and rate <= float(band["hi"])


func _small_nums(check_id: String) -> Array:
	var out: Array = []
	for n in _setup_nums(check_id):
		if float(n) >= float(host.plan["breed_n"]):
			continue
		out.append(int(n))
	return out


func _setup_nums(check_id: String) -> Array:
	return Tables._numbers(Tables._expand_k(str(host.plan["rows"][check_id]["setup"])))


func _bands(check_id: String) -> Array:
	return host.plan["bands"][check_id]


func _n() -> int:
	return int(host._sized(int(host.plan["breed_n"])))


func _seed(check: String, trial: int) -> int:
	return HashUtil.hash32(int(host.master), check, trial)


func _tick_seed(check: String) -> int:
	_tick += 1
	return _seed(check, _tick)


func _breed_days() -> Array:
	var text := str(host.plan["rows"]["R10"]["threshold"])
	var at := text.find("day")
	var first := int(Tables._numbers(text.substr(at))[0])
	var at2 := text.find("day", at + 1)
	return [first, int(Tables._numbers(text.substr(at2))[0])]


func _mean(xs: Array) -> float:
	var total := 0.0
	for x in xs:
		total += float(x)
	return total / float(xs.size())


func _pstdev(xs: Array) -> float:
	var center := _mean(xs)
	var var_sum := 0.0
	for x in xs:
		var d := float(x) - center
		var_sum += d * d
	return sqrt(var_sum / float(xs.size()))
