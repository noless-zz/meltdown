extends RefCounted

## The m4 suite's `secondary_fitted` step (#1650, CMB-1, CRF-3, CRF-4, MP-2,
## DEV-6, decision record 0005): run 12345's first level flown from a scratch
## profile that has the Slug Thrower and banks the Breaker Charge's cost; the
## hub then builds the Breaker Charge, mounts it in Secondary 1 and launches,
## the level starts with it at full ammunition, the left trigger fires it once
## and the simulation ends on the hash pinned in `secondary_fitted.json`. The
## pilot's own profile and fitting are never touched.

const SUITE_PATH: String = "res://acceptance/suites/m4.json"
const STEP_ID: String = "secondary_fitted"
const CHECK: GDScript = preload("res://acceptance/checks/secondary_fitted_check.gd")
## The replay is two seconds of idle input; the runner flies one tick per frame.
const FRAME_LIMIT: int = 5000

var _quit_codes: Array[int] = []


func test_the_step_flies_run_12345_from_a_scratch_profile() -> String:
	var found: AcceptanceStep = null
	for step: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if step.id == STEP_ID:
			found = step
	if found == null:
		return "m4 lacks %s" % STEP_ID
	if found.run_seed != 12345 or found.profile_path == "" or found.checks[-1] != STEP_ID:
		return "the step flies run %d from '%s' with checks %s" % [found.run_seed, found.profile_path, found.checks]
	var profile: Profile = ProfileStore.new(found.profile_path).load_profile()
	if profile.crafted.has(CHECK.BUILD):
		return "the scratch profile has already crafted %s" % CHECK.BUILD
	if CHECK.pinned_hash() < 0:
		return "%s pins no hash" % CHECK.PINNED_FILE
	return ""


func test_the_runner_passes_the_step_and_leaves_no_scratch_files() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if not str(measured.get("secondary", "")).begins_with(CHECK.BUILD) or measured.get("ammo_after", -1) \
				!= int(measured.get("ammo_at_launch", 0)) - 1:
			problem = "the step measured %s" % measured
		elif FileAccess.file_exists(CHECK.PROFILE_FILE) or FileAccess.file_exists(CHECK.FITTING_FILE):
			problem = "the step left its scratch files behind"
	_done(runner)
	return problem


## #2233: on a device the unworn headset points anywhere, and on the start
## preset look-aim took the shot's aim from it, so the hash followed the
## headset (a nightly run read 1148613483). Before the fix a head pitched down
## and turned gave 4292267005 here. The shot must fly along the nose whatever
## the head does, and the head's trust is handed back afterwards.
func test_the_pinned_hash_holds_with_the_head_turned_away() -> String:
	var runner: AcceptanceRunner = _run(Transform3D(Basis.from_euler(Vector3(deg_to_rad(-30.0), deg_to_rad(40.0), 0.0)),
			Vector3(0.0, 1.2, 0.0)))
	var problem: String = ""
	var comfort: ComfortWiring = runner.main.get("comfort") as ComfortWiring
	if runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif comfort.look_aim.head_trusted == CHECK.head_untrusted or comfort.swivel.head_trusted == CHECK.head_untrusted:
		problem = "the check left the head untrusted"
	_done(runner)
	return problem


func _on_quit(code: int) -> void:
	_quit_codes.append(code)


## Runs the step; `head` is the headset camera's pose, tracked space.
func _run(head: Transform3D = Transform3D.IDENTITY) -> AcceptanceRunner:
	_quit_codes.clear()
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	(main.get_node("XRRig").get_node("Camera") as Node3D).transform = head
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
