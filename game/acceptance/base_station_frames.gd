class_name BaseStationFrames
extends RefCounted

## The frame work of the `base_station_frames` check (#1537, PRF-1, CRW-2,
## DEV-6): with the home base open and its arrival fade clear, it takes every
## station into use in turn, steps down through its rows (the Workbench flips
## through its pages, #1771) and leaves it, the
## whole round `cycles` times, pressing the stick and A through the scene as
## the pilot would. Every frame is timed from the frame drawn before it to the
## frame drawn after the press (`AcceptanceFrameHook`), and filed under its
## station and moment: `choose` (the highlight moving on to it), `open`
## (until its screen has come forward), `step`, and `close` (until it is back).
## At the Workbench, in the first round, the first step (or the opening) that lands on an
## upgrade that can be built is followed by a `build` moment (#1568): A builds
## it, and the moment lasts until the crafting moment has played out.
##
## The opening is timed too (#1567): every frame from the hub opening until its
## arrival fade is clear, in which the stations' pictures are built, is in
## `opening`.
##
## `HubCensus` is taken once the fade is clear and again at the end: what the
## home base made in between, which must be nothing, is `made`.
##
## While it works the scene's own frames are stopped and it flies them, one
## for each drawn frame, as the runner does for a replay. The profile and
## fitting are scratch files; the pilot's own are never touched.

const DATA_PATH: String = "res://acceptance/checks/base_station_frames.json"
const DATA_KEYS: Array[String] = ["cycles", "budget_slack_ms", "frames_over_allowed", "max_rows", "max_moment_frames",
	"opening_slack_ms"]
const PROFILE_FILE: String = "user://meltdown_acceptance_base_frames_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_base_frames_fitting.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const CHOOSE: String = "choose"
const OPEN: String = "open"
const STEP: String = "step"
const CLOSE: String = "close"
const MOMENTS: Array[String] = [CHOOSE, OPEN, STEP, CLOSE]
## One craft at the Workbench, timed like the others (#1568); not one of every station's moments.
const BUILD: String = "build"
const FRAME: float = 1.0 / 72.0
## A press needs a frame with nothing held before the next one counts.
const MIN_MOMENT_FRAMES: int = 2

## Why the work could not be done, or "".
var error: String = ""
var done: bool = false
## False when a timed frame was not really drawn (headless, the dummy renderer).
var drawn: bool = true
## Each timed frame: {"station", "moment", "cycle", "seconds"}.
var frames: Array[Dictionary] = []
## The seconds of each frame from the hub opening until its arrival fade was clear.
var opening: Array[float] = []
## What the home base made between the fade clearing and the end (`HubCensus.made`).
var made: Dictionary[String, int] = {}
var data: Dictionary = {}
var stations_used: int = 0
## The upgrade the `build` moment built, or "" before it.
var built: String = ""

var _main: Node
var _hub: HubWiring
var _hook: AcceptanceFrameHook
var _was_processing: bool = false
var _before: Dictionary = {}
var _last_usec: int = -1
var _waited: int = 0
var _held: int = 0
var _cycle: int = 0
var _station: int = 0
var _moment: String = ""
var _moment_frames: int = 0
var _line: int = -2
var _rows: int = 0


## The check's numbers, or {"error"} naming the file's fault.
static func load_data(path: String = DATA_PATH) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"error": "%s: not a JSON object" % path}
	var read: Dictionary = parsed
	for key: String in DATA_KEYS:
		var value: Variant = read.get(key)
		if (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT) or float(value) < 0.0:
			return {"error": "%s: \"%s\" must be a number, 0 or more" % [path, key]}
	if read.size() != DATA_KEYS.size() or int(read["cycles"]) < 1:
		return {"error": "%s: needs exactly %s, with cycles 1 or more" % [path, DATA_KEYS]}
	return read


## Opens the hub in `main` on scratch files and starts the rounds on `hook`.
static func start(main: Node, hook: AcceptanceFrameHook) -> BaseStationFrames:
	var work: BaseStationFrames = BaseStationFrames.new()
	work.data = load_data()
	if work.data.has("error"):
		return work._fail(str(work.data["error"]))
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return work._fail("the scene flies no run")
	work._main = main
	work._hub = hub
	work._hook = hook
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	work._was_processing = main.is_processing()
	main.set_process(false)  # This work flies the frames, so each press lands on a timed one.
	hook.on_end(func() -> void: work.cleanup())  # Also holds the work until the step ends.
	work._last_usec = Time.get_ticks_usec()  # The opening's first frame includes the open itself.
	if not hub.open_for(level_start.run) or hub.stations == null:
		return work._fail("the hub did not open on its stations")
	hook.next_drawn_frame(work._arriving)
	return work


## Closes the hub, hands the scene its frames back and removes the scratch files.
func cleanup() -> void:
	if _hub != null and _hub.is_open():
		_hub.close()
	if _main != null and _was_processing:
		_main.set_process(true)
	_main = null
	_hub = null
	_hook = null  # The hook holds this work in its results; let go of it in turn.
	_remove_scratch()


## The longest timed frame of each station and moment, in milliseconds: {"craft/open": 7.9}.
func worst_ms() -> Dictionary[String, float]:
	var worst: Dictionary[String, float] = {}
	for frame: Dictionary in frames:
		var where: String = "%s/%s" % [frame["station"], frame["moment"]]
		worst[where] = maxf(worst.get(where, 0.0), float(frame["seconds"]) * 1000.0)
	return worst


func _fail(why: String) -> BaseStationFrames:
	error = why
	done = true
	return self


## Flies idle frames until the arrival fade is clear, then counts and starts.
## Frames the cover is held while the base is built do not count against the
## cap (`ROOM_CHECK.wait_until_clear`).
func _arriving(was_drawn: bool, at_usec: int) -> void:
	opening.append((at_usec - _last_usec) / 1000000.0)
	drawn = drawn and was_drawn
	_last_usec = at_usec
	var fade: float = ROOM_CHECK.room_fade(_hub.launching)
	var cap: int = ceili(_hub.launching.fade.fade_in_seconds / FRAME) + ROOM_CHECK.ARRIVAL_SLACK_FRAMES
	if fade > 0.0 and _waited >= cap:
		_fail("the room's arrival fade was still at %.2f after %d frames" % [fade, cap + _held])
		return
	if fade > 0.0:
		if _hub.launching.holding() and _held < ROOM_CHECK.HOLD_FRAMES_MAX:
			_held += 1
		else:
			_waited += 1
		_fly({}, Vector2.ZERO)
		_hook.next_drawn_frame(_arriving)
		return
	_before = HubCensus.take(_hub.room)
	_begin(CHOOSE)
	_act()
	_hook.next_drawn_frame(_timed)


## A frame was drawn: files its time under the moment it belongs to, then
## flies the next one, with the next press once the moment is over.
func _timed(was_drawn: bool, at_usec: int) -> void:
	var ids: Array[String] = _hub.stations.ids
	frames.append({"station": ids[_station], "moment": _moment, "cycle": _cycle,
		"seconds": (at_usec - _last_usec) / 1000000.0})
	drawn = drawn and was_drawn
	_last_usec = at_usec
	_moment_frames += 1
	if _moment_frames < MIN_MOMENT_FRAMES or (not _settled() and _moment_frames < int(data["max_moment_frames"])):
		_fly({}, Vector2.ZERO)
	elif not _next_moment():
		made = HubCensus.made(_before, HubCensus.take(_hub.room))
		stations_used = ids.size()
		done = true
		return
	else:
		_act()
	_hook.next_drawn_frame(_timed)


## Whether the moment's screen has stopped moving.
func _settled() -> bool:
	var screen: HubStationScreen = _hub.stations.screen(_hub.stations.ids[_station])
	match _moment:
		OPEN:
			return screen.focus() >= 1.0
		CLOSE:
			return screen.focus() <= 0.0
		BUILD:
			var view: HubTreeView = _hub.stations.tree_view(_hub.stations.ids[_station])
			return view == null or not view.moment.running()
	return true


## Moves on to the moment after this one; false when every round is done.
func _next_moment() -> bool:
	var stations: HubStations = _hub.stations
	match _moment:
		CHOOSE:
			_begin(OPEN if stations.highlighted_id() == stations.ids[_station] else CHOOSE)
		OPEN:
			_rows = 0
			_begin(STEP if stations.in_use != "" else CLOSE)
			if stations.in_use != "" and _buildable() != "":
				_begin(BUILD)  # The Workbench opens on its first page's first upgrade (#1771).
		STEP:
			_rows += 1
			var stopped: bool = _hub.text == null or _hub.text.selected_line() == _line
			if not stopped and _buildable() != "":
				_begin(BUILD)
				return true
			_begin(CLOSE if stopped or _rows >= int(data["max_rows"]) else STEP)
		BUILD:
			if not _hub.text.model.profile.crafted.has(built):
				_fail("A on %s at the Workbench built nothing" % built)
				return false
			_begin(STEP)
		CLOSE:
			if stations.in_use != "":
				_begin(CLOSE)  # A station with depth steps back before it lets go.
				return true
			_station += 1
			if _station >= stations.ids.size():
				_station = 0
				_cycle += 1
			if _cycle >= int(data["cycles"]):
				_station = stations.ids.size() - 1
				return false
			_begin(CHOOSE)
	return true


func _begin(moment: String) -> void:
	_moment = moment
	_moment_frames = 0


## Flies the frame that presses what the moment needs.
func _act() -> void:
	var stick: Vector2 = Vector2.ZERO
	var buttons: Dictionary = {}
	match _moment:
		CHOOSE:
			if _hub.stations.highlighted_id() != _hub.stations.ids[_station]:
				stick = AcceptanceCraftAndFitCheck.STICK_RIGHT
		OPEN:
			buttons = AcceptanceCraftAndFitCheck.A
		STEP:
			_line = _hub.text.selected_line()
			stick = _step_stick()
		BUILD:
			built = _buildable()
			buttons = AcceptanceCraftAndFitCheck.A
		CLOSE:
			stick = AcceptanceCraftAndFitCheck.STICK_LEFT
	_fly(buttons, stick)


## The stick of a `step`: down a station's rows, but on the Workbench, whose
## stick flips pages and whose up and down do nothing (#1771), right to the
## tree's next branch. It stops before the Parts Locker: after the `build`
## its counts are new words no walk at the opening could draw ahead
## (`locker_look` checks the Locker).
func _step_stick() -> Vector2:
	if not _hub.text.flips_pages():
		return AcceptanceCraftAndFitCheck.STICK_DOWN
	var pages: Array[Dictionary] = HubBenchPages.pages(_hub.text.model)
	var next: int = _hub.text.page_shown() + 1
	if next >= pages.size() or pages[next]["face"] != HubLocker.TREE:
		return Vector2.ZERO
	return AcceptanceCraftAndFitCheck.STICK_RIGHT


## The upgrade the selected Workbench row builds when it can be built now,
## in the first round and while nothing was built yet; "" otherwise.
func _buildable() -> String:
	if built != "" or _cycle != 0 or _hub.stations.ids[_station] != HubCraftTree.STATION:
		return ""
	var action: Dictionary = _hub.text.selected()
	if str(action.get("action", "")) != HubText.ACTION_CRAFT:
		return ""
	var id: String = action["id"]
	return id if HubCraftTree.state(_hub.text.model, id) == HubCraftTree.READY else ""


## One frame of the scene with `buttons` and `stick` held. In the scene tree
## the stations move their screens themselves; outside it (the unit tests) they
## are moved here, so a screen still comes forward.
func _fly(buttons: Dictionary, stick: Vector2) -> void:
	AcceptanceCraftAndFitCheck._frame(_main, buttons, stick)
	if not _hub.stations.is_inside_tree():
		_hub.stations.advance(FRAME)


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
