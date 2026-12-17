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
## (`<step>_board.png`). Then it places the board off to the side and pins it
## (#2229) and saves a second one (`<step>_board_placed.png`). It then presses
## the board's switch (#2389), saves a third (`<step>_board_switched.png`) of
## the other gate's checklist, and presses it again to come back. It closes
## the board and puts the owner's own session, notes and placement back when
## the step ends. The judge fails unless the board was shown with the part's
## steps as rows, the step's words and every button the board offers, the
## placed board was pinned within the board file's distances, the switch
## showed another checklist on its own first part with a button back and
## then returned to the first, and the rig did not move (CMF-8).
## Where no frame is drawn (the headless display) the screenshot is listed as
## skipped and the rest is still judged. In a release build there must be no board.

const CHECK: String = "checklist_board"
const SHOT_NAME: String = "board"
const PLACED_SHOT_NAME: String = "board_placed"
const SWITCHED_SHOT_NAME: String = "board_switched"
## Where the check moves the board from where it opened, metres on its face (right, up).
const PLACED_SHIFT_M: Vector2 = Vector2(0.35, -0.15)
const SCRATCH_PREFIX: String = "user://acceptance_checklist_board_"
const KEY_VIEW: String = "view"
const KEY_SHOWN: String = "shown"
const KEY_SHOT: String = "shot"
const KEY_RIG_MOVED: String = "rig_moved"
const KEY_PLACED_SHOT: String = "placed_shot"
const KEY_PLACED: String = "placed"
const KEY_SWITCHED_SHOT: String = "switched_shot"
## {"from", "to", "back" (checklist ids), "view" (the switched board's), "shown"}.
const KEY_SWITCHED: String = "switched"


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
	var kept: Array = [checklist.session, checklist.model, checklist.store.prefix, checklist.moving.place]
	checklist.session = ChecklistSession.new(checklist.checklist)
	checklist.model = ChecklistPageModel.new(checklist.session)
	checklist.store.prefix = SCRATCH_PREFIX
	var spec: ChecklistBoardSpec = checklist.page.board.spec
	checklist.moving.place = ChecklistBoardPlace.new(spec.place_near_m, spec.place_far_m)
	checklist.open()
	frames.on_end(func() -> void:
		checklist.close()
		checklist.read(ControllerSampler.idle_values())  # Lets go of the page's pause.
		checklist.session = kept[0]
		checklist.model = kept[1]
		checklist.notes.follow(kept[0], kept[1])  # The switch moved the notes to the scratch pages.
		checklist.store.prefix = kept[2]
		checklist.moving.place = kept[3])
	frames.next_drawn_frame(func(drawn: bool, _usec: int) -> void:
		watch[KEY_SHOWN] = checklist.is_open() and checklist.page.board.visible
		watch[KEY_VIEW] = checklist.page.board.shown_view()
		watch[KEY_RIG_MOVED] = rig != null and rig.transform != rig_before
		watch[KEY_SHOT] = runner.screenshots.take_named(SHOT_NAME, drawn)
		_place_and_pin(checklist, rig)
		frames.next_drawn_frame(func(placed_drawn: bool, _at: int) -> void:
			watch[KEY_PLACED] = _placed(checklist, rig)
			watch[KEY_RIG_MOVED] = bool(watch[KEY_RIG_MOVED]) or (rig != null and rig.transform != rig_before)
			watch[KEY_PLACED_SHOT] = runner.screenshots.take_named(PLACED_SHOT_NAME, placed_drawn)
			var switched: Dictionary = {"from": checklist.checklist.id}
			watch[KEY_SWITCHED] = switched
			_press_switch(checklist)
			frames.next_drawn_frame(func(switched_drawn: bool, _when: int) -> void:
				switched["to"] = checklist.checklist.id
				switched["view"] = checklist.page.board.shown_view()
				switched["shown"] = checklist.is_open() and checklist.page.board.visible
				watch[KEY_SWITCHED_SHOT] = runner.screenshots.take_named(SWITCHED_SHOT_NAME, switched_drawn)
				_press_switch(checklist)
				switched["back"] = checklist.checklist.id
				watch[KEY_RIG_MOVED] = bool(watch[KEY_RIG_MOVED]) or (rig != null and rig.transform != rig_before))))


## Presses the board's switch as its button does (#2389) and redraws the board.
static func _press_switch(checklist: ChecklistWiring) -> void:
	checklist.act(ChecklistBoardModel.SWITCH)
	checklist.board.pinned_here = checklist.moving.place.pinned
	checklist.board.switch_to = ChecklistSwitch.short_name(ChecklistSwitch.next_path(checklist.paths,
		checklist.path_shown))
	checklist.page.refresh(checklist.board.view(checklist.page.board.spec.rows_shown))


## Moves the open board aside, as a drag would (within the file's distances,
## facing the head), and pins it there with the board's own pin.
static func _place_and_pin(checklist: ChecklistWiring, rig: Node3D) -> void:
	var head: Transform3D = _head(rig)
	var moved: Transform3D = checklist.page.transform.translated_local(Vector3(PLACED_SHIFT_M.x, PLACED_SHIFT_M.y, 0.0))
	checklist.page.place(checklist.moving.place.within_limits(moved, head))
	checklist.moving.toggle_pin()
	checklist.board.pinned_here = checklist.moving.place.pinned
	checklist.page.refresh(checklist.board.view(checklist.page.board.spec.rows_shown))


## {"pinned", "placed", "distance_m" from the head, "near_m", "far_m"} of the board now.
static func _placed(checklist: ChecklistWiring, rig: Node3D) -> Dictionary:
	var place: ChecklistBoardPlace = checklist.moving.place
	return {"pinned": place.pinned, "placed": place.placed, "near_m": place.near_m, "far_m": place.far_m,
		"distance_m": checklist.page.transform.origin.distance_to(_head(rig).origin),
		"shown": checklist.is_open() and checklist.page.board.visible}


static func _head(rig: Node3D) -> Transform3D:
	var camera: Node3D = rig.get_node_or_null("Camera") as Node3D if rig != null else null
	return camera.transform if camera != null else DevMenu.DEFAULT_HEAD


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
	var placed_shot: Dictionary = watch.get(KEY_PLACED_SHOT, {})
	measurements["checklist_board_placed_screenshot"] = placed_shot.get("path", placed_shot.get("skipped",
		"no frame came"))
	var switched_shot: Dictionary = watch.get(KEY_SWITCHED_SHOT, {})
	measurements["checklist_board_switched_screenshot"] = switched_shot.get("path", switched_shot.get("skipped",
		"no frame came"))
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
	var placed: Dictionary = watch.get(KEY_PLACED, {})
	var away: float = float(placed.get("distance_m", -1.0))
	measurements["checklist_board_placed_m"] = away
	if not bool(placed.get("shown", false)) or not bool(placed.get("pinned", false)) \
			or away < float(placed.get("near_m", 0.0)) - 0.001 or away > float(placed.get("far_m", 0.0)) + 0.001:
		return [AcceptanceReport.RESULT_FAIL, "the board was not shown placed and pinned within its distances: %s" % [placed]]
	var switching: String = switch_problem(watch.get(KEY_SWITCHED, {}), measurements)
	if switching != "":
		return [AcceptanceReport.RESULT_FAIL, switching]
	return [AcceptanceReport.RESULT_PASS, ("%s: %d rows, %d buttons, the first step's words shown; placed and pinned %.2f m"
		+ " away; switched to %s and back") % [checklist.id, rows.size(), names.size(), away,
		watch[KEY_SWITCHED]["to"]]]


## Why the board's switch (#2389) did not work as the pilot would see it, or "".
static func switch_problem(switched: Dictionary, measurements: Dictionary) -> String:
	var from: String = str(switched.get("from", ""))
	var to: String = str(switched.get("to", ""))
	measurements["checklist_board_switched_to"] = to
	if switched.is_empty() or not switched.has("back"):
		return "the board's switch was never pressed"
	if not bool(switched.get("shown", false)):
		return "the board was not showing after the switch"
	if to == "" or to == from:
		return "the switch did not show another checklist (still %s)" % from
	var shown: Checklist = null
	for file: String in Checklist.files():
		var read: Checklist = Checklist.load_file(file)
		if read.is_valid() and read.id == to:
			shown = read
	if shown == null:
		return "no shipped checklist is called %s" % to
	var view: Dictionary = switched.get("view", {})
	var rows: Array = view.get("rows", [])
	if rows.is_empty() or not shown.steps.any(func(item: ChecklistStep) -> bool:
			return item.id == str((rows[0] as Dictionary).get("id", ""))):
		return "after the switch the rows are not %s's: %s" % [to, rows.slice(0, 1)]
	var back_words: String = ChecklistBoardModel.SWITCH_WORDS % from.to_upper()
	if not (view.get("buttons", []) as Array).any(func(button: Variant) -> bool:
			return str((button as Dictionary).get("text", "")) == back_words):
		return "after the switch no \"%s\" button" % back_words
	if str(switched.get("back", "")) != from:
		return "the second press showed %s, not %s again" % [switched.get("back", ""), from]
	return ""
