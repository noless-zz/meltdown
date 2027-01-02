extends RefCounted

## The m6 `slot_popup_sides` step (#1799, SLV-1, PLT-5, decision records 0005
## and 0011): after the slot replay, on all four presets the popup's left
## choice names and replaces the read-out on the left of the console, for
## primaries and secondaries, and the popup is photographed above the console,
## both with their words, which stood before the picture was taken (#3303).

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "slot_popup_sides"
const FRAME_LIMIT: int = 20000

var _words: PictureWordsStood = null
var _quit_codes: Array[int] = []


func test_the_step_finds_the_popup_and_console_agree() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif runner.reports[0].steps.size() != 1:
		problem = "the suite has %d slot_popup_sides steps" % runner.reports[0].steps.size()
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		for number: int in range(1, 5):
			var words: Variant = measured.get("preset%d_secondary_words" % number)
			if words != ["Replace SEC 2 (left)", "Replace SEC 1 (right)"]:
				problem = "preset %d's secondary choices read %s" % [number, words]
		if problem == "" and measured.get("shot_primary_words") != ["Replace PRI 2 (left)", "Replace PRI 1 (right)"]:
			problem = "the photographed primary choices read %s" % [measured.get("shot_primary_words")]
		for kind: String in ["primary", "secondary"]:
			var shot: String = str(measured.get("screenshot_%s" % kind, "none"))
			if problem == "" and not shot.contains("slot_popup_sides_%s.png" % kind):
				problem = "of the %s picture it says: %s" % [kind, shot]
		if problem == "":
			problem = _words.problem(2)
	_done(runner)
	return problem


func _on_quit(code: int) -> void:
	_quit_codes.append(code)


func _run() -> AcceptanceRunner:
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
	runner.setup(main, suites, null)
	_words = PictureWordsStood.new(runner)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		_words.frame_ended()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
