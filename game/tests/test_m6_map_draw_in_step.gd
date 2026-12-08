extends RefCounted

## The m6 `map_draw_in` step (#1997, part 2 of #614; MAP-1, GFX-6, CMF-8,
## DEV-6): the owner judges the draw-in from its pictures, so the step flies the
## G2 bot flight on preset 1 with the map open in the cockpit and takes
## screenshots while the first tunnel the bot finds draws in and after. Flown
## here up to the last picture: the bot's first new box is found at tick 1534.

const PART_PATH: String = "res://acceptance/suites/m6/hands.json"
const STEP_ID: String = "map_draw_in"
## The hash `bot_clears_g2_level` pins for the same flight.
const G2_HASH: int = 3933338129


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


func test_the_step_opens_the_map_on_preset_1_on_the_g2_flight() -> String:
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % STEP_ID):
		return "%s does not hold the %s step" % [PART_PATH, STEP_ID]
	var suite: AcceptanceSuite = _shipped_step()
	if suite.steps.size() != 1:
		return "m6 has %d %s steps" % [suite.steps.size(), STEP_ID]
	var step: AcceptanceStep = suite.steps[0]
	if step.preset != 1 or step.map_place == "":
		return "the step flies preset %d with the map at '%s'; want preset 1, map open" % [step.preset, step.map_place]
	if step.expected_hash != G2_HASH or not step.checks.has(AcceptanceStep.CHECK_FINAL_HASH):
		return "the step does not pin the G2 flight's own hash %d" % G2_HASH
	if step.screenshot_ticks.size() < 3:
		return "screenshots %s: want pictures during the draw-in and one after" % [step.screenshot_ticks]
	return ""


func test_the_flown_step_has_pictures_while_a_tunnel_draws_in_and_after() -> String:
	var suite: AcceptanceSuite = _shipped_step()
	if suite.steps.size() != 1:
		return "m6 has %d %s steps" % [suite.steps.size(), STEP_ID]
	var shots: Array[int] = suite.steps[0].screenshot_ticks
	var last_shot: int = shots.max()
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.call("attach_cockpit_frame")
	var map: MapWiring = main.get("map") as MapWiring
	map.attach(main.get_node("XRRig"), main.get("mapping") as ThumbstickMapping)
	runner.setup(main, suites, null)
	## tick -> [drawing, open]
	var seen: Dictionary = {}
	var frames: int = 0
	while frames < last_shot * 2:
		runner.process_frame(1.0 / 60.0)
		frames += 1
		var session: LocalSession = main.get("session")
		if session == null or map.hologram == null:
			continue
		seen[session.sim.tick] = [map.hologram.draw_in().drawing(), map.hologram.visible]
		if session.sim.tick >= last_shot:
			break
	main.free()
	runner.free()
	MapChoice.current_place = MapChoice.PLACE_HAND
	var during: int = 0
	for tick: int in shots:
		var state: Array = seen.get(tick, [false, false])
		if not bool(state[1]):
			return "the map was closed at the picture at tick %d" % tick
		if bool(state[0]):
			during += 1
	if during < 2:
		return "only %d of the pictures %s caught a tunnel drawing in" % [during, shots]
	if bool((seen.get(last_shot, [true, true]) as Array)[0]):
		return "a tunnel was still drawing in at the last picture, tick %d" % last_shot
	return ""
