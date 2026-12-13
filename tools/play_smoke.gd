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
	print("stages ", trip, " ", trained, " ", shown, " ", bred, " ", capped, " ", named, " ", rounded, " ", fought)
	ok = trip and trained and shown and bred and capped and named and rounded and fought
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
