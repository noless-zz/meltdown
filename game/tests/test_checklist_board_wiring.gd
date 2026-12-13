extends RefCounted

## The checklist board in the wiring (#2228, DEV-6, ARC-3, ARC-4, CMF-8): the
## aiming hand pointed at a button and a confirm does what the page's choice of
## the same name does to the session (pass, fail, TBD, record and hear note,
## pin, close), next and back mark nothing, the board's sizes come from its
## data file, its pick finds the button under the aim, and it moves no view.

const Wiring := preload("res://tests/test_checklist_wiring.gd")
const Notes := preload("res://tests/test_checklist_note_wiring.gd")
const Menu := preload("res://tests/test_dev_menu_wiring.gd")
const HOLD: Dictionary = {"right_button_lower": true}


## A wired checklist hung under a rig whose aim the test scripts, `fake` its microphone.
static func wired(fake: ChecklistFakeRecorder) -> Array:
	var probe: ChecklistStore = ChecklistStore.new()
	probe.prefix = Wiring.SCRATCH
	Notes._clear(probe)
	var menu: DevMenuWiring = Menu.wired("seed:5", [])
	var checklist: ChecklistWiring = ChecklistWiring.new()
	checklist.store.prefix = Wiring.SCRATCH
	DirAccess.remove_absolute(checklist.store.path_for("t1"))
	checklist.apply_choice = func(_choice: String) -> void: pass
	checklist.notes.recorder = fake
	var path: String = Menu.scratch("checklist_board_t1.json")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(ChecklistFixtures.TEXT)
	file.close()
	var rig: Node3D = Node3D.new()
	checklist.attach(rig, menu, null, LevelStart.new(), Callable(), "abc123", path)
	checklist.open()
	checklist.read(Menu.pad_values())  # The opening press let go.
	return [menu, checklist, rig]


static func done(trio: Array) -> void:
	Menu.done(trio[0])
	(trio[2] as Node3D).free()


## Scripts the aiming hand on `checklist`'s rig at the centre of button `name`.
static func aim_at(checklist: ChecklistWiring, name: String) -> void:
	var board: ChecklistBoard = checklist.page.board
	var index: int = board.button_names.find(name)
	var centre: Vector2 = board.spec.button_centre(index, board.button_names.size())
	var target: Vector3 = checklist.page.transform * board.transform * Vector3(centre.x, centre.y, 0.0)
	var from: Vector3 = Vector3(0.05, -0.2, 0.1)
	AimHand.script_pose(checklist.page.get_parent(), AimHand.RIGHT, Transform3D.IDENTITY.translated(from).looking_at(target))


## Points at `name` for a frame, then presses confirm and lets go.
static func press_on(checklist: ChecklistWiring, name: String) -> void:
	aim_at(checklist, name)
	checklist.read(Menu.pad_values())
	checklist.read(Menu.pad_values(HOLD))
	checklist.read(Menu.pad_values())


func test_the_pick_finds_each_button_under_the_aim() -> String:
	var trio: Array = wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	var problem: String = ""
	for name: String in checklist.page.board.button_names:
		aim_at(checklist, name)
		var held: Dictionary = AimHand.pose_on(checklist.page.get_parent())
		var found: String = checklist.page.button_at(held["aim"])
		if found != name:
			problem = "aimed at %s, picked \"%s\"" % [name, found]
			break
	if problem == "":
		var away: Transform3D = Transform3D.IDENTITY.looking_at(Vector3(0.0, 0.0, 5.0))  # Behind the head.
		if checklist.page.button_at(away) != "":
			problem = "aiming away picked %s" % checklist.page.button_at(away)
	done(trio)
	return problem


func test_pointed_marks_change_the_session_as_the_page_choices_do() -> String:
	var problem: String = ""
	for mark: String in ChecklistSession.MARKS:
		var pointed: Array = wired(ChecklistFakeRecorder.new())
		var stepped: Array = wired(ChecklistFakeRecorder.new())
		var by_aim: ChecklistWiring = pointed[1]
		var by_stick: ChecklistWiring = stepped[1]
		press_on(by_aim, mark)
		by_stick.model.choice = by_stick.model.choices().find(mark)
		Wiring.confirm(by_stick)
		var aimed_marks: Array = [by_aim.session.mark_of(0), by_aim.session.counts(), by_aim.model.step]
		var stick_marks: Array = [by_stick.session.mark_of(0), by_stick.session.counts(), by_stick.model.step]
		if aimed_marks != stick_marks or aimed_marks[0] != mark:
			problem = "%s: pointed %s, stick %s" % [mark, aimed_marks, stick_marks]
		elif not FileAccess.get_file_as_string(by_aim.store.path_for("t1")).contains("\"%s\"" % mark):
			problem = "%s by pointing was not saved" % mark
		done(pointed)
		done(stepped)
		if problem != "":
			break
	return problem


func test_next_and_back_by_pointing_mark_nothing() -> String:
	var trio: Array = wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	press_on(checklist, ChecklistPageModel.NEXT)
	press_on(checklist, ChecklistPageModel.NEXT)
	var forward: int = checklist.model.step
	press_on(checklist, ChecklistPageModel.BACK)
	var problem: String = ""
	if forward != 2 or checklist.model.step != 1 or not checklist.session.marks.is_empty():
		problem = "next twice reached %d, back %d, marks %s" % [forward, checklist.model.step, checklist.session.marks]
	elif FileAccess.file_exists(checklist.store.path_for("t1")):
		problem = "moving saved a results file"
	done(trio)
	return problem


func test_record_and_hear_note_by_pointing_use_the_recorder() -> String:
	var fake: ChecklistFakeRecorder = ChecklistFakeRecorder.new()
	var trio: Array = wired(fake)
	var checklist: ChecklistWiring = trio[1]
	aim_at(checklist, ChecklistPageModel.NOTE)
	checklist.read(Menu.pad_values())
	checklist.read(Menu.pad_values(HOLD))
	var recording: bool = fake.recording and checklist.page.text().contains("Recording")
	fake.elapsed = 2.0
	checklist.read(Menu.pad_values(HOLD))
	checklist.read(Menu.pad_values())
	var problem: String = ""
	if not recording or checklist.session.note_of(0) == "":
		problem = "held on record note: recording %s, note \"%s\"" % [recording, checklist.session.note_of(0)]
	else:
		press_on(checklist, ChecklistPageModel.PLAY)
		if fake.played.size() != 1:
			problem = "hear note played %s" % [fake.played]
	done(trio)
	return problem


func test_pin_and_close_by_pointing() -> String:
	var trio: Array = wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	press_on(checklist, ChecklistPageModel.PIN)
	var pinned: bool = checklist.is_pinned()
	checklist.open()
	checklist.read(Menu.pad_values())
	press_on(checklist, ChecklistPageModel.CLOSE)
	var problem: String = ""
	if not pinned or checklist.page.visible:
		problem = "pin left pinned %s; close left the page shown %s" % [pinned, checklist.page.visible]
	done(trio)
	return problem


func test_the_board_reads_its_sizes_from_data_and_moves_no_view() -> String:
	var trio: Array = wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	var board: ChecklistBoard = checklist.page.board
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ChecklistBoardSpec.DEFAULT_FILE))
	var problem: String = ""
	if board.spec.error != "" or not data is Dictionary:
		problem = "the board file was refused: %s" % board.spec.error
	elif not is_equal_approx(checklist.page.transform.origin.length(), float(data["distance_m"])):
		problem = "the board stands %.3f m away, the file says %s" % [checklist.page.transform.origin.length(), data["distance_m"]]
	elif board.text_label.font_size != int(data["text_font"]) or not is_equal_approx(board.text_label.pixel_size, float(data["pixel_size"])):
		problem = "the words are %d px at %s" % [board.text_label.font_size, board.text_label.pixel_size]
	elif (trio[2] as Node3D).transform != Transform3D.IDENTITY:
		problem = "the rig moved"
	elif not board.visible or board.button_names.size() != checklist.board.buttons().size():
		problem = "the board shows %s" % [board.button_names]
	done(trio)
	return problem


func test_a_refused_board_file_names_its_field_and_keeps_the_defaults() -> String:
	var path: String = Menu.scratch("checklist_board_bad.json")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"distance_m": 0}')
	file.close()
	var spec: ChecklistBoardSpec = ChecklistBoardSpec.load_file(path)
	if not spec.error.contains("distance_m") and not spec.error.contains("missing"):
		return "error \"%s\"" % spec.error
	return "" if is_equal_approx(spec.distance_m, float(ChecklistBoardSpec.FALLBACK["distance_m"])) else "kept %s" % spec.distance_m


func test_long_row_words_are_cut_to_the_row() -> String:
	var cut: String = ChecklistBoard.clipped("Fly through the whole mine and back", 10.0)
	return "" if cut.length() <= 10 and cut.ends_with("…") else "cut to \"%s\"" % cut
