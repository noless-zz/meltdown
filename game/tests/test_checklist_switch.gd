extends RefCounted

## The board's switch between gates' checklists (#2389, DEV-6): the build
## opens on G6 as before, the switch button names the next checklist and
## shows it on its step to do next, and each keeps its own saved marks.

const Board := preload("res://tests/test_checklist_board_wiring.gd")
const Wiring := preload("res://tests/test_checklist_wiring.gd")
const Menu := preload("res://tests/test_dev_menu_wiring.gd")


func test_the_next_path_goes_round_and_needs_another_file() -> String:
	var two: Array[String] = ["res://x/g5.json", "res://x/g6.json"]
	var one: Array[String] = ["res://x/g6.json"]
	if ChecklistSwitch.next_path(two, "res://x/g6.json") != "res://x/g5.json" \
			or ChecklistSwitch.next_path(two, "res://x/g5.json") != "res://x/g6.json":
		return "the switch did not go G6 to G5 and back"
	if ChecklistSwitch.next_path(one, "res://x/g6.json") != "":
		return "a lone checklist offered a switch"
	if ChecklistSwitch.short_name("res://data/checklists/g5.json") != "G5" or ChecklistSwitch.short_name("") != "":
		return "short names: %s" % ChecklistSwitch.short_name("res://data/checklists/g5.json")
	return ""


func test_the_shipped_build_opens_on_g6_and_switches_to_g5() -> String:
	var files: Array[String] = Checklist.files()
	var shown: String = ChecklistWiring.default_path()
	if shown.get_file() != "g6.json":
		return "the board opens on %s, not G6" % shown
	if ChecklistSwitch.short_name(ChecklistSwitch.next_path(files, shown)) != "G5":
		return "G6's switch goes to %s" % ChecklistSwitch.next_path(files, shown)
	return ""


func test_the_switch_button_sits_before_the_pin_only_while_there_is_another() -> String:
	var session: ChecklistSession = ChecklistSession.new(ChecklistFixtures.checklist())
	var board: ChecklistBoardModel = ChecklistBoardModel.new(ChecklistPageModel.new(session))
	if board.buttons().has(ChecklistBoardModel.SWITCH):
		return "a switch with nothing to switch to"
	board.switch_to = "G5"
	var listed: Array[String] = board.buttons()
	if listed.find(ChecklistBoardModel.SWITCH) != listed.size() - 2 or listed[-1] != ChecklistBoardModel.STAY:
		return "buttons: %s" % [listed]
	if board.button_text(ChecklistBoardModel.SWITCH) != "Switch to G5":
		return "its words: %s" % board.button_text(ChecklistBoardModel.SWITCH)
	if listed.size() > ChecklistBoard.MAX_BUTTONS:
		return "%d buttons, the board draws %d" % [listed.size(), ChecklistBoard.MAX_BUTTONS]
	return ""


func test_pressing_switch_shows_the_other_checklist_and_keeps_each_ones_marks() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var other: String = Menu.scratch("checklist_board_t0.json")
	var file: FileAccess = FileAccess.open(other, FileAccess.WRITE)
	file.store_string(ChecklistFixtures.TEXT.replace('"id": "t1"', '"id": "t0"'))
	file.close()
	var probe: ChecklistStore = ChecklistStore.new()
	probe.prefix = Wiring.SCRATCH
	DirAccess.remove_absolute(probe.path_for("t0"))
	var trio: Array = Board.wired(fake)
	var checklist: ChecklistWiring = trio[1]
	var problem: String = ""
	checklist.paths.push_front(other)
	checklist.read(Menu.pad_values())  # The board draws the switch.
	Board.press_on(checklist, ChecklistPageModel.PASS)  # t1's first step.
	if not checklist.page.board.button_names.has(ChecklistBoardModel.SWITCH):
		problem = "the board drew no switch: %s" % [checklist.page.board.button_names]
	else:
		Board.press_on(checklist, ChecklistBoardModel.SWITCH)
		if checklist.checklist.id != "t0" or checklist.session.state_of(0) != ChecklistSession.OPEN:
			problem = "after the switch: %s, first step %s" % [checklist.checklist.id, checklist.session.state_of(0)]
		else:
			Board.press_on(checklist, ChecklistBoardModel.SWITCH)
			if checklist.checklist.id != "t1" or checklist.session.state_of(0) != ChecklistSession.PASS:
				problem = "back on t1 its mark was lost: %s %s" % [checklist.checklist.id, checklist.session.state_of(0)]
			elif checklist.model.step != checklist.session.current:
				problem = "t1 did not open on its step to do next"
	Board.done(trio)
	DirAccess.remove_absolute(probe.path_for("t0"))
	return problem
