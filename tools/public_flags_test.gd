extends SceneTree
## AC-8-PUBLIC-FLAGS-IGNORED: a public launch ignores the four QA flags.

const LaunchFlags = preload("res://scripts/launch_flags.gd")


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
	# Public player path strips them unless QA is enabled.
	var public: Dictionary = LaunchFlags.player_flags(args)
	var ignored := str(public.get("scope_id", "x")) == "" and str(public.get("clock", "x")) == "" and str(public.get("local_clock", "x")) == "" and str(public.get("net_state", "x")) == ""
	var qa_args := args.duplicate()
	qa_args.append("--qa-mode")
	var qa: Dictionary = LaunchFlags.player_flags(qa_args)
	var qa_ok := str(qa.get("scope_id", "")) == "LOC-QA-SCOPE-0001" and str(qa.get("clock", "")) != ""
	var ok := parsed_ok and ignored and qa_ok
	print("PUBLIC_FLAGS parsed=", parsed_ok, " ignored=", ignored, " qa=", qa_ok)
	print("AC-8-PUBLIC-FLAGS-IGNORED pass=", ok)
	quit(0 if ok else 1)
