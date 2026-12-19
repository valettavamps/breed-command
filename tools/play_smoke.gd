extends SceneTree
## Headless drive of the barracks: save round-trip, training, preview,
## carriers, the roster cap and ghosts.

const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")
const Records = preload("res://scripts/records.gd")


func _init() -> void:
	var data = BalanceData.create()
	if data == null:
		push_error("data load failed")
		quit(1)
		return
	var officers = OfficerRecord.new(data)
	var breeding = Breeding.new(data, officers)
	var session: RefCounted = Session.new(data, breeding, officers)
	session.new_game("LOC-QA-SCOPE-0001", "Hawthorne")
	var ok := true
	var trip: bool = _round_trip(data, breeding, officers, session)
	var trained: bool = _train(session, data)
	var shown: bool = _preview(session, data)
	var bred: bool = _breed(session, data)
	var capped: bool = _cap(session)
	var named: bool = _names(session, data)
	var rounded: bool = _rounded(session)
	var fought: bool = _skirmish(session)
	var assigned: bool = _assignments(data, breeding, officers)
	var looped: bool = _loop(data, breeding, officers)
	print("stages ", trip, " ", trained, " ", shown, " ", bred, " ", capped, " ", named, " ", rounded, " ", fought, " ", assigned, " ", looped)
	ok = trip and trained and shown and bred and capped and named and rounded and fought and assigned and looped
	print("PLAY_SMOKE pass=", ok)
	quit(0 if ok else 1)


func _round_trip(data, breeding, officers, session) -> bool:
	var body: String = session.text()
	var again: RefCounted = Session.new(data, breeding, officers)
	if not again.read_text(body):
		print("load failed")
		return false
	if again.text() != body:
		print("round trip bytes differ")
		return false
	var bad := {"v": 0}
	if again.apply_document(bad):
		print("bad version accepted")
		return false
	if int(session.document()["v"]) != Records.SAVE_VERSION:
		return false
	return session.living_count() == int(data.parsed["breeding"]["starter_roster"]["count"])


func _train(session, data) -> bool:
	var oid := str(session.living_ids()[0])
	var skill := str(data.skill_ids[0])
	var before: float = float(session.living(oid)["skills"][skill])
	var clicks := int(session.day.get("clicks", 0))
	var step: Dictionary = session.train(oid, skill)
	if not bool(step.get("ok", false)):
		print("train refused ", step.get("reason", ""))
		return false
	var after := float(session.living(oid)["skills"][skill])
	return after > before and int(session.day.get("clicks", 0)) == clicks + 1


func _preview(session, data) -> bool:
	var ids: Array = session.living_ids()
	var view: Dictionary = session.preview_pair(str(ids[0]), str(ids[1]))
	var marks: Array = data.parsed["breeding"]["preview"]["show_percentiles"]
	var attrs: Dictionary = view.get("attributes", {})
	for id in data.innate_ids:
		var row: Dictionary = attrs.get(str(id), {})
		for mark in marks:
			if not row.has(int(mark)):
				print("missing percentile ", id, " ", mark)
				return false
	var lines: Array = session.carrier_lines(str(ids[0]))
	print("carriers ", lines.size())
	return view.has("trait_odds") and view.has("hidden")


func _breed(session, data) -> bool:
	var ids: Array = session.living_ids()
	var need := int(data.parsed["breeding"]["limits"]["min_battles_to_breed"])
	for i in ids.size():
		if i > 1:
			break
		var who: Dictionary = session.living(str(ids[i]))
		who["battles"] = need
		session.barracks["living"][str(ids[i])] = who
	var before: int = session.living_count()
	var step: Dictionary = session.breed_pair(str(ids[0]), str(ids[1]))
	if not bool(step.get("ok", false)):
		print("breed refused ", step.get("reason", ""))
		return false
	return session.living_count() == before + 1


func _cap(session) -> bool:
	var cap: int = session.roster_cap()
	session.pad_living(cap)
	if session.living_count() != cap:
		print("pad stopped at ", session.living_count())
		return false
	var extra: Dictionary = session.living(str(session.living_ids()[0])).duplicate(true)
	extra["id"] = "over-cap"
	extra["name"] = "over-cap"
	var refused: Dictionary = session.breeding.admit(session.barracks, extra)
	if bool(refused.get("ok", false)):
		print("cap did not refuse")
		return false
	var released: Dictionary = session.release_officer(str(session.living_ids()[0]))
	if not bool(released.get("ok", false)) or session.ghost_ids().is_empty():
		print("release failed")
		return false
	if session.living_count() != cap - 1:
		return false
	session.pad_living(cap)
	return session.living_count() == cap and not session.ghost_ids().is_empty()


func _names(session, data) -> bool:
	var names: Array = data.parsed["narration"]["given_names"]
	for oid in session.living_ids():
		var who: Dictionary = session.living(str(oid))
		var label: String = session.display_name(who)
		if label == str(who.get("id", "")) or not names.has(label):
			print("bad name ", label)
			return false
		var known: Array = session.known_carrier_lines(str(oid))
		for line in known:
			var text := str(line)
			if text.find("carries ") < 0 or text.find("carries:") >= 0:
				print("bad carrier ", text)
				return false
		for line in session.carrier_lines(str(oid)):
			if str(line).find("carries:") >= 0 and known.has(line):
				print("unknown carrier shown")
				return false
	return true


func _rounded(session) -> bool:
	var oid := str(session.living_ids()[0])
	var skill := str(session.data.skill_ids[0])
	var raw: float = float(session.living(oid)["skills"][skill])
	var shown: String = session.show_tenth(raw)
	var parts: PackedStringArray = shown.split(".")
	if parts.size() != "ab".length() or parts[1].length() != 1:
		print("skill display ", shown)
		return false
	if float(session.living(oid)["skills"][skill]) != raw:
		print("save precision changed")
		return false
	var wis: String = session.show_whole(float(session.living(oid)["wisdom"]))
	return wis.find(".") < 0


func _skirmish(session) -> bool:
	var oid := str(session.living_ids()[0])
	var units: Dictionary = session.suggest_army(oid)
	var stance := str(session.data.stance_ids[0])
	if not session.set_army(oid, units, stance):
		print("legal army refused")
		return false
	var over: Dictionary = units.duplicate(true)
	over["infantry"] = int(over.get("infantry", 0)) + session.rank_budget(oid)
	if session.set_army(oid, over, stance):
		print("over budget accepted")
		return false
	var step: Dictionary = session.skirmish(oid)
	if not bool(step.get("unchanged", false)):
		print("skirmish wrote ", step)
		return false
	return bool(step.get("ok", false))


func _assignments(data, breeding, officers) -> bool:
	var session = Session.new(data, breeding, officers)
	session.new_game("LOC-QA-SCOPE-0001", "Hawthorne")
	session.use_clock("2027-01-11T00:05:00Z")
	var day_n: int = session.clock.day_index()
	if day_n != 375:
		print("day ", day_n)
		return false
	var opened: Dictionary = session.open_assignments()
	var opts: Array = opened.get("options", [])
	var expect: int = int(data.parsed["campaign"]["board"]["options_per_day"])
	if opts.size() != expect:
		print("options ", opts.size())
		return false
	var oid := str(session.living_ids()[0])
	var rank := str(session.living(oid).get("rank_id", ""))
	var choice := ""
	for row in opts:
		var opt: Dictionary = row
		var allowed: Array = opt.get("eligible_ranks", [])
		if allowed.has(rank) and str(opt.get("status", "")) == "open":
			choice = str(opt.get("option_id", ""))
			break
	var before: int = session.remaining_ranked()
	var taken: Dictionary = session.take_assignment(oid, choice)
	if not bool(taken.get("ok", false)) or int(taken.get("remaining", 0)) != before - 1:
		print("take ", taken)
		return false
	var top: Dictionary = session.living(oid).duplicate(true)
	var ranks: Array = data.parsed["ranks"]["ranks"]
	top["rank_id"] = str(ranks[ranks.size() - 1]["id"])
	var other := ""
	for id in session.living_ids():
		if str(id) != oid:
			other = str(id)
			break
	session.barracks["living"][other] = top
	top["id"] = other
	var refused := false
	for row in opts:
		var opt: Dictionary = row
		if str(opt.get("option_id", "")) == choice:
			continue
		var allowed: Array = opt.get("eligible_ranks", [])
		if not allowed.has(str(top["rank_id"])):
			var step: Dictionary = session.take_assignment(other, str(opt.get("option_id", "")))
			refused = not bool(step.get("ok", false))
			break
	if not refused:
		print("high rank was accepted")
		return false
	var first_ids := PackedStringArray()
	for row in opts:
		first_ids.append(str(row.get("option_id", "")))
	session.use_clock("2027-01-12T00:05:00Z")
	var nxt: Dictionary = session.open_assignments()
	if session.remaining_ranked() != int(data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"]):
		print("counter carried")
		return false
	for row in nxt.get("options", []):
		if first_ids.has(str(row.get("option_id", ""))):
			print("old option survived")
			return false
	var body: String = session.text()
	var again = Session.new(data, breeding, officers)
	if not again.read_text(body) or again.text() != body:
		print("assignment save differed")
		return false
	return session.display_name(session.living(oid)) != oid


func _loop(data, breeding, officers) -> bool:
	var session = Session.new(data, breeding, officers)
	session.new_game("LOC-QA-SCOPE-0001", "Hawthorne")
	var starters: int = int(data.parsed["breeding"]["starter_roster"]["count"])
	if session.living_count() != starters:
		return false
	session.use_clock("2027-01-11T00:05:00Z")
	if session.clock.day_index() != 375:
		print("loop day ", session.clock.day_index())
		return false
	if session.label_terrain("open_field") != "Open Field" or session.label_terrain("river_crossing") != "River Crossing":
		print("terrain label")
		return false
	var oid := str(session.living_ids()[0])
	var skill := str(data.skill_ids[0])
	if not bool(session.train(oid, skill).get("ok", false)):
		return false
	var parents: Array = session.living_ids()
	var first: int = _take_for(session, str(parents[0]))
	if first < 0:
		print("no first assignment")
		return false
	var live: Dictionary = session.messenger_button(first)
	if not bool(live.get("visible", false)) or not bool(live.get("enabled", false)):
		print("button hidden on first view")
		return false
	if str(live.get("label", "")) != session.rally_label() or str(live.get("label", "")) == "":
		print("rally label")
		return false
	var sent: Dictionary = session.send_messenger(first, 1)
	if not bool(sent.get("ok", false)) or not bool(sent.get("sent_in_log", false)):
		print("messenger ", sent)
		return false
	var grey: Dictionary = sent.get("button", {})
	if not bool(grey.get("visible", false)) or bool(grey.get("enabled", true)):
		print("button not grey")
		return false
	session.finish_watch(first)
	if bool(session.messenger_button(first).get("visible", true)):
		print("rewatch still has a button")
		return false
	while session.remaining_ranked() > 0:
		if _take_for(session, str(parents[0])) < 0:
			print("could not spend the day")
			return false
	session.use_clock("2027-01-12T00:05:00Z")
	var cap: int = int(data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	if session.remaining_ranked() != cap:
		return false
	while session.remaining_ranked() > 0:
		if _take_for(session, str(parents[1])) < 0:
			print("could not spend the next day")
			return false
	var ids: Array = session.living_ids()
	var need: int = int(data.parsed["breeding"]["limits"]["min_battles_to_breed"])
	var left := str(ids[0])
	var right := str(ids[1])
	if int(session.living(left).get("battles", 0)) < need or int(session.living(right).get("battles", 0)) < need:
		print("battles ", session.living(left).get("battles", 0), " ", session.living(right).get("battles", 0))
		return false
	var child: Dictionary = session.breed_pair(left, right)
	if not bool(child.get("ok", false)):
		print("breed ", child.get("reason", ""))
		return false
	return session.living_count() == starters + 1


func _take_for(session, oid: String) -> int:
	var opened: Dictionary = session.open_assignments()
	var rank := str(session.living(oid).get("rank_id", ""))
	for row in opened.get("options", []):
		var opt: Dictionary = row
		var allowed: Array = opt.get("eligible_ranks", [])
		if allowed.has(rank) and str(opt.get("status", "")) == "open":
			var step: Dictionary = session.take_assignment(oid, str(opt.get("option_id", "")))
			if bool(step.get("ok", false)):
				return int(step.get("archive_index", -1))
	return -1
