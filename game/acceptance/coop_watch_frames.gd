class_name CoopWatchFrames
extends RefCounted

## The frame work of the m5 `coop_watch_frames` check (#3199, PRF-1, PRF-2, PRF-9): times
## the scene's own frames while its pilot, who is out, watches a teammate fly through a
## generated level (`CoopWatchFlight`), as a joiner and as the host, each with the picture
## at every frame, every second and every third (`CoopWatchWindow`).
##
## The scene flies the game and draws the control room by itself; this only opens the
## games, presses on to the room so that nobody waits out the words, and counts. Each
## window is a new game with the same inputs, so the rates are held against each other
## over the same flight. Nothing is worked out or read back while a window is measured.

const RATES: Array[int] = [1, 2, 3]
## The ship watched from both seats.
const WATCHED: int = 2
## Ticks of the flight worked out in a frame.
const RECORD_TICKS: int = 8
## Seconds and frames the room may take to come; both, for a slow machine draws few frames.
const ROOM_SECONDS: float = 20.0
const ROOM_FRAMES: int = 120
## Seconds of flight beside the settling and the measuring: the fades and the reading back.
const SPARE_SECONDS: float = 5.0

enum Phase {RECORD, ROOM, SETTLE, MEASURE, HELD}

var settle_seconds: float
var measure_seconds: float
var windows: Array[CoopWatchWindow] = []
var error: String = ""
var done: bool = false

var _hook: AcceptanceFrameHook
var _main: Node
var _run_seed: int
var _phase: Phase = Phase.RECORD
var _index: int = 0
var _flight: CoopWatchFlight = null
var _held: CoopWatchHeld = null
var _drawn_before: int = 0
var _seconds: float = 0.0
var _frames: int = 0
var _last_usec: int = -1
## What the scene flew before; empty until the first game is in it.
var _before: Dictionary[String, Variant] = {}
## The shipped look of the scene's picture while a window has its own.
var _look: Dictionary = {}


static func start(hook: AcceptanceFrameHook, main: Node, run_seed: int, settle: float, measure: float) -> CoopWatchFrames:
	var work: CoopWatchFrames = CoopWatchFrames.new()
	work._hook = hook
	work._main = main
	work._run_seed = run_seed
	work.settle_seconds = settle
	work.measure_seconds = measure
	for seat: String in CoopWatchWindow.SEATS:
		for every: int in RATES:
			work.windows.append(CoopWatchWindow.new(seat, every))
	hook.on_end(work._end)
	hook.next_drawn_frame(work._frame)
	return work


func _frame(_drawn: bool, at_usec: int) -> void:
	var by_hand: bool = not _main.is_inside_tree()  # A test's scene has no frames of its own.
	var seconds: float = ShipState.TICK_DT if by_hand else (at_usec - _last_usec) / 1000000.0
	if _last_usec < 0:
		seconds = 0.0
	_last_usec = at_usec
	if by_hand and not _before.is_empty():
		_main.call("advance_frame", ShipState.TICK_DT)
	_seconds += seconds
	_frames += 1
	error = _work(seconds)
	if error != "":
		error = "%s: %s" % [windows[_index].label(), error]
	if error != "" or done:
		_end()
		return
	_hook.next_drawn_frame(_frame)


## One frame of the window at `_index`. Returns what went wrong, or "".
func _work(seconds: float) -> String:
	var window: CoopWatchWindow = windows[_index]
	match _phase:
		Phase.RECORD:
			return _record(window)
		Phase.ROOM:
			return _bring_room(window)
		Phase.SETTLE:
			if _seconds >= settle_seconds:
				window.begin(_main, _watch().picture, _hook.draws)
				_go(Phase.MEASURE)
		Phase.MEASURE:
			window.add_frame(seconds)
			if _seconds >= measure_seconds:
				window.finish(_watch().picture)
				_held = CoopWatchHeld.new()
				_drawn_before = _watch().picture.pictures
				_go(Phase.HELD)
		Phase.HELD:
			return _look_at_picture(window)
	return "" if _phase == Phase.HELD or _watching() else "the room did not stay up"


func _record(window: CoopWatchWindow) -> String:
	if _flight == null:
		_flight = CoopWatchFlight.new(_run_seed, CoopWatchWindow.own_ship(window.seat))
		return _flight.error
	if not _flight.record(RECORD_TICKS, ceili((settle_seconds + measure_seconds + SPARE_SECONDS) / ShipState.TICK_DT)):
		return ""
	if _before.is_empty():
		var level_start: LevelStart = _main.get("level_start") as LevelStart
		_before = {"session": _main.get("session"), "source": level_start.source}
		if not _main.call("use_level", _flight.level_path):
			return "the scene could not draw the level"
	return _open(window)


func _open(window: CoopWatchWindow) -> String:
	var game: HostedCoop = window.open(_flight.replay)
	if game == null:
		return window.problem
	var session: LocalSession = LocalSession.for_level(LevelSwitch.load_level(_flight.level_path), 0, ShipInputSource.new())
	session.fly_hosted(game)
	_main.set("session", session)
	_go(Phase.ROOM)
	return ""


## Presses on to the room, picks the ship and gives the picture the window's rate.
func _bring_room(window: CoopWatchWindow) -> String:
	var watch: CoopWatchWiring = _watch()
	if watch.picture == null or not watch.picture.is_watching():
		if CoopWatchWiring.pilot_is_out(_main.get("session")) and watch.watched >= 0 and not watch.fade.wanted:
			watch.fade.toggle()
	else:
		watch.watched = WATCHED
		if _look.is_empty():
			_look = watch.picture.look
		watch.picture.look = _look.duplicate()
		watch.picture.look[WatchPictureLook.EVERY_KEY] = window.every
	if _watching():
		_go(Phase.SETTLE)
	return "" if _seconds < ROOM_SECONDS or _frames < ROOM_FRAMES else "the control room did not come"


## Whether the room is whole and shows the ship.
func _watching() -> bool:
	var watch: CoopWatchWiring = _watch()
	return watch.fade.room >= 1.0 and watch.watched == WATCHED and watch.picture.is_watching()


## Reads the picture back over a few frames where there is one, then goes on to the next window.
func _look_at_picture(window: CoopWatchWindow) -> String:
	var watched: WatchPicture = _watch().picture
	if _hook.draws:
		# The scene has asked for this frame's picture already; what can be read is the last frame's.
		_held.add(watched.viewport.get_texture().get_image(), _drawn_before)
		_drawn_before = watched.pictures
		if _held.count() <= window.every * 2:
			return ""
		var problem: String = _held.problem(window.every)
		if problem != "":
			return problem
		window.held = "held between drawings, never black" if window.every > 1 else "never black"
	window.close()
	if window.problem != "":
		return window.problem
	if _index + 1 == windows.size():
		done = true
		return ""
	_index += 1
	if windows[_index].seat != window.seat:
		_flight = null
		_go(Phase.RECORD)
		return ""
	return _open(windows[_index])


func _go(phase: Phase) -> void:
	_phase = phase
	_seconds = 0.0
	_frames = 0


func _watch() -> CoopWatchWiring:
	return (_main.get("destroyed") as DestroyedWiring).watch


## The scene gets back what it flew, also from a step that timed out.
func _end() -> void:
	for window: CoopWatchWindow in windows:
		window.close()
	if _before.is_empty():
		return
	var watch: CoopWatchWiring = _watch()
	(_main.get("destroyed") as DestroyedWiring).reset()
	if watch.picture != null and not _look.is_empty():
		watch.picture.look = _look
	var level_start: LevelStart = _main.get("level_start") as LevelStart
	if _before["source"] != "":  # The test tunnel has none, and a level drops it for good.
		_main.call("use_level", _before["source"])
	_main.set("session", _before["session"])
	level_start.source = _before["source"]
	_before.clear()
