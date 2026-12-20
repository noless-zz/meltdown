class_name AcceptanceHeadlessParts
extends RefCounted

## Lets a frame_budget step sample its CPU and view-update parts on a headless display (#2720,
## PRF-1, PRF-2, DEV-6), so a change is measured before and after without editing code
## (docs/headless-frame-parts.md). A headless Godot draws nothing, so the render server's
## `frame_pre_draw`, where a drawn frame's parts are taken, never fires and the step samples nothing.
##
## With the launch switch, the frame ends in a tween made after the last script instead. The engine
## runs tweens last in a frame, after deferred calls, freed nodes and timers, so the same work is
## timed as on a drawn frame but for the last transform notifications.
##
## Two things make two runs comparable. The sleep a headless Godot adds to every frame is off while
## the step runs. And a frame counts as one tick of the step's seconds, whatever it took, so every
## run measures the same ticks of the replay on any machine.
##
## Reported, never judged: the frame_budget check stays skipped off the headset (decision record
## 0005). Only an acceptance run's frame_budget step asks `wanted`, so a normal start never reads it.

## `godot --headless --path game -- --acceptance=m6 --acceptance-steps=<step> --acceptance-headless-parts`.
const ARG: String = "--acceptance-headless-parts"
const HEADLESS_DISPLAY: String = "headless"
## Goes before the parts in the step's message, and into the report under `MEASUREMENT_KEY`.
const NOTE: String = "headless run, reported only, no frame-time limit judged"
const MEASUREMENT_KEY: String = "cpu_parts_source"

## The launch arguments; tests set their own.
static var user_args: PackedStringArray = OS.get_cmdline_user_args()

var _frame_done: Callable = Callable()
var _tween: Tween = null
var _sleep_usec: int = 0
var _running: bool = false


## Whether a step samples this way here: the switch was given and nothing is drawn.
static func wanted(args: PackedStringArray = user_args, display: String = DisplayServer.get_name()) -> bool:
	return args.has(ARG) and display == HEADLESS_DISPLAY


## `frame_done` is called at the end of every frame `scripts_done` was called in, until `stop`.
func start(frame_done: Callable) -> void:
	if _running:
		return
	_frame_done = frame_done
	_sleep_usec = OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode_sleep_usec = 0
	_running = true


## The last script of `tree`'s frame has run. A new tween each frame is also the last of the tweens.
func scripts_done(tree: SceneTree) -> void:
	if not _running:
		return
	_tween = tree.create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.tween_callback(_frame_done)


## Gives the sleep back and drops a frame end still waiting.
func stop() -> void:
	if not _running:
		return
	OS.low_processor_usage_mode_sleep_usec = _sleep_usec
	if _tween != null:
		_tween.kill()
		_tween = null
	_frame_done = Callable()
	_running = false
