extends RefCounted

## What the tests of the base steps that photograph a station ask of their
## report (#2717, DEV-6): shared by `test_m6_workbench_*`, `test_m6_fitting_*`,
## `test_m6_locker_look`, `test_m6_craft_moment` and `test_m6_ship_summary`.


## What is wrong with the pictures `names` in the report of `step` run
## headless, or "": nothing is drawn there, so each must say it was skipped and
## the step's message that no picture was judged. On a display "" is returned:
## the step itself judges what it drew.
static func headless_problem(step: Dictionary, names: Array[String]) -> String:
	if DisplayServer.get_name() != "headless":
		return ""
	var measured: Dictionary = step["measurements"]
	for what: String in names:
		for key: String in ["screenshot_%s" % what, "picture_%s" % what]:
			if not str(measured.get(key, "")).begins_with("skipped"):
				return "a headless run says \"%s\" of %s" % [measured.get(key, ""), key]
	if not str(step["message"]).contains("the pictures were not judged"):
		return "the message hides that no picture was judged: %s" % step["message"]
	return ""
