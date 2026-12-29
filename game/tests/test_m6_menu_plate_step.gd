extends RefCounted

## The m6 `menu_plate` step (#1548, CRW-2, CMF-8, decision record 0005): run
## through the acceptance runner on the real scene, the menu opened at the home
## base at every comfort preset has an opaque plate clear of every station
## screen from the seat, row text that reads and a plate that fits the view;
## what falls behind it is hidden and comes back when it closes, and nothing
## else moves. The pilot's own files and comfort preset are left as they were.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/menu.json"
const CHECK: GDScript = preload("res://acceptance/checks/menu_plate_check.gd")
const FRAME_LIMIT: int = 20000

## Watches the pictures of the step `_runner` flies (#3232).
static var _words: PictureWordsStood = null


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
	_words = PictureWordsStood.new(runner)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		_words.frame_ended()
		frames += 1
	return runner


static func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()


func test_the_check_is_registered_and_the_step_is_in_the_menu_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK and found.checks[-1] != CHECK.CHECK:
			return "step %s checks %s; its own check must be last" % [found.id, found.checks]
	return ""


func test_the_runner_passes_the_step_at_every_preset() -> String:
	var runner: AcceptanceRunner = _runner()
	var problem: String = ""
	var preset: int = -1
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		for each: int in CHECK.PRESETS:
			if not str(measured.get("menu_plate_%d" % each, "")).begins_with("text "):
				problem = "preset %d measured %s" % [each, measured.get("menu_plate_%d" % each, "nothing")]
		preset = ((runner.main.get("comfort") as ComfortWiring).number)
	if problem == "":
		problem = _words.problem(1)
	_words = null
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	_done(runner)
	if problem == "" and preset != ComfortPresetFiles.START_NUMBER:
		return "the step left comfort preset %d, not %d" % [preset, ComfortPresetFiles.START_NUMBER]
	return problem
