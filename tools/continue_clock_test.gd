extends SceneTree
## Continue rolls daily limits at 00:00 UTC from the authoritative clock.

const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")
const SaveStore = preload("res://game/save_store.gd")
const Civil = preload("res://scripts/civil_time.gd")


func _init() -> void:
	var data = BalanceData.create()
	var officers = OfficerRecord.new(data)
	var breeding = Breeding.new(data, officers)
	var session = Session.new(data, breeding, officers)
	session.new_game("local-house", "Hawthorne")
	session.use_clock("2026-11-23T12:00:00Z")
	var oid := str(session.living_ids()[0])
	session.set_army(oid, session.suggest_army(oid), str(data.stance_ids[0]))
	var opened: Dictionary = session.open_assignments()
	var rank := str(session.living(oid).get("rank_id", ""))
	for row in opened.get("options", []):
		var opt: Dictionary = row
		var allowed: Array = opt.get("eligible_ranks", [])
		if allowed.has(rank) and str(opt.get("status", "")) == "open":
			session.take_assignment(oid, str(opt.get("option_id", "")))
			break
	var used: int = session.remaining_ranked()
	var body: String = session.text()
	SaveStore.write_atomic(body)
	var same = Session.new(data, breeding, officers)
	same.read_text(SaveStore.read_body())
	same.use_clock("2026-11-23T18:00:00Z")
	var same_ok: bool = same.remaining_ranked() == used and same.clock.day_index() == session.clock.day_index()
	var nxt = Session.new(data, breeding, officers)
	nxt.read_text(SaveStore.read_body())
	nxt.use_clock("2026-11-24T00:00:00Z")
	var cap: int = int(data.parsed["economy"]["daily_limits"]["ranked_battles_per_day"])
	var next_ok: bool = nxt.remaining_ranked() == cap and nxt.clock.day_index() == session.clock.day_index() + 1
	var malformed: bool = not Civil.is_iso("2030-01-01")
	var before_day: int = nxt.clock.day_index()
	nxt.use_clock("2030-01-01")
	var reject_ok: bool = malformed and nxt.clock.day_index() == before_day
	var ok: bool = same_ok and next_ok and reject_ok
	print("CONTINUE_CLOCK same=", same_ok, " next=", next_ok, " reject=", reject_ok, " used=", used, " cap=", cap)
	print("CONTINUE_CLOCK pass=", ok)
	quit(0 if ok else 1)
