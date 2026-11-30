extends RefCounted

## The m6 `aim_ray_targets` step (#1520, CRW-2, RUN-1, PLT-5, DEV-6, decision
## record 0005): lane-c's `m6/hands` part, run through the acceptance runner on
## the real scene. In both hand modes a scripted aim at every shaft, station,
## Fitting Bay slot and open menu row is picked by the selection, and the aim
## ray's dot sits across from it. The pointing trigger enters the Fitting Bay
## left-handed and confirms the menu's Close row in both modes (#1538). The pilot's own files and hand mode are left
## as they were.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/hands.json"
const CHECK: GDScript = preload("res://acceptance/checks/aim_ray_targets_check.gd")
const FRAME_LIMIT: int = 40000


static func _runner() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


func test_the_check_is_registered_and_the_step_is_in_the_hands_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	if not suite.includes.has("m6/hands"):
		return "m6 does not include m6/hands: %s" % [suite.includes]
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
			return "" if found.checks[-1] == found.id else "step %s checks %s; its own check must be last" % [found.id, found.checks]
	return "the m6 suite has no step %s" % CHECK.CHECK


func test_the_ray_check_wants_the_dot_across_from_the_target() -> String:
	var ray: AimRay = AimRay.new()
	var from: Vector3 = Vector3(0.2, -0.3, 0.0)
	var target: Vector3 = Vector3(0.0, 0.1, -1.2)
	var aimed: Transform3D = AcceptanceAimProbe.aim(from, target)
	var problem: String = ""
	ray.hide_ray()
	if AcceptanceAimProbe.ray_off(ray, aimed, target, "t") == "":
		problem = "a hidden ray passed"
	ray.show_from(aimed, AimTargets.on_ray(aimed.origin, -aimed.basis.z, target))
	if problem == "" and AcceptanceAimProbe.ray_off(ray, aimed, target, "t") != "":
		problem = "a dot on the target failed: %s" % AcceptanceAimProbe.ray_off(ray, aimed, target, "t")
	ray.show_from(aimed, null)
	if problem == "" and AcceptanceAimProbe.ray_off(ray, aimed, target, "t") == "":
		problem = "a ray that fades out with no dot passed"
	ray.show_from(aimed, from + (target - from) * 0.5)
	if problem == "" and AcceptanceAimProbe.ray_off(ray, aimed, target, "t") == "":
		problem = "a dot halfway to the target passed"
	ray.free()
	return problem


func test_the_probe_names_the_other_hand_and_mirrors_its_side() -> String:
	if AcceptanceAimProbe.other(AimHand.RIGHT) != AimHand.LEFT or AcceptanceAimProbe.other(AimHand.LEFT) != AimHand.RIGHT:
		return "the other hand is not the twin"
	if AcceptanceAimProbe.side(AimHand.RIGHT, 0.2) <= 0.0 or AcceptanceAimProbe.side(AimHand.LEFT, 0.2) >= 0.0:
		return "the pointing hand is not on its own side"
	return ""


func test_the_runner_passes_the_step_in_both_hand_modes() -> String:
	var runner: AcceptanceRunner = _runner()
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		for what: String in ["shafts", "stations", "bay slots", "menu rows"]:
			if not str(measured.get("pointed", "")).contains(what):
				problem = "the step pointed at no %s: %s" % [what, measured]
		if problem == "" and str(measured.get("shaft_taken", "")) == "":
			problem = "the left hand took no shaft: %s" % measured
	var mapping: ThumbstickMapping = runner.main.get("mapping") as ThumbstickMapping if runner.main != null else null
	if problem == "" and mapping != null and mapping.left_handed:
		problem = "the step left the scene in left-handed mode"
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
