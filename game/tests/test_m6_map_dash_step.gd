extends RefCounted

## The m6 `map_dash` step and the suite field `map_place` it uses (#1712,
## MAP-1, GFX-2, DEV-6, DEV-7): the owner judges the larger dash map from a
## screenshot on each cockpit, so the step flies the test-tunnel sweep of
## `cockpit_look` with the map open in the cockpit place, one picture per
## preset. The field is read and checked; while the step flies the map hangs
## open in the cockpit frame; afterwards the scene's place and open state are
## back; and the sweep's own hash shows the map left the simulation alone.

const PART_PATH: String = "res://acceptance/suites/m6/ship.json"
const STEP_ID: String = "map_dash"
## The hash `cockpit_look` pins for the same sweep.
const SWEEP_HASH: int = 1960961122
const FRAME_SECONDS: float = 0.25
const FRAME_LIMIT: int = 600
const STEP_JSON: String = "{\"id\": \"m\", \"replay\": \"res://acceptance/replays/frame_budget_flight.replay\", \"map_place\": \"cockpit\", \"checks\": [\"no_script_errors\"]}"


static func _suite(steps: String) -> AcceptanceSuite:
	return AcceptanceSuite.parse_json("{\"name\": \"t1712\", \"steps\": [%s]}" % steps)


static func _shipped_step() -> AcceptanceSuite:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	var only: AcceptanceSuite = AcceptanceSuite.new()
	only.name = "m6"
	if found.size() != 1 or found[0].error != "":
		return only
	for step: AcceptanceStep in found[0].steps:
		if step.id == STEP_ID:
			only.steps.append(step)
	return only


func test_the_field_parses_and_a_bad_one_is_named() -> String:
	var suite: AcceptanceSuite = _suite(STEP_JSON)
	if suite.error != "":
		return suite.error
	if suite.steps[0].map_place != MapChoice.PLACE_COCKPIT:
		return "map_place read as \"%s\"" % suite.steps[0].map_place
	var cases: Dictionary = {
		STEP_JSON.replace("\"cockpit\"", "\"dash\""): "map_place: must be one of",
		STEP_JSON.replace("\"cockpit\"", "1"): "map_place: must be one of",
		STEP_JSON.replace("\"replay\": \"res://acceptance/replays/frame_budget_flight.replay\", ", ""): "only used with a replay",
	}
	for step_json: String in cases:
		var bad: AcceptanceSuite = _suite(step_json)
		if not bad.error.contains(cases[step_json]):
			return "%s gave '%s', expected %s" % [step_json, bad.error, cases[step_json]]
	return ""


func test_the_step_shows_the_dash_map_on_every_preset() -> String:
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % STEP_ID):
		return "%s does not hold the %s step" % [PART_PATH, STEP_ID]
	var suite: AcceptanceSuite = _shipped_step()
	if suite.steps.size() != 1:
		return "m6 has %d %s steps" % [suite.steps.size(), STEP_ID]
	var step: AcceptanceStep = suite.steps[0]
	if step.map_place != MapChoice.PLACE_COCKPIT:
		return "the step flies with the map in \"%s\"" % step.map_place
	if step.expected_hash != SWEEP_HASH or not step.checks.has(AcceptanceStep.CHECK_FINAL_HASH):
		return "the step does not pin the sweep's own hash %d" % SWEEP_HASH
	if not step.screenshot_at_end:
		return "the step takes no screenshot at its end"
	var flown: Array[int] = [step.preset]
	var shots_before: int = 0
	for index: int in step.preset_change_ticks.size():
		flown.append(step.preset_change_presets[index])
		for tick: int in step.screenshot_ticks:
			if tick < step.preset_change_ticks[index]:
				shots_before += 1
	flown.sort()
	if flown != [1, 2, 3, 4]:
		return "the step flies presets %s, not each of the four" % [flown]
	if shots_before < 1 + 2 + 3:
		return "the step does not take a screenshot on each preset before changing it"
	return ""


func test_the_shipped_step_passes_with_the_map_open_on_the_dash_and_puts_it_back() -> String:
	var suite: AcceptanceSuite = _shipped_step()
	if suite.steps.size() != 1:
		return "m6 has %d %s steps" % [suite.steps.size(), STEP_ID]
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	# Off the tree `_ready` never runs, so the frame and the map are hung as it would.
	main.call("attach_cockpit_frame")
	var map: MapWiring = main.get("map") as MapWiring
	map.attach(main.get_node("XRRig"), main.get("mapping") as ThumbstickMapping)
	runner.setup(main, suites, null)
	var place_before: String = MapChoice.current_place
	var frames: int = 0
	var mounted: int = 0
	var flown: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		main.call("apply_controls", {})
		main.call("advance_frame", FRAME_SECONDS)
		runner.process_frame(FRAME_SECONDS)
		frames += 1
		if runner.finished or map == null or map.hologram == null:
			continue
		flown += 1
		if map.hologram.visible and map.hologram.get_parent() is CockpitFrame:
			mounted += 1
	var text: String = "\n".join(runner.messages)
	for report: AcceptanceReport in runner.reports:
		for entry: Dictionary in report.steps:
			text += "\n%s: %s" % [entry["result"], entry["message"]]
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	var code: int = runner.exit_code if runner.finished else -1
	var place_after: String = MapChoice.current_place
	var open_after: bool = map != null and map.hologram != null and map.hologram.visible
	main.free()
	runner.free()
	MapChoice.current_place = MapChoice.PLACE_HAND
	if code != AcceptanceRunner.EXIT_PASS:
		return "the step did not pass (exit %d): %s" % [code, text]
	if flown == 0 or mounted < flown / 2:
		return "the map hung open on the dash for %d of %d frames" % [mounted, flown]
	if place_after != place_before or open_after:
		return "after the step the map is in \"%s\" (was \"%s\"), open %s" % [place_after, place_before, open_after]
	return ""
