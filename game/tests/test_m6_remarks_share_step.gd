extends RefCounted

## The m6 `remarks_share` step (#2904, part 4 of #2888, DEV-7, DEV-6, decision
## record 0005): remarks made at the home base, the Remarks page opened with the
## controls and the WhatsApp row pressed, with a stand-in for Android's calls, so
## no other app opens; the package handed over holds the list and its files.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const SEND_CHECK: GDScript = preload("res://acceptance/checks/remarks_send_check.gd")
const PAGE_CHECK: GDScript = preload("res://acceptance/checks/remarks_page_check.gd")
const STEP: String = "remarks_share"
const WALL_LIMIT_MSEC: int = 120000


func test_the_check_is_registered_and_the_step_is_in_the_base_part() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	if not AcceptanceCheckFiles.judges().has(STEP) or not AcceptanceCheckFiles.frame_work().has(STEP):
		return "no check file judges %s with frame work: %s" % [STEP, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % STEP):
		return "%s has no step %s" % [PART_PATH, STEP]
	for step: AcceptanceStep in suite.steps:
		if step.id == STEP:
			return "" if step.run_seed == 12345 and step.checks.has(STEP) else "the step checks %s" % [step.checks]
	return "the suite has no step %s" % STEP


func test_the_runner_passes_the_step_and_opens_no_other_app() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		var said: Variant = runner.reports[0].steps[0] if not runner.reports.is_empty() and not runner.reports[0].steps.is_empty() else {}
		problem = "exit %d: %s" % [runner.exit_code, said]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var menu: DevMenuWiring = runner.main.get("dev_menu") as DevMenuWiring
		var remarks: RemarkWiring = runner.main.get("remarks") as RemarkWiring
		var page: DevMenuRemarksPage = menu.menu.remarks
		if int(measured.get("remarks_share_bytes", 0)) <= 0:
			problem = "the step measured no package: %s" % [measured]
		elif menu.is_open() or page.visible:
			problem = "the step left the menu or the page open"
		elif page.model.share.share.android is AcceptanceShareStandIn:
			problem = "the stand-in was left where Android's calls are"
		elif page.send.package.folder == SEND_CHECK.PACKAGES or DirAccess.dir_exists_absolute(SEND_CHECK.PACKAGES):
			problem = "the step's package folder was left in use or on disk"
		elif remarks.store.folder == PAGE_CHECK.FOLDER:
			problem = "the scene's remarks folder was not put back"
	_done(runner)
	return problem


func _run() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var deadline: int = Time.get_ticks_msec() + WALL_LIMIT_MSEC
	while not runner.finished and Time.get_ticks_msec() < deadline:
		runner.process_frame()
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	PAGE_CHECK.empty_folder()
	DirAccess.remove_absolute(PAGE_CHECK.FOLDER.path_join(RemarkStore.LIST_FILE))
	SEND_CHECK.empty_packages()
	if runner.main != null:
		runner.main.free()
	runner.free()
