extends SceneTree
## Viewer fixture: one Hold the Fort battle written for the art screenshots.
## Does not touch balance suites or campaign boards.

const BalanceData = preload("res://scripts/balance_data.gd")
const OfficerRecord = preload("res://scripts/officer_record.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Session = preload("res://scripts/play_session.gd")
const Resolver = preload("res://scripts/battle_resolver.gd")
const Records = preload("res://scripts/records.gd")
const HashUtil = preload("res://scripts/hash_util.gd")


func _init() -> void:
	var out := "res://sim_out/m4_fort.json"
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if str(args[i]) == "--out" and i + 1 < args.size():
			out = str(args[i + 1])
		i += 1
	var data = BalanceData.create()
	if data == null:
		quit(1)
		return
	var officers = OfficerRecord.new(data)
	var session = Session.new(data, Breeding.new(data, officers), officers)
	session.new_game("LOC-QA-SCOPE-0001", "Hawthorne")
	var oid := str(session.living_ids()[0])
	var who: Dictionary = session.living(oid)
	who["name"] = session.display_name(who)
	var scenario: Dictionary = data.parsed["scenarios"]["scenarios"]["hold_the_fort"]
	var garrison_budget := int(scenario["defender"]["point_budget"])
	var attacker_budget := int(scenario["attacker"]["point_budget"])
	var garrison_units: Dictionary = data.archetype_companies("combined", garrison_budget, true)
	var attacker_units: Dictionary = data.archetype_companies("combined", attacker_budget, true)
	var stance := str(data.stance_ids[0])
	var foe: Dictionary = who.duplicate(true)
	foe["id"] = "%s-foe" % oid
	foe["name"] = "Reds"
	var army_a: Dictionary = Records.army({
		"stance": "aggressive",
		"side_name": "Reds",
		"units": attacker_units,
		"reserve": {},
		"officer": foe,
		"messenger": null,
	})
	var army_b: Dictionary = Records.army({
		"stance": stance,
		"side_name": "Blues",
		"units": garrison_units,
		"reserve": {},
		"officer": who,
		"messenger": null,
	})
	var seed := HashUtil.hash32(20261123, "M4FORT", 0)
	var terrain := str(scenario.get("terrain", "open_field"))
	var fought: Dictionary = Resolver.new(data).resolve_battle(army_a, army_b, terrain, seed, scenario, true)
	var slots := {"A": [], "B": []}
	for side in ["A", "B"]:
		var army: Dictionary = army_a if side == "A" else army_b
		var units: Dictionary = army.get("units", {})
		for uid in data.unit_ids:
			var n := int(units.get(uid, 0))
			for _k in n:
				(slots[side] as Array).append({"unit": str(uid)})
	var doc := {
		"terrain": terrain,
		"scenario": "hold_the_fort",
		"side_names": {"A": "Reds", "B": "Blues"},
		"slots": slots,
		"log": fought.get("log", {}),
	}
	var path := out
	if path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc))
	f.close()
	print("M4_FORT ", path, " ticks ", (doc["log"].get("ticks", []) as Array).size())
	quit(0)
