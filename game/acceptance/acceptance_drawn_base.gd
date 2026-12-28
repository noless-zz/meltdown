class_name AcceptanceDrawnBase
extends RefCounted

## The home base opened for a check that takes pictures of it, with drawn frames
## between each change and its picture (#2687, DEV-6, CRW-2).
##
## Opened or changed and photographed inside one frame, the base is saved half
## built (#2652): a moved node's place reaches the renderer only when the frame
## ends, so the words' plates are still 1 m cubes over the whole board, and a
## `Label3D` builds its letters in a call deferred to the frame's end. The pilot
## never sees it, because the game draws the room over many frames.
##
## A check opens the base in its `frame_work` (`AcceptanceFrameHook`) and gives
## `run` the rest of its work as steps; its judge starts with `problem_for`:
##
##     static func _start(_step, runner, frames):
##         var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
##         base.run(frames, [_show_cards.bind(base), _shoot_cards.bind(base)])
##
## Each step returns what went wrong, or "". `SETTLE_FRAMES` drawn frames pass
## after the opening and after every step, the last included, so the judge may
## take a picture too. The first problem ends the work and is the judge's message.
## A check whose steps leave all there is to say in `measured` and `summary`
## needs no judging of its own: `judge` is its verdict (#2717).
## The base closes and the scratch files go as the step ends, timed out or not.
##
## Opening asks for the left-eye mirror (`AcceptanceScreenshots.mirror_for_pictures`),
## so in an XR session the pictures are the eye's and not the blank main viewport's
## (#2791). It is drawn from then until the step ends, not while the replay flies,
## and never in a step that times frames. A new check that uses this gets it
## without being listed anywhere.
##
## A check that photographs something else that changes between two pictures (the
## shaft panel, the end screens) starts with `begin`, which opens no base (#2728).
## One whose pilot must come to the base by losing his run starts with
## `begin_lost`, and `lose_run` is its first step (#2834).

const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
## Frames drawn after a change; one settles the room, the second is slack.
const SETTLE_FRAMES: int = 2

var runner: AcceptanceRunner = null
var hub: HubWiring = null
## What went wrong first, or "".
var problem: String = ""
## Whether every step ran and its frames were drawn.
var done: bool = false
## What the steps measured, for the judge to merge into the step's measurements.
var measured: Dictionary = {}
## Whether a step's picture could not be taken, and why; "" when all were.
var unjudged: String = ""
## What a step that passes says, set by the check's steps.
var summary: String = ""
## Whether its pictures are taken through the left-eye mirror in an XR session:
## false only in a step that times frames, where none is drawn (#2791).
var mirrored: bool = false


## Opens the base on the flown run with scratch files and waits out the
## arrival. Leaves itself for `check`'s judge in `frames.results`.
static func open(check: String, p_runner: AcceptanceRunner, frames: AcceptanceFrameHook, profile_file: String,
		fitting_file: String) -> AcceptanceDrawnBase:
	var base: AcceptanceDrawnBase = begin(check, p_runner, frames)
	if base.problem == "":
		base.problem = base._open(frames, profile_file, fitting_file)
	return base


## The same steps and waits for `check` with no home base opened: the check puts
## what it photographs in the scene itself.
static func begin(check: String, p_runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> AcceptanceDrawnBase:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	base.runner = p_runner
	base.mirrored = p_runner.screenshots.mirror_for_pictures()
	frames.results[check] = base
	if not p_runner.flown():
		base.problem = "no replay was flown"
	return base


## `begin` for a check that opens the base as a lost run does: its first step is
## `lose_run`, not done here because the frames it flies past the replay's end
## are a step's own. The base closes with the step, as after `open`. With scratch
## files the run's profile and fitting are kept in them; without, they are its own.
static func begin_lost(check: String, p_runner: AcceptanceRunner, frames: AcceptanceFrameHook, profile_file: String = "",
		fitting_file: String = "") -> AcceptanceDrawnBase:
	var base: AcceptanceDrawnBase = begin(check, p_runner, frames)
	if base.problem == "":
		base.problem = base._take_hub(frames, profile_file, fitting_file)
	return base


## Why `check` cannot judge the base, or "" when it is open and drawn.
static func problem_for(check: String, p_runner: AcceptanceRunner) -> String:
	var hook: AcceptanceFrameHook = p_runner.frame_hook()
	if hook == null or not hook.results.has(check):
		return "the hub was not opened: the check's frame work did not run"
	var base: AcceptanceDrawnBase = hook.results[check]
	if base.problem != "":
		return base.problem
	return "" if base.done else "the base was not drawn before it was judged"


## [result, message] of `check`, whose steps did all the judging, with what
## they measured put in `measurements`.
static func judge(check: String, p_runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var found: String = problem_for(check, p_runner)
	var hook: AcceptanceFrameHook = p_runner.frame_hook()
	if hook != null and hook.results.has(check):
		measurements.merge(of(check, p_runner).measured)
	if found != "":
		return [AcceptanceReport.RESULT_FAIL, found]
	return [AcceptanceReport.RESULT_PASS, of(check, p_runner).summary + of(check, p_runner).unjudged]


## The base `check` opened; only after its frame work ran.
static func of(check: String, p_runner: AcceptanceRunner) -> AcceptanceDrawnBase:
	return p_runner.frame_hook().results[check]


## Runs `steps` in order once the opening is drawn, each a Callable without
## arguments that returns a problem or "".
func run(frames: AcceptanceFrameHook, steps: Array[Callable] = []) -> void:
	if problem == "":
		_settle(frames, steps, SETTLE_FRAMES)


## A step: loses the ship and presses restart, and judges the room the base opens in.
func lose_run() -> String:
	var verdict: Array = ROOM_CHECK.judge_open_room(runner.main, hub, measured)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return verdict[1]
	summary = verdict[1]
	return ""


## A step: waits out the fade the pilot arrives under.
func arrive() -> String:
	return ROOM_CHECK.wait_for_arrival(runner.main, hub)


## Notes a picture (`AcceptanceBoardShot.take`) as `what`'s in `measured`.
## Returns what is wrong with its board, or "" when that is fine or unjudged.
func note_shot(what: String, shot: Dictionary) -> String:
	measured["screenshot_%s" % what] = shot["shot"]
	measured["picture_%s" % what] = shot["parts"] if shot.has("parts") else shot["shot"]
	if not shot.has("parts"):
		unjudged = "; the pictures were not judged (%s)" % shot["shot"]
		return ""
	return AcceptanceBoardShot.problem(shot["parts"])


## `run` once `other`, a check of the same step whose pictures use the same part of the
## scene, is through: the frame work of a step's checks runs side by side.
func run_after(other: String, frames: AcceptanceFrameHook, steps: Array[Callable]) -> void:
	var before: AcceptanceDrawnBase = frames.results.get(other)
	if before == null or before.done or before.problem != "":
		run(frames, steps)
	else:
		frames.next_drawn_frame(func(_drawn: bool, _usec: int) -> void: run_after(other, frames, steps))


static func remove_scratch(files: Array[String]) -> void:
	for path: String in files:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)


# Nothing here may keep `frames`: it holds this object in its results.
func _settle(frames: AcceptanceFrameHook, steps: Array[Callable], left: int) -> void:
	frames.next_drawn_frame(func(_drawn: bool, _usec: int) -> void:
		if left > 1:
			_settle(frames, steps, left - 1)
		elif steps.is_empty():
			done = true
		else:
			problem = _without_overrun(steps[0])
			run(frames, steps.slice(1)))


## Calls `step`. What it flies of the ended replay by itself, as the end screens'
## fades, does not count against the replay; a tick flown while waiting still does.
func _without_overrun(step: Callable) -> String:
	var source: ReplayInputSource = runner.replay_source if runner != null else null
	var before: int = source.overrun_ticks if source != null else 0
	var found: String = str(step.call())
	if source != null:
		source.overrun_ticks = before
	return found


func _open(frames: AcceptanceFrameHook, profile_file: String, fitting_file: String) -> String:
	var found: String = _take_hub(frames, profile_file, fitting_file)
	if found != "":
		return found
	if not hub.open_for((runner.main.get("level_start") as LevelStart).run):
		return "the hub did not open"
	return arrive()


## Finds the scene's base and sees to it that it is closed and the scratch files gone as the step ends.
func _take_hub(frames: AcceptanceFrameHook, profile_file: String, fitting_file: String) -> String:
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var opened: HubWiring = main.get("hub") as HubWiring
	if level_start == null or opened == null or level_start.run == null or not level_start.run.active():
		return "the scene flies no run"
	hub = opened
	var scratch: Array[String] = []
	if profile_file != "":
		scratch = [profile_file, fitting_file]
		remove_scratch(scratch)
		level_start.run.store = ProfileStore.new(profile_file)
		level_start.run.ship.fittings = FittingStore.new(fitting_file)
	frames.on_end(func() -> void:
		if opened.is_open():
			opened.close()
		remove_scratch(scratch))
	return ""
