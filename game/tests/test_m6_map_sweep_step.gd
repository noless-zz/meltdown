extends RefCounted

## The m6 `map_sweep` step (#1996, part 1 of #614; MAP-1, GFX-6, CMF-3,
## DEV-6): the owner judges the open sweep from its pictures, so the step opens
## the map on preset 1 on the G2 level and takes screenshots while the band
## crosses it and after it is gone. Flown here for its first ticks: the sweep
## starts as the map opens and is over before the last picture.

const PART_PATH: String = "res://acceptance/suites/m6/hands.json"
const STEP_ID: String = "map_sweep"
## The hash `bot_clears_g2_level` pins for the same flight.
const G2_HASH: int = 3933338129
## Ticks flown here: past the step's last screenshot.
const TICKS: int = 100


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


func test_the_step_opens_the_map_on_preset_1_with_pictures_in_and_after_the_sweep() -> String:
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % STEP_ID):
		return "%s does not hold the %s step" % [PART_PATH, STEP_ID]
	var suite: AcceptanceSuite = _shipped_step()
	if suite.steps.size() != 1:
		return "m6 has %d %s steps" % [suite.steps.size(), STEP_ID]
	var step: AcceptanceStep = suite.steps[0]
	if step.preset != 1:
		return "the step flies preset %d; the headset check is about preset 1" % step.preset
	if step.map_place == "":
		return "the step does not open the map"
	if step.expected_hash != G2_HASH or not step.checks.has(AcceptanceStep.CHECK_FINAL_HASH):
		return "the step does not pin the G2 flight's own hash %d" % G2_HASH
	var sweep_ticks: int = int(ceil(MapEffects.load_file().sweep_seconds * 60.0))
	var during: int = 0
	var after: int = 0
	for tick: int in step.screenshot_ticks:
		if tick > 2 and tick < sweep_ticks:
			during += 1
		elif tick > sweep_ticks + 2:
			after += 1
	if during < 2 or after < 1:
		return "screenshots %s: want two inside the %d-tick sweep and one after" % [step.screenshot_ticks, sweep_ticks]
	return ""


func test_the_flown_step_sweeps_as_the_map_opens_and_ends_before_the_last_picture() -> String:
	var suite: AcceptanceSuite = _shipped_step()
	if suite.steps.size() != 1:
		return "m6 has %d %s steps" % [suite.steps.size(), STEP_ID]
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.call("attach_cockpit_frame")
	var map: MapWiring = main.get("map") as MapWiring
	map.attach(main.get_node("XRRig"), main.get("mapping") as ThumbstickMapping)
	runner.setup(main, suites, null)
	var sweeping_at: Dictionary = {}
	var frames: int = 0
	while frames < TICKS * 2:
		runner.process_frame(1.0 / 60.0)
		frames += 1
		var session: LocalSession = main.get("session")
		if session == null or map.hologram == null:
			continue
		sweeping_at[session.sim.tick] = map.hologram.sweep().sweeping()
		if session.sim.tick >= TICKS:
			break
	var started: int = map.hologram.sweep().started if map.hologram != null else 0
	var preset: int = map.hologram.sweep().preset() if map.hologram != null else 0
	var last_shot: int = suite.steps[0].screenshot_ticks.max()
	main.free()
	runner.free()
	MapChoice.current_place = MapChoice.PLACE_HAND
	if started < 1:
		return "no sweep started in the step's first %d ticks" % TICKS
	if preset != 1:
		return "the map swept with preset %d's strength" % preset
	if not bool(sweeping_at.get(19, false)):
		return "the map was not sweeping at tick 19 (%s)" % [sweeping_at.keys().slice(0, 30)]
	if bool(sweeping_at.get(last_shot, true)):
		return "the sweep was still running at the last picture, tick %d" % last_shot
	return ""
