extends RefCounted

## The `checklist_board` check (#2228, DEV-6, DEV-7, ARC-3, CMF-8, decision
## record 0005), lane-a's file under `acceptance/checks/`. In
## `suites/m6/checklist.json`:
##
##     {"id": "checklist_board", "checks": ["no_script_errors", "checklist_board"]}
##
## In a development build its frame work opens the scene's checklist board on
## a fresh session saved under a scratch name (so the owner's own marks are
## untouched), waits for a drawn frame and saves a named screenshot of it
## (`<step>_board.png`), then closes it again when the step ends. The judge
## fails unless the board was shown with the part's steps as rows, the step's
## words and every button the board offers, and the rig did not move (CMF-8).
## Where no frame is drawn (the headless display) the screenshot is listed as
## skipped and the rest is still judged. In a release build there must be no board.

const CHECK: String = "checklist_board"
const SHOT_NAME: String = "board"
const SCRATCH_PREFIX: String = "user://acceptance_checklist_board_"
const KEY_VIEW: String = "view"
const KEY_SHOWN: String = "shown"
const KEY_SHOT: String = "shot"
const KEY_RIG_MOVED: String = "rig_moved"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## Opens the board on a scratch session and asks for a drawn frame of it.
static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var watch: Dictionary = {}
	frames.results[CHECK] = watch
	var checklist: ChecklistWiring = runner.main.get("checklist") as ChecklistWiring if runner.main != null else null
	if checklist == null or checklist.page == null or checklist.checklist == null:
		return
	var rig: Node3D = checklist.page.get_parent() as Node3D
	var rig_before: Transform3D = rig.transform if rig != null else Transform3D.IDENTITY
	var kept: Array = [checklist.session, checklist.model, checklist.store.prefix]
	checklist.session = ChecklistSession.new(checklist.checklist)
	checklist.model = ChecklistPageModel.new(checklist.session)
	checklist.store.prefix = SCRATCH_PREFIX
	checklist.open()
	frames.on_end(func() -> void:
		checklist.close()
		checklist.read(ControllerSampler.idle_values())  # Lets go of the page's pause.
		checklist.session = kept[0]
		checklist.model = kept[1]
		checklist.store.prefix = kept[2])
	frames.next_drawn_frame(func(drawn: bool, _usec: int) -> void:
		watch[KEY_SHOWN] = checklist.is_open() and checklist.page.board.visible
		watch[KEY_VIEW] = checklist.page.board.shown_view()
		watch[KEY_RIG_MOVED] = rig != null and rig.transform != rig_before
		watch[KEY_SHOT] = runner.screenshots.take_named(SHOT_NAME, drawn))


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var main: Node = runner.main if runner != null else null
	if main == null:
		return [AcceptanceReport.RESULT_SKIPPED, "no scene"]
	var checklist: ChecklistWiring = main.get("checklist") as ChecklistWiring
	if checklist == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no checklist wiring"]
	if not checklist.available:
		return [AcceptanceReport.RESULT_PASS if checklist.page == null else AcceptanceReport.RESULT_FAIL,
			"release build: %s" % ("no checklist board" if checklist.page == null else "a checklist board exists")]
	var hook: AcceptanceFrameHook = runner.frame_hook()
	var watch: Dictionary = hook.results.get(CHECK, {}) if hook != null else {}
	if watch.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the board was never opened: no checklist attached"]
	var shot: Dictionary = watch.get(KEY_SHOT, {})
	measurements["checklist_board_screenshot"] = shot.get("path", shot.get("skipped", "no frame came"))
	return judge(checklist.checklist, watch, measurements)


## [result, why] for the board `watch` saw on its drawn frame of `checklist`'s first step.
static func judge(checklist: Checklist, watch: Dictionary, measurements: Dictionary) -> Array:
	if not bool(watch.get(KEY_SHOWN, false)):
		return [AcceptanceReport.RESULT_FAIL, "the board was not showing on its drawn frame"]
	if bool(watch.get(KEY_RIG_MOVED, false)):
		return [AcceptanceReport.RESULT_FAIL, "opening the board moved the rig (CMF-8)"]
	var view: Dictionary = watch.get(KEY_VIEW, {})
	var rows: Array = view.get("rows", [])
	var buttons: Array = view.get("buttons", [])
	var part_steps: int = 0
	for item: ChecklistStep in checklist.steps:
		part_steps += 1 if item.part == checklist.steps[0].part else 0
	var names: Array[String] = []
	for button: Variant in buttons:
		names.append(str((button as Dictionary).get("name", "")))
	measurements["checklist_board_rows"] = rows.size()
	measurements["checklist_board_buttons"] = names
	if rows.is_empty() or rows.size() > part_steps or str((rows[0] as Dictionary).get("id", "")) != checklist.steps[0].id:
		return [AcceptanceReport.RESULT_FAIL, "%d rows from %s, want up to %d of the first part's steps" % [rows.size(),
			rows.slice(0, 1), part_steps]]
	for name: String in ChecklistBoardModel.BUTTONS:
		if not names.has(name):
			return [AcceptanceReport.RESULT_FAIL, "no %s button among %s" % [name, names]]
	if not str(view.get("text", "")).contains(checklist.steps[0].do_text):
		return [AcceptanceReport.RESULT_FAIL, "the words do not show the first step"]
	return [AcceptanceReport.RESULT_PASS, "%s: %d rows, %d buttons, the first step's words shown" % [checklist.id,
		rows.size(), names.size()]]
