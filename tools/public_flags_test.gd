extends SceneTree
## AC-8-PUBLIC-FLAGS-IGNORED: a public launch ignores the four QA flags.
## --qa-mode / --out / --shot never enable those flags. Only qa_build does.

const LaunchFlags = preload("res://scripts/launch_flags.gd")
const Civil = preload("res://scripts/civil_time.gd")


func _init() -> void:
	var args := PackedStringArray([
		"--scope-id", "LOC-QA-SCOPE-0001",
		"--clock", "2027-01-11T00:05:00Z",
		"--local-clock", "2027-01-11T00:05:00Z",
		"--net-state", "synced",
	])
	# Parser still reads flags for the harness.
	var parsed: Dictionary = LaunchFlags.parse_user_args(args)
	var parsed_ok := str(parsed["scope_id"]) == "LOC-QA-SCOPE-0001" and str(parsed["clock"]) != "" and str(parsed["net_state"]) == "synced"
	# Public player path strips them unless the qa_build feature is set.
	var public: Dictionary = LaunchFlags.player_flags(args)
	var ignored := str(public.get("scope_id", "x")) == "" and str(public.get("clock", "x")) == "" and str(public.get("local_clock", "x")) == "" and str(public.get("net_state", "x")) == ""
	var qa_args := args.duplicate()
	qa_args.append("--qa-mode")
	qa_args.append("--out")
	qa_args.append("sim_out")
	qa_args.append("--shot")
	qa_args.append("both")
	var qa_cli: Dictionary = LaunchFlags.player_flags(qa_args)
	var cli_ignored := str(qa_cli.get("scope_id", "x")) == "" and str(qa_cli.get("clock", "x")) == ""
	var feature_only := LaunchFlags.qa_enabled() == OS.has_feature("qa_build")
	var malformed_ok := not Civil.is_iso("2030-01-01") and Civil.is_iso("2030-01-01T12:00:00Z") and Civil.unix_from_iso("2030-01-01") == -1
	var ok := parsed_ok and ignored and cli_ignored and feature_only and malformed_ok
	print("PUBLIC_FLAGS parsed=", parsed_ok, " ignored=", ignored, " cli_ignored=", cli_ignored, " feature_only=", feature_only, " malformed=", malformed_ok)
	print("AC-8-PUBLIC-FLAGS-IGNORED pass=", ok)
	quit(0 if ok else 1)
