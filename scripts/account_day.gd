extends RefCounted
## One UTC day record for ranked battles, breeds and training clicks.
## Parent cooldown stays on the officer. This record is the daily counter.


static func empty(day_index: int) -> Dictionary:
	return {
		"day": day_index,
		"ranked": 0,
		"breeds": 0,
		"clicks": 0,
		"by_officer": {},
	}


static func roll(day: Dictionary, day_index: int) -> Dictionary:
	var prev := int(day.get("day", day_index))
	if day_index > prev:
		return empty(day_index)
	return day.duplicate(true)
