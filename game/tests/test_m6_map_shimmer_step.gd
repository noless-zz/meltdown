extends RefCounted

## The m6 `map_shimmer` step (#1998, part 3 of #614; MAP-1, GFX-6, CMF-8,
## DEV-6): the G2 bot flight on preset 3, where the shimmer is on, with the map
## open in the cockpit, and pictures across one slow swell. The shimmer itself
## is judged in the headset (gate #1304); the step shows the map still reads.

const PART_PATH: String = "res://acceptance/suites/m6/hands.json"
const STEP_ID: String = "map_shimmer"
## The hash `bot_clears_g2_level` pins for the same flight.
const G2_HASH: int = 3933338129


func test_the_step_opens_the_map_on_a_preset_that_shimmers() -> String:
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % STEP_ID):
		return "%s does not hold the %s step" % [PART_PATH, STEP_ID]
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if found.size() != 1 or found[0].error != "":
		return "m6 did not load"
	var steps: Array[AcceptanceStep] = []
	for step: AcceptanceStep in found[0].steps:
		if step.id == STEP_ID:
			steps.append(step)
	if steps.size() != 1:
		return "m6 has %d %s steps" % [steps.size(), STEP_ID]
	var step: AcceptanceStep = steps[0]
	if MapEffects.load_file().shimmer_depth_for(step.preset) <= 0.0 or step.map_place == "":
		return "the step flies preset %d with the map at '%s'; want a shimmering preset, map open" \
				% [step.preset, step.map_place]
	if step.expected_hash != G2_HASH or not step.checks.has(AcceptanceStep.CHECK_FINAL_HASH):
		return "the step does not pin the G2 flight's own hash %d" % G2_HASH
	var effects: MapEffects = MapEffects.load_file()
	var span: float = float(step.screenshot_ticks.max() - step.screenshot_ticks.min()) / 60.0
	if step.screenshot_ticks.size() < 3 or span * effects.shimmer_hz < 0.5:
		return "screenshots %s do not span half a swell at %s Hz" % [step.screenshot_ticks, effects.shimmer_hz]
	return ""
