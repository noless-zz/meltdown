extends RefCounted

## The `gate_lip` acceptance check and its m6 step (#1849, GFX-2, decision
## record 0005): the check is registered, the step flies seed 57 with the hash
## its replay pins, after the other look steps; and on that level the check
## picks a gate whose frame has an outer side, with both cameras in open space
## above the gate, looking down into it from either side of the wall.

const SeedSweep := preload("res://tests/seed_sweep.gd")
const CHECK_SCRIPT: String = "res://acceptance/checks/gate_lip_check.gd"
const STEP_ID: String = "gate_lip"
const STEP_SEED: int = 57
const STEP_HASH: int = 4261024994


static func _check() -> GDScript:
	return load(CHECK_SCRIPT) as GDScript


func test_the_check_is_registered_and_the_step_ends_the_m6_look_steps() -> String:
	if not AcceptanceCheckFiles.known_checks().has(STEP_ID):
		return "gate_lip is not a known check: %s" % AcceptanceCheckFiles.problem()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://acceptance/suites/m6/look.json"))
	var steps: Array = (parsed as Dictionary)["steps"]
	if str((steps[steps.size() - 1] as Dictionary)["id"]) != STEP_ID:
		return "gate_lip is not the last look step"
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return "m6 did not load: %s" % (suites[0].error if suites.size() == 1 else "")
	for step: AcceptanceStep in suites[0].steps:
		if step.id != STEP_ID:
			continue
		if not step.checks.has(STEP_ID) or not step.checks.has(AcceptanceStep.CHECK_FINAL_HASH):
			return "gate_lip does not run its check and the final hash"
		if step.level_seed != STEP_SEED or step.expected_hash != STEP_HASH:
			return "gate_lip flies seed %d pinned at %d" % [step.level_seed, step.expected_hash]
		return ""
	return "m6 has no gate_lip step"


func test_the_gate_on_the_steps_level_has_an_outer_side_and_both_cameras_look_down_into_it() -> String:
	var union: BoxUnion = MineGenerator.generate(STEP_SEED, SeedSweep.load_modules(), SeedSweep.MODULE_COUNT).union
	var look: Dictionary = LevelLook.load_file()
	var gate: Dictionary = _check().call("pick_gate", union, float(look["frame_depth_m"]), float(look["frame_width_m"]))
	if gate.is_empty():
		return "no gate picked on seed %d" % STEP_SEED
	if int(gate["outer_sides"]) <= 0:
		return "the gate picked has no outer side: %s" % gate
	var centre: Vector3 = gate["centre"]
	var normal: Vector3 = gate["normal"]
	var poses: Dictionary = gate["poses"]
	for side: String in ["room_side", "far_side"]:
		var pose: Transform3D = poses[side]
		if not LevelFrameSides.in_open_space(union, pose.origin):
			return "the %s camera at %s stands in rock" % [side, pose.origin]
		var ahead: Vector3 = -pose.basis.z
		if ahead.dot((centre - pose.origin).normalized()) < 0.999:
			return "the %s camera does not look at the gate" % side
		if ahead.y >= 0.0:
			return "the %s camera does not look down" % side
		var out: float = (pose.origin - centre).dot(normal)
		if (side == "room_side") != (out > 0.0):
			return "the %s camera is on the wrong side of the wall (%.2f m along its normal)" % [side, out]
	return ""


func test_a_level_without_a_doorway_gives_no_gate() -> String:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3.ZERO, Vector3(10, 8, 10))]
	var gate: Dictionary = _check().call("pick_gate", BoxUnion.new(boxes), 0.6, 0.3)
	return "" if gate.is_empty() else "a lone room gave the gate %s" % gate
