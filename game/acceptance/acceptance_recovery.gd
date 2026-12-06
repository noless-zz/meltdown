class_name AcceptanceRecovery
extends RefCounted

## Keeps one failed acceptance step from sinking the rest (#1846, DEV-6, DEV-8). On the headset
## `m4/craft_and_fit` failed with the home base open, and every later step that flew a level
## waited out its whole limit "at tick 0": `main.advance_frame` flies nothing behind the hub.
##
## Three parts, each kept apart from `AcceptanceRunner` so the runner stays short:
## - After every step, whatever its result, `step_ended` puts the scene back as a fresh step
##   expects it: the hub and any open station closed, the dev menu and checklist page closed,
##   their pauses lifted, and the scene processing its own frames. The run is left as it is:
##   `AcceptanceRunStep.begin` gives every step its own run, or none, when it starts, and
##   tests read the last step's run once the suite ends.
## - A step that flies a level must reach tick 1 within `start_limit_seconds`, or it fails at
##   once with "could not start: <why>" instead of after its whole time limit.
## - After `stop_after_unstarted_steps` level steps in a row never left tick 0, the run stops
##   with one line saying why, and every step not run is reported `skipped`. Steps that fly no
##   level neither count nor break the streak: they pass in 0 s whatever state the scene is in.
##
## The numbers live in `step_recovery.json` (ARC-4). The only comfort setting touched is the preset a
## step chose for itself, put back after it (#1890, `AcceptancePresetRestore`); comfort never reaches
## the simulation (ARC-3), and no step's own pass or fail limits change.

const DATA_PATH: String = "res://acceptance/step_recovery.json"
const KEY_START: String = "start_limit_seconds"
const KEY_STOP: String = "stop_after_unstarted_steps"
const LOG_PREFIX: String = "Meltdown: acceptance"
## The step result message prefix for a level step that never reached tick 1.
const COULD_NOT_START: String = "could not start"
const AT_BASE: String = "still at the home base"
const MENU_OPEN: String = "the dev menu is open"
const CHECKLIST_OPEN: String = "the checklist page is open"
const PAUSED: String = "the session is paused"
const NOT_ADVANCING: String = "the simulation stayed at tick 0"
## What `stuck` returns for a step past its whole time limit (#1444).
const TIME_LIMIT: String = "time limit"

var start_limit_seconds: float = 10.0
var stop_after: int = 5
## Why the data file could not be read, or "": the runner then fails the run, as for a bad suite.
var error: String = ""
## Level steps in a row that never left tick 0.
var unstarted_in_a_row: int = 0
## Set once the run stops early: the message every step not run is skipped with.
var stop_reason: String = ""
## The preset the current step found before it chose its own, put back when it ends, or NO_PRESET.
var preset_before: int = AcceptanceStep.NO_PRESET

var _flies: bool = false  # The step flies a level, so it must leave tick 0.
var _left_tick_0: bool = false
var _start_deadline_msec: int = 0


static func load_shipped() -> AcceptanceRecovery:
	return parse(FileAccess.get_file_as_string(DATA_PATH), DATA_PATH)


## The values in `text`; `error` names `where` and the bad field when they cannot be used.
static func parse(text: String, where: String = DATA_PATH) -> AcceptanceRecovery:
	var recovery: AcceptanceRecovery = AcceptanceRecovery.new()
	var data: Variant = JSON.parse_string(text) if text != "" else null
	if not data is Dictionary:
		recovery.error = "%s: not a JSON object" % where
		return recovery
	var start: Variant = data.get(KEY_START)
	var stop: Variant = data.get(KEY_STOP)
	if (typeof(start) != TYPE_INT and typeof(start) != TYPE_FLOAT) or not is_finite(float(start)) \
			or float(start) <= 0.0:
		recovery.error = "%s.%s: must be a number of seconds above 0" % [where, KEY_START]
	elif (typeof(stop) != TYPE_INT and typeof(stop) != TYPE_FLOAT) or float(stop) != floorf(float(stop)) \
			or float(stop) < 1.0:
		recovery.error = "%s.%s: must be a whole number from 1" % [where, KEY_STOP]
	else:
		recovery.start_limit_seconds = float(start)
		recovery.stop_after = int(stop)
	return recovery


## When a step has started; `flies` when it flies a level, `now_msec` on the runner's clock.
func step_began(flies: bool, now_msec: int) -> void:
	_flies = flies
	_left_tick_0 = false
	_start_deadline_msec = now_msec + int(start_limit_seconds * 1000.0)


## Once a frame while the step runs; `began` on its first frame, `flies` when it flies a level.
## "" while it may go on, "could not start: <why>", or TIME_LIMIT past `deadline_msec`.
func stuck(main: Node, began: bool, flies: bool, clock: Callable, deadline_msec: int) -> String:
	var now: int = int(clock.call())
	if began:
		step_began(flies, now)
	var problem: String = start_problem(main, now)
	if problem == "" and now >= deadline_msec:
		return TIME_LIMIT
	return problem


## After the run stopped early: records `step_id` as skipped in `report` and returns its log line;
## "" while the run goes on.
func skip(report: AcceptanceReport, step_id: String, fields: String) -> String:
	if stop_reason == "":
		return ""
	report.add_step(step_id, AcceptanceReport.RESULT_SKIPPED, stop_reason)
	return "%s: step %s %s %s" % [LOG_PREFIX, step_id, AcceptanceReport.RESULT_SKIPPED, fields]


## "" while the step may go on, otherwise why it could not start.
func start_problem(main: Node, now_msec: int) -> String:
	if not _flies or _left_tick_0:
		return ""
	if tick_of(main) >= 1:
		_left_tick_0 = true
		return ""
	if now_msec < _start_deadline_msec:
		return ""
	return "%s: %s" % [COULD_NOT_START, why_stuck(main)]


## After the step was recorded, failed or timed out: counts it, puts the scene back and returns
## the lines to log (what was reset, and the stop line when the run stops here).
func step_ended(main: Node, step_id: String) -> PackedStringArray:
	if _flies and not _left_tick_0 and tick_of(main) < 1:
		unstarted_in_a_row += 1
	elif _flies:
		unstarted_in_a_row = 0
	_flies = false
	var lines: PackedStringArray = PackedStringArray()
	var put_back: PackedStringArray = reset(main)
	var preset: String = AcceptancePresetRestore.restore(main, preset_before)  # Whatever the result (#1890).
	preset_before = AcceptanceStep.NO_PRESET
	if preset != "":
		put_back.append(preset)
	if not put_back.is_empty():
		lines.append("%s: after step %s: %s" % [LOG_PREFIX, step_id, ", ".join(put_back)])
	if stop_reason == "" and unstarted_in_a_row >= stop_after:
		stop_reason = "not run: the run stopped after %d level steps in a row never left tick 0" % unstarted_in_a_row
		lines.append("%s: stopping early: %d level steps in a row never left tick 0, the last %s; every step not run is skipped" % [
			LOG_PREFIX, unstarted_in_a_row, step_id])
	return lines


## Puts `main` back as a fresh step expects it. Returns what it changed, for the log.
static func reset(main: Node) -> PackedStringArray:
	var done: PackedStringArray = PackedStringArray()
	if main == null:
		return done
	var hub: HubWiring = main.get("hub") as HubWiring
	if hub != null and hub.is_open():
		hub.close()  # Also leaves any open station.
		done.append("closed the hub")
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	if menu != null and menu.is_open():
		menu.menu.close()
		done.append("closed the dev menu")
	var checklist: ChecklistWiring = main.get("checklist") as ChecklistWiring
	if checklist != null and checklist.is_open():
		checklist.close()
		done.append("closed the checklist page")
	var session: LocalSession = main.get("session") as LocalSession
	if session != null:
		for reason: String in [LocalSession.PAUSE_MENU, ChecklistWiring.PAUSE_REASON]:
			if session.paused_by(reason):
				session.set_paused(reason, false)
				done.append("lifted the %s pause" % reason)
	if not main.is_processing():
		main.set_process(true)
		done.append("switched the scene's processing back on")
	return done


## Why `main` flies no ticks, as the step's message words it.
static func why_stuck(main: Node) -> String:
	var hub: HubWiring = main.get("hub") as HubWiring if main != null else null
	if hub != null and hub.is_open():
		return AT_BASE
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring if main != null else null
	if menu != null and menu.is_open():
		return MENU_OPEN
	var checklist: ChecklistWiring = main.get("checklist") as ChecklistWiring if main != null else null
	if checklist != null and checklist.is_open():
		return CHECKLIST_OPEN
	var session: LocalSession = main.get("session") as LocalSession if main != null else null
	if session != null and session.paused:
		return PAUSED
	return NOT_ADVANCING


static func tick_of(main: Node) -> int:
	var session: Variant = main.get("session") if main != null else null
	return (session as LocalSession).sim.tick if session is LocalSession else 0
