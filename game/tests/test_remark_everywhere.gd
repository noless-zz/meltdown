extends RefCounted

## Remarks record everywhere in the real main scene (#2830, part 1 of #2802;
## DEV-7, DEV-6, ARC-3, MP-2): the remark chord is read before the dev menu,
## the checklist, the end and escape screens and the base take the controls.
## In each place a test can open headless (the open dev menu in a mine, the
## base seated and walking, its docking scene, the destroyed and escape end
## screens, the carrier's dig and the shaft choice) holding the chord starts a
## remark, letting go keeps it with that place, and what reads the controls
## after the remark wiring sees neither click. A single click is still handed
## on as before. In each place the red dot shows while the remark records, on a
## layer the head camera draws and over every screen there, and only then (#2901).

const MARK_CHECKS: GDScript = preload("res://tests/remark_mark_checks.gd")
const FRAME: float = 1.0 / 72.0
const FOLDER: String = "user://test_remark_everywhere"
const PROFILE_PATH: String = "user://t2830_profile.json"
const FITTING_PATH: String = "user://t2830_fitting.json"
const THREE_LEVELS: String = "{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}"
const LEFT: String = "left_stick_click"
const RIGHT: String = "right_stick_click"
const CHORD: Dictionary = {"left_stick_click": true, "right_stick_click": true}


## Stands in for the checklist, which reads the controls after the dev menu and
## before the end screens and the base: keeps the buttons it was given.
class ControlsSpy:
	extends ChecklistWiring
	var seen: Array[Dictionary] = []

	func read(values: Dictionary) -> Dictionary:
		seen.append((values.get("buttons", {}) as Dictionary).duplicate())
		return values

	func saw(button: String) -> bool:
		for buttons: Dictionary in seen:
			if bool(buttons.get(button, false)):
				return true
		return false


var _now: float = 100.0


func _clock() -> float:
	return _now


static func _clear() -> void:
	for path: String in [PROFILE_PATH, FITTING_PATH]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
	if DirAccess.dir_exists_absolute(FOLDER):
		for file: String in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER.path_join(file))
		DirAccess.remove_absolute(FOLDER)


## The main scene flying level 1 of a three-level run, at comfort `preset`,
## with its remarks kept in a scratch folder on a fake microphone and clock.
func _main(preset: int = 1) -> Node:
	_clear()
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", preset)
	var level_start: LevelStart = main.get("level_start")
	var run: RunWiring = RunWiring.new(12345, ProfileStore.new(PROFILE_PATH), func() -> int: return 77, THREE_LEVELS)
	run.ship.fittings = FittingStore.new(FITTING_PATH)
	level_start.run = run
	level_start.source = run.level_source()
	(main.get("destroyed") as DestroyedWiring).escape.run = run
	main.call("restart_level")
	var remarks: RemarkWiring = main.get("remarks")
	remarks.store = RemarkStore.new(FOLDER)
	remarks.recorder = ChecklistFakeRecorder.new()
	remarks.picture = RemarkPicture.new(3)
	remarks.picture.grab = func() -> Variant:
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.6, 0.3, 0.2))
		return image
	remarks.clock = _clock
	return main


func _done(main: Node) -> void:
	main.free()
	_clear()


func _frames(main: Node, buttons: Dictionary, count: int) -> void:
	for _frame: int in count:
		var values: Dictionary = ControllerSampler.idle_values()
		values["buttons"] = buttons.duplicate()
		main.call("apply_controls", values)
		main.call("advance_frame", FRAME)
		_now += FRAME


func _spy(main: Node) -> ControlsSpy:
	var spy: ControlsSpy = ControlsSpy.new()
	main.set("checklist", spy)
	return spy


## Holds the chord for a second and lets go. Returns what went wrong, or "",
## once a remark at `place` was kept and `spy` (when given) saw no click.
func _remark(main: Node, place: String, spy: ControlsSpy = null) -> String:
	var remarks: RemarkWiring = main.get("remarks")
	var before: int = remarks.store.records.size()
	if remarks.mark == null or remarks.mark.visible:
		return "%s: the recording dot shows before a remark records" % place
	_frames(main, CHORD, 72)
	var recorded: bool = remarks.recording
	var unseen: String = MARK_CHECKS.shown_problem(main, remarks.mark)
	_frames(main, {}, 6)
	if not recorded:
		return "%s: holding both clicks did not record" % place
	if unseen != "" or remarks.mark.visible:
		return "%s: %s" % [place, unseen if unseen != "" else "the recording dot stayed after the remark"]
	if remarks.store.records.size() != before + 1:
		return "%s: %d remarks kept, not one (%s)" % [place, remarks.store.records.size() - before, remarks.error]
	if remarks.last.place != place:
		return "%s: the remark says place '%s'" % [place, remarks.last.place]
	if spy != null and (spy.saw(LEFT) or spy.saw(RIGHT)):
		return "%s: a chord click reached the controls after the remark wiring" % place
	return ""


## Loses the ship and waits for the destroyed screen.
func _lose(main: Node) -> void:
	(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
	_frames(main, {}, 360)


## Loses the ship and presses A: the hub opens.
func _to_base(main: Node) -> HubWiring:
	_lose(main)
	_frames(main, {DestroyedWiring.RESTART_BUTTON: true}, 1)
	_frames(main, {}, 1)
	return main.get("hub") as HubWiring


func test_the_open_dev_menu_in_a_mine_keeps_its_row_and_a_remark_records() -> String:
	var main: Node = _main()
	_frames(main, {}, 30)
	var menu: DevMenuWiring = main.get("dev_menu")
	_frames(main, {ControllerSampler.MENU_BUTTON: true}, 1)
	_frames(main, {}, 20)
	var problem: String = "" if menu.is_open() else "a tap did not open the menu"
	var row: int = menu.menu.model.selected if problem == "" else -1
	if problem == "":
		problem = _remark(main, DevMenuPlaces.MINE)
	if problem == "" and (not menu.is_open() or menu.menu.model.selected != row):
		problem = "the chord closed the menu or moved its row"
	_done(main)
	return problem


func test_at_the_base_seated_and_walking_a_remark_records_and_the_base_sees_no_click() -> String:
	for preset: int in [1, 2]:
		var main: Node = _main(preset)
		var hub: HubWiring = _to_base(main)
		var problem: String = "" if hub.is_open() else "losing the run did not open the base"
		if problem == "":
			AcceptanceCraftAndFitCheck.wait_opened(main, hub)
			var spy: ControlsSpy = _spy(main)
			var highlighted: String = hub.stations.highlighted_id()
			problem = _remark(main, DevMenuPlaces.BASE, spy)
			if problem == "" and (not hub.is_open() or hub.stations.highlighted_id() != highlighted
					or hub.stations.in_use != "" or hub.launching.is_launching()):
				problem = "the chord changed the base: open %s, station %s" % [hub.is_open(), hub.stations.highlighted_id()]
		_done(main)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func test_in_the_docking_scene_a_remark_records() -> String:
	var main: Node = _main(2)
	var hub: HubWiring = _to_base(main)
	var problem: String = "" if hub.is_open() and hub.launching.docking() else "the base opened without its docking scene"
	if problem == "":
		problem = _remark(main, DevMenuPlaces.BASE, _spy(main))
	_done(main)
	return problem


func test_on_the_end_screen_a_remark_records() -> String:
	var main: Node = _main()
	_lose(main)
	var destroyed: DestroyedWiring = main.get("destroyed")
	var problem: String = "" if destroyed.sequence.line_shown() else "the destroyed screen never showed"
	if problem == "":
		problem = _remark(main, DevMenuPlaces.END, _spy(main))
	if problem == "" and (main.get("hub") as HubWiring).is_open():
		problem = "the chord pressed on past the end screen"
	_done(main)
	return problem


## The escape's end screen runs on its own sequence (`destroyed.escape`), so it
## is held apart from the destroyed one above. Level 1 of three is escaped:
## a press there would open the dig and the shaft choice, so the chord must not.
func test_on_the_escape_end_screen_a_remark_records_and_the_screen_stays() -> String:
	var main: Node = _main()
	_frames(main, {}, 10)
	var session: LocalSession = main.get("session")
	session.sim.reactor.destroyed = true
	session.sim.reactor.meltdown_ticks_left = 60 * ReactorState.TICKS_PER_SECOND
	session.sim.ships[0].escaped = true
	var escape: EscapeEndWiring = (main.get("destroyed") as DestroyedWiring).escape
	for _wait: int in 360:
		if escape.sequence.line_shown():
			break
		_frames(main, {}, 1)
	var problem: String = "" if escape.sequence.line_shown() else "the escape screen never showed"
	if problem == "" and escape.choice.is_open():
		problem = "test is wrong: the shaft choice opened before the chord"
	if problem == "":
		problem = _remark(main, DevMenuPlaces.END, _spy(main))
	if problem == "" and (escape.choice.is_open() or (main.get("hub") as HubWiring).is_open()
			or not escape.sequence.line_shown()):
		problem = "the chord moved on from the escape screen: choice %s" % escape.choice.is_open()
	_done(main)
	return problem


func test_during_the_dig_and_on_the_shaft_choice_a_remark_records() -> String:
	for dig: bool in [true, false]:
		var main: Node = _main()
		_frames(main, {}, 10)
		var choice: ShaftChoiceWiring = (main.get("destroyed") as DestroyedWiring).escape.choice
		if not dig:
			choice.dig = null  # The panel alone, as test_keyboard_confirm_key.gd drives it.
		var problem: String = "" if choice.open((main.get("level_start") as LevelStart).run, {}) else "the shaft choice did not open"
		if problem == "" and dig == choice.choosing():
			problem = "the dig showing is %s" % (not choice.choosing())
		if problem == "":
			var spy: ControlsSpy = _spy(main)
			var highlight: int = choice.model.highlight
			problem = _remark(main, DevMenuPlaces.SHAFT, spy)
			if problem == "" and (not choice.is_open() or choice.model.highlight != highlight):
				problem = "the chord closed the choice or moved its highlight"
		_done(main)
		if problem != "":
			return "%s: %s" % ["the dig" if dig else "the shaft choice", problem]
	return ""


func test_a_single_click_is_still_handed_on_and_records_nothing() -> String:
	var main: Node = _main()
	var hub: HubWiring = _to_base(main)
	AcceptanceCraftAndFitCheck.wait_opened(main, hub)
	var spy: ControlsSpy = _spy(main)
	var highlighted: String = hub.stations.highlighted_id()
	_frames(main, {LEFT: true}, 3)  # A short click: handed on as it is let go.
	_frames(main, {}, 3)
	var short: bool = spy.saw(LEFT)
	spy.seen.clear()
	_frames(main, {RIGHT: true}, 40)  # A long press: handed on once the chord's window ran out.
	_frames(main, {}, 3)
	var long: bool = spy.saw(RIGHT)
	var remarks: RemarkWiring = main.get("remarks")
	var problem: String = ""
	if not short or not long:
		problem = "a single click did not reach the base: short %s, long %s" % [short, long]
	elif remarks.store.records.size() != 0 or remarks.recording:
		problem = "a single click made a remark"
	elif not hub.is_open() or hub.stations.highlighted_id() != highlighted:
		problem = "a single click changed the base"
	_done(main)
	return problem


func test_remarks_in_the_scene_change_nothing_in_the_simulation() -> String:
	var hashes: Array[int] = []
	for with_remarks: bool in [false, true]:
		var main: Node = _main()
		for frame: int in 360:
			var held: bool = with_remarks and frame % 120 >= 30 and frame % 120 < 110
			_frames(main, CHORD if held else {}, 1)
		var session: LocalSession = main.get("session")
		var kept: int = (main.get("remarks") as RemarkWiring).store.records.size()
		hashes.append(session.sim.state_hash())
		_done(main)
		if with_remarks and kept != 3:
			return "test is wrong: %d remarks were made, not 3" % kept
	return "" if hashes[0] == hashes[1] else "hash %d with remarks, %d without" % [hashes[1], hashes[0]]
