extends RefCounted
## Single parser for process flags.
## AC-8-PUBLIC-FLAGS-IGNORED: a public/default launch ignores --scope-id,
## --clock, --local-clock and --net-state. Those four apply only when a QA
## build feature is set, --qa-mode is present, a headless --script harness
## is running, or a screenshot driver (--shot / --out) is invoked.

const FLAG_SCOPE := "--scope-id"
const FLAG_CLOCK := "--clock"
const FLAG_LOCAL := "--local-clock"
const FLAG_NET := "--net-state"
const FLAG_SUITE := "--suite"
const FLAG_SEED := "--master-seed"
const FLAG_TRIAL := "--trial"
const FLAG_OUT := "--out"
const FLAG_SMOKE := "--smoke"
const FLAG_QA := "--qa-mode"
const FLAG_SHOT := "--shot"


static func cmdline_args() -> PackedStringArray:
	var user := OS.get_cmdline_user_args()
	if not user.is_empty():
		return user
	return _after_dash(OS.get_cmdline_args())


static func qa_enabled(args: PackedStringArray = PackedStringArray()) -> bool:
	if OS.has_feature("qa_build"):
		return true
	var probe := args
	if probe.is_empty():
		probe = cmdline_args()
	for a in probe:
		var token := str(a)
		if token == FLAG_QA or token == FLAG_SHOT or token == FLAG_OUT:
			return true
	var all := OS.get_cmdline_args()
	for a in all:
		if str(a) == FLAG_QA:
			return true
	return false


static func parse_user_args(args: PackedStringArray) -> Dictionary:
	var out := {
		"scope_id": "",
		"clock": "",
		"local_clock": "",
		"net_state": "",
		"suite": "",
		"master_seed": 0,
		"has_seed": false,
		"trial": -1,
		"out": "",
		"smoke": false,
		"qa_mode": false,
	}
	var i := 0
	while i < args.size():
		var a := str(args[i])
		if a == FLAG_SMOKE:
			out["smoke"] = true
			i += 1
			continue
		if a == FLAG_QA:
			out["qa_mode"] = true
			i += 1
			continue
		if i + 1 >= args.size():
			i += 1
			continue
		var val := str(args[i + 1])
		if a == FLAG_SCOPE:
			out["scope_id"] = val
		elif a == FLAG_CLOCK:
			out["clock"] = val
		elif a == FLAG_LOCAL:
			out["local_clock"] = val
		elif a == FLAG_NET:
			out["net_state"] = val
		elif a == FLAG_SUITE:
			out["suite"] = val
		elif a == FLAG_SEED:
			out["master_seed"] = int(val)
			out["has_seed"] = true
		elif a == FLAG_TRIAL:
			out["trial"] = int(val)
		elif a == FLAG_OUT:
			out["out"] = val
		i += 1
		i += 1
	return out


static func player_flags(args: PackedStringArray = PackedStringArray()) -> Dictionary:
	var probe := args
	if probe.is_empty():
		probe = cmdline_args()
	var parsed: Dictionary = parse_user_args(probe)
	if qa_enabled(probe):
		parsed["ignored_public_flags"] = false
		return parsed
	var had := str(parsed.get("scope_id", "")) != "" or str(parsed.get("clock", "")) != "" or str(parsed.get("local_clock", "")) != "" or str(parsed.get("net_state", "")) != ""
	parsed["scope_id"] = ""
	parsed["clock"] = ""
	parsed["local_clock"] = ""
	parsed["net_state"] = ""
	parsed["ignored_public_flags"] = had
	return parsed


static func _after_dash(all: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	var seen := false
	for a in all:
		if seen:
			out.append(str(a))
		elif str(a) == "--":
			seen = true
	return out
