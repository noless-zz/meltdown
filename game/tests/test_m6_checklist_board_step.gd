extends RefCounted

## The m6 `checklist_board` step (#2228, DEV-6, DEV-7, decision record 0005):
## lane-a's `m6/checklist` part, run through the acceptance runner on the real
## scene, opens the board on a scratch session, lists its screenshot (skipped
## on the headless display), then places and pins the board and lists a second
## one (#2229), switches to the other gate's checklist and back (#2389), and
## leaves the owner's own checklist and placement alone.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const STEP_ID: String = "checklist_board"
const CHECK: GDScript = preload("res://acceptance/checks/checklist_board_check.gd")


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_m6_suite_has_the_step_in_its_checklist_part() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 has no %s step" % STEP_ID
	if not AcceptanceSuite.load_named("m6")[0].includes.has("m6/checklist"):
		return "m6 does not include m6/checklist"
	return "" if found.checks.has(STEP_ID) else "the step checks %s" % [found.checks]


func test_the_runner_passes_the_step_and_takes_the_board_screenshot() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 has no %s step" % STEP_ID
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps.append(found)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var checklist: ChecklistWiring = main.get("checklist") as ChecklistWiring
	var owners: ChecklistSession = checklist.session if checklist != null else null
	var owners_place: ChecklistBoardPlace = checklist.moving.place if checklist != null and checklist.moving != null else null
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < TreeStep.FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if int(measured.get("checklist_board_rows", 0)) < 1 or str(measured.get("checklist_board_screenshot", "")) == "" \
				or str(measured.get("checklist_board_placed_screenshot", "")) in ["", "no frame came"]:
			problem = "the step measured %s" % [measured]
		elif str(measured.get("checklist_board_switched_to", "")) != "g5" \
				or str(measured.get("checklist_board_switched_screenshot", "")) in ["", "no frame came"]:
			problem = "the step did not switch the board to G5: %s" % [measured]
		elif checklist.checklist.id != "g6" or checklist.path_shown != ChecklistWiring.default_path():
			problem = "the board was left on %s after the step" % checklist.checklist.id
		elif checklist.moving.place != owners_place or owners_place.placed:
			problem = "the owner's board placement was not put back"
		elif checklist.session != owners or checklist.is_open() or checklist.store.prefix == CHECK.SCRATCH_PREFIX:
			problem = "the owner's session was not put back, or the board was left open"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
