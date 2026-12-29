extends RefCounted

## The m6 `menu_skin` step (#1726, SKN-4, decision record 0005): run through the
## acceptance runner on the real scene, the fixture pack is chosen from the menu and
## `default` again, the picture's words stood before it was taken (#3232), and the pack,
## the choice file and the open menu are gone afterwards.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/menu_skin_check.gd")
const FRAME_LIMIT: int = 20000


func test_the_runner_passes_the_step_and_puts_the_skin_back() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	suite.steps = suite.steps.filter(func(found: AcceptanceStep) -> bool: return found.id == CHECK.CHECK)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var words: PictureWordsStood = PictureWordsStood.new(runner)
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var entry: DevMenuSkin = menu.entry_for(DevMenuSpec.KIND_SKIN) as DevMenuSkin
	var store: SkinChoice = entry.store
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		words.frame_ended()
		frames += 1
	var problem: String = words.problem(1)
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS or runner.reports[0].steps.is_empty():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif Skins.active_id() != Skins.DEFAULT_ID or entry.store != store or menu.is_open():
		problem = "the step left %s in use, the scratch choice %s and the menu open %s" % [Skins.active_id(),
			entry.store != store, menu.is_open()]
	elif FileAccess.file_exists(CHECK.CHOICE_FILE) \
			or DirAccess.dir_exists_absolute(SkinRoots.storage.path_join(CHECK.SkinFromStorage.PACK_ID)):
		problem = "the step left its pack or its choice file behind"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	runner.main.free()
	runner.free()
	return problem
