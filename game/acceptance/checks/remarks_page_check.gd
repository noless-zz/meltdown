extends RefCounted

## The `remarks_page` acceptance check (#2831, part 2 of #2802, DEV-7, DEV-6,
## ARC-3), lane-b's. In `suites/m6/base.json`:
##
##     {"id": "remarks_page", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "remarks_page"]}
##
## The home base is opened on the flown run (`AcceptanceDrawnBase.open`,
## scratch profile and fitting) and two remarks are made there by the scripted
## hold (`RemarkWiring.hold_for`), each kept before the next starts, into a
## folder of the step's own so the owner's remarks are never touched. The remark
## wiring's clock steps one 72 Hz frame per frame waited, so the holds take frames,
## not wall time, and the one-scene base run's frame budget is not burnt waiting. Then,
## through the scene's own `apply_controls` and `advance_frame`, a tap of the
## menu button opens the dev menu, the stick walks to Remarks and A opens the
## page, which must list both. The aiming hand, scripted, then points at the
## older remark and back at the newest (#2871), and A shows the newest, on its
## Delete row; pointed at Back and then at Delete, A twice deletes it. The list must then hold the older remark only,
## and `remarks.json` and the folder must agree: every listed file there, no
## clip or picture the list does not name. Headless, remarks keep no picture;
## the step still judges the list and the folder (decision record 0005).

const CHECK: String = "remarks_page"
const REMARK_CHECK: GDScript = preload("res://acceptance/checks/remark_check.gd")
const BASE_CHECK: GDScript = preload("res://acceptance/checks/checklist_at_base_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_remarks_page_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_remarks_page_fitting.json"
## The step's own remarks folder, emptied as the step starts.
const FOLDER: String = "user://acceptance/remarks_page"
const REMARKS: int = 2
const MADE_KEY: String = "remarks_page_made"
const CLOCK_KEY: String = "remarks_page_clock"
## The steady seconds each waited frame adds to the remark wiring's clock, as at 72 Hz.
const FRAME_SECONDS: float = 1.0 / 72.0
const CONFIRM_BUTTON: String = "right_button_lower"
## Where the scripted hand points from, in the menu's space: below its middle, on the pilot's side.
const HAND_FROM_MENU: Vector3 = Vector3(0.15, -0.3, 0.7)
const DOWN_STICK: Vector2 = Vector2(0.0, -1.0)


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	if base.problem != "":
		return
	var remarks: RemarkWiring = runner.main.get("remarks") as RemarkWiring
	if remarks == null or remarks.store == null:
		frames.results[MADE_KEY] = "the scene has no remark wiring"
		return
	var kept: RemarkStore = remarks.store
	var kept_clock: Callable = remarks.clock
	empty_folder()
	remarks.store = RemarkStore.new(FOLDER)
	# The hold is timed by frames, not wall time: headless, a frame waiting here costs next to
	# nothing, and a 1.5 s wait burnt the one-scene base run's frame budget (test_base_steps_own_state).
	var now: Array[float] = [float(kept_clock.call())]
	remarks.clock = func() -> float: return now[0]
	frames.results[CLOCK_KEY] = now
	frames.on_end(func() -> void:
		remarks.store = kept
		remarks.clock = kept_clock)
	_make(frames, runner.main, remarks, 0)


## Makes remark `index`, then the next once it is kept, up to `REMARKS`.
static func _make(frames: AcceptanceFrameHook, main: Node, remarks: RemarkWiring, index: int) -> void:
	if index >= REMARKS:
		frames.results[MADE_KEY] = remarks.store.records.size()
		return
	var before: RemarkRecord = remarks.last
	remarks.hold_for(REMARK_CHECK.HOLD_SECONDS)
	_wait(frames, main, remarks, before, index, Time.get_ticks_msec() + REMARK_CHECK.MAX_WAIT_MSEC)


static func _wait(frames: AcceptanceFrameHook, main: Node, remarks: RemarkWiring, before: RemarkRecord, index: int,
		deadline_msec: int) -> void:
	frames.next_drawn_frame(func(_drawn: bool, _at: int) -> void:
		var now: Array[float] = frames.results[CLOCK_KEY]
		now[0] += FRAME_SECONDS
		var dev_menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
		remarks.update(main.get("session") as LocalSession, RemarkWiring.level_text(main.get("level_start") as LevelStart),
				dev_menu.where.place() if dev_menu != null else "")
		if remarks.last != before:
			_make(frames, main, remarks, index + 1)
		elif Time.get_ticks_msec() >= deadline_msec:
			frames.results[MADE_KEY] = "remark %d was not kept in %d ms" % [index + 1, REMARK_CHECK.MAX_WAIT_MSEC]
		else:
			_wait(frames, main, remarks, before, index, deadline_msec))


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook()
	if not runner.flown() or hook == null or not hook.results.has(CHECK):
		return [AcceptanceReport.RESULT_FAIL, "the check's frame work did not run"]
	var opened: AcceptanceDrawnBase = hook.results[CHECK]
	if opened.problem != "":
		return [AcceptanceReport.RESULT_FAIL, opened.problem]
	var made: Variant = hook.results.get(MADE_KEY, "the remarks were never made")
	if not made is int or int(made) != REMARKS:
		return [AcceptanceReport.RESULT_FAIL, "made %s remarks, not %d" % [made, REMARKS]]
	var main: Node = runner.main
	var remarks: RemarkWiring = main.get("remarks") as RemarkWiring
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var store: RemarkStore = remarks.store
	var oldest: String = store.records[0].time
	BASE_CHECK.dismiss_break_prompt(main)
	var verdict: Array = _delete_newest(main, menu, measurements)
	if menu.is_open():
		_frame(main, {"buttons": {ControllerSampler.MENU_BUTTON: true}})
		_frame(main, {})
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict
	var times: Array[String] = []
	for record: RemarkRecord in store.records:
		times.append(record.time)
	measurements["remarks_left"] = times
	if times != [oldest]:
		return [AcceptanceReport.RESULT_FAIL, "after deleting the newest the list holds %s, want [%s]" % [times, oldest]]
	var problem: String = disagreement(FOLDER)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "two remarks at the base, the page listed both, pointing chose the newest and its Delete, Delete twice removed the newest; the list (%s) and the folder (%s) agree" %
		[", ".join(times), ", ".join(RemarkStore.new(FOLDER).files_in_folder())]]


## Opens the menu and the page with the controls, and deletes the newest remark.
static func _delete_newest(main: Node, menu: DevMenuWiring, measurements: Dictionary) -> Array:
	_frame(main, {"buttons": {ControllerSampler.MENU_BUTTON: true}})
	_frame(main, {})
	if menu == null or not menu.is_open():
		return [AcceptanceReport.RESULT_FAIL, "a tap at the base did not open the dev menu"]
	for press: int in 32:  # The entry is on the top list: down until it is highlighted.
		if menu.menu.model.kind() == DevMenuSpec.KIND_REMARKS:
			break
		_frame(main, {"right_stick": DOWN_STICK})
		_frame(main, {})
	_press(main)
	var page: DevMenuRemarksPage = menu.menu.remarks
	if not page.visible:
		return [AcceptanceReport.RESULT_FAIL, "the menu's Remarks entry did not open the page"]
	measurements["remarks_page"] = page.texts()
	if page.model.count() != REMARKS:
		return [AcceptanceReport.RESULT_FAIL, "the page lists %d remarks: %s" % [page.model.count(), page.texts()]]
	var problem: String = _point_at(main, menu.menu, 1, 0)
	if problem == "":
		problem = _point_at(main, menu.menu, 0, REMARKS - 1)
	if problem != "":
		return _let_go(menu.menu, problem)
	_press(main)  # The newest, at the top, by pointing.
	AimHand.clear_scripted(menu.menu.get_parent())
	if page.model.showing != REMARKS - 1:
		return [AcceptanceReport.RESULT_FAIL, "A on the top row showed remark %d" % page.model.showing]
	measurements["remarks_shown"] = page.texts()
	if page.model.row() != DevMenuRemarksModel.ROW_DELETE:
		return [AcceptanceReport.RESULT_FAIL, "the remark shown does not open on Delete: %s" % page.texts()]
	problem = _point_at(main, menu.menu, 1, DevMenuRemarksModel.ROW_BACK)
	if problem == "":
		problem = _point_at(main, menu.menu, 0, DevMenuRemarksModel.ROW_DELETE)
	if problem != "":
		return _let_go(menu.menu, problem)
	_press(main)
	if page.model.count() != REMARKS:
		return _let_go(menu.menu, "the first press on Delete deleted")
	_press(main)
	AimHand.clear_scripted(menu.menu.get_parent())
	measurements["remarks_after"] = page.texts()
	if page.model.error != "":
		return [AcceptanceReport.RESULT_FAIL, "the delete failed: %s" % page.model.error]
	return [AcceptanceReport.RESULT_PASS, ""]


## Points the aiming hand at the page's shown row `line` for a frame, on the headset
## too; what is wrong when `row` is not highlighted then, or "".
static func _point_at(main: Node, menu: DevMenu, line: int, row: int) -> String:
	var rig: Node = menu.get_parent()
	var page: DevMenuRemarksPage = menu.remarks
	if line >= page.row_heights().size():
		return "the page has no row on line %d: %s" % [line, page.texts()]
	var target: Vector3 = menu.transform * Vector3(DevMenuRemarksPage.TEXT_X_M, page.row_heights()[line], 0.0)
	var from: Vector3 = menu.transform * HAND_FROM_MENU
	AimHand.script_pose(rig, AimHand.hand_on(rig), Transform3D(Basis.looking_at(target - from), from), true)
	_frame(main, {})
	return "" if page.model.row() == row else "pointing at line %d highlighted row %d, not %d: %s" % [
		line, page.model.row(), row, page.texts()]


## Fails with `why`, the scripted hand dropped so the controllers aim again.
static func _let_go(menu: DevMenu, why: String) -> Array:
	AimHand.clear_scripted(menu.get_parent())
	return [AcceptanceReport.RESULT_FAIL, why]


## What is wrong between `folder`'s saved list and its files, or "".
static func disagreement(folder: String) -> String:
	var saved: RemarkStore = RemarkStore.new(folder)
	if saved.load_list() != "":
		return "the saved list is not readable: %s" % saved.error
	var named: PackedStringArray = PackedStringArray()
	for record: RemarkRecord in saved.records:
		for file: String in [record.clip, record.picture]:
			if file != "" and not FileAccess.file_exists(folder.path_join(file)):
				return "the list names %s, which is not in the folder" % file
			named.append(file)
	for file: String in saved.files_in_folder():
		if not named.has(file):
			return "%s is in the folder but not on the list" % file
	return ""


static func empty_folder() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		for file: String in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER.path_join(file))


static func _press(main: Node) -> void:
	_frame(main, {"buttons": {CONFIRM_BUTTON: true}})
	_frame(main, {})


static func _frame(main: Node, changes: Dictionary) -> void:
	BASE_CHECK._frame(main, changes)
