extends RefCounted
## One barracks: starters, training clicks, breeding, and a versioned save.
## The file is the document below. Saving it twice yields the same bytes.

const HashUtil = preload("res://scripts/hash_util.gd")
const Records = preload("res://scripts/records.gd")
const GameClock = preload("res://scripts/game_clock.gd")
const AccountDay = preload("res://scripts/account_day.gd")

var data
var breeding
var officers
var clock
var day: Dictionary = {}
var barracks: Dictionary = {}
var scope_id := ""
var house := ""


func _init(balance, breed, offs) -> void:
	data = balance
	breeding = breed
	officers = offs
	clock = GameClock.new()
	day = AccountDay.empty(0)
	barracks = breeding.empty_barracks()


func new_game(scope: String, house_name: String) -> void:
	scope_id = scope
	house = house_name
	clock = GameClock.new()
	clock.set_offline(0)
	day = AccountDay.empty(clock.day_index())
	barracks = breeding.empty_barracks()
	var made: Dictionary = breeding.starter_roster(scope, house_name)
	for who in made["officers"]:
		var admitted: Dictionary = breeding.admit(barracks, who)
		barracks = admitted["barracks"]


func document() -> Dictionary:
	return _canon({
		"v": Records.SAVE_VERSION,
		"scope_id": scope_id,
		"house": house,
		"clock": clock.to_record(),
		"day": day.duplicate(true),
		"barracks": barracks.duplicate(true),
	})


func text() -> String:
	return HashUtil.json_text(document())


func read_text(body: String) -> bool:
	var parsed = JSON.parse_string(body)
	if not (parsed is Dictionary):
		return false
	return apply_document(parsed)


func apply_document(doc: Dictionary) -> bool:
	if int(doc.get("v", 0)) != Records.SAVE_VERSION:
		return false
	var next := GameClock.new()
	if not next.load_record(doc.get("clock", {})):
		return false
	if not (doc.get("day") is Dictionary) or not (doc.get("barracks") is Dictionary):
		return false
	clock = next
	day = _canon((doc["day"] as Dictionary).duplicate(true))
	barracks = _canon((doc["barracks"] as Dictionary).duplicate(true))
	scope_id = str(doc.get("scope_id", ""))
	house = str(doc.get("house", ""))
	return true


func living_ids() -> Array:
	var ids: Array = barracks.get("living", {}).keys()
	ids.sort()
	return ids


func ghost_ids() -> Array:
	var ids: Array = barracks.get("ghosts", {}).keys()
	ids.sort()
	return ids


func living(oid: String) -> Dictionary:
	return (barracks["living"] as Dictionary).get(oid, {})


func roster_cap() -> int:
	return int(data.parsed["breeding"]["roster"]["cap"])


func living_count() -> int:
	return (barracks["living"] as Dictionary).size()


func train(oid: String, skill_id: String) -> Dictionary:
	var who: Dictionary = living(oid)
	if who.is_empty():
		return {"ok": false, "reason": "not_living"}
	var step: Dictionary = officers.train_click(who, skill_id, day)
	if bool(step.get("ok", false)):
		barracks["living"][oid] = step["officer"]
		day = step["day"]
	return step


func preview_pair(left_id: String, right_id: String) -> Dictionary:
	return breeding.preview(living(left_id), living(right_id), breeding.pedigree(barracks))


func carrier_lines(oid: String) -> Array:
	var who: Dictionary = living(oid)
	if who.is_empty():
		who = (barracks["ghosts"] as Dictionary).get(oid, {})
	var lines: Array = []
	if who.is_empty():
		return lines
	var ped: Dictionary = breeding.pedigree(barracks)
	for slot in breeding.slots():
		var text := str(breeding.carrier_text(who, ped, str(slot)))
		if text != "":
			lines.append("%s: %s" % [str(slot), text])
	return lines


func breed_pair(left_id: String, right_id: String) -> Dictionary:
	var child_id := "%s-child-%d" % [scope_id, living_count()]
	var seed := HashUtil.hash32(0, scope_id, living_count())
	var step: Dictionary = breeding.try_breed(living(left_id), living(right_id), seed, day, barracks, child_id, "a")
	if bool(step.get("ok", false)):
		barracks = step["barracks"]
		day = step["day"]
	return step


func release_officer(oid: String) -> Dictionary:
	var step: Dictionary = breeding.release(barracks, oid)
	if bool(step.get("ok", false)):
		barracks = step["barracks"]
	return step


func _canon(node):
	if node is bool or node == null:
		return node
	if node is int:
		return node
	if node is float:
		var whole := int(node)
		if float(whole) == node:
			return whole
		return node
	if node is Dictionary:
		var out := {}
		for key in node.keys():
			out[key] = _canon(node[key])
		return out
	if node is Array:
		var out: Array = []
		for item in node:
			out.append(_canon(item))
		return out
	return node


func pad_living(target: int) -> int:
	var source := ""
	if not living_ids().is_empty():
		source = str(living_ids()[0])
	var added := 0
	while living_count() < target and living_count() < roster_cap() and source != "":
		var copy: Dictionary = living(source).duplicate(true)
		var n := 0
		var fresh := "%s-pad-%d" % [scope_id, n]
		while (barracks["living"] as Dictionary).has(fresh) or (barracks["ghosts"] as Dictionary).has(fresh):
			n += 1
			fresh = "%s-pad-%d" % [scope_id, n]
		copy["id"] = fresh
		copy["name"] = str(copy["id"])
		var admitted: Dictionary = breeding.admit(barracks, copy)
		if not bool(admitted.get("ok", false)):
			break
		barracks = admitted["barracks"]
		added += 1
	return added
