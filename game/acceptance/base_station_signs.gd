class_name BaseStationSigns
extends RefCounted

## The frame work of the `station_signs` check (#1713, CRW-2, GFX-2, DEV-7):
## with the home base open and its arrival fade clear, it takes every station
## into use in turn, waits a few drawn frames for its screen to settle
## forward, and looks at it: no other station's name sign may draw over it
## (`HubStationSigns`: hidden, and every word on the other screens depth
## tested), its own sign is hidden because its panel names it, and every line
## of its item card keeps to the card box (`HubListMeasure.card_text_problem`).
## A screenshot of each open station is saved, its neighbours' signs in view,
## from a frame the renderer really drew (none on a headless display).
##
## The profile and fitting are scratch files; the pilot's own are never touched.

const PROFILE_FILE: String = "user://meltdown_acceptance_station_signs_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_station_signs_fitting.json"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
## Drawn frames to wait after a station is taken into use, so the screenshot
## shows where the screen has settled.
const SETTLE_FRAMES: int = 3

## Why the work could not be done, or "".
var error: String = ""
var done: bool = false
## Each station looked at: {"id", "problem" ("" when right), "screenshot"}.
var looked: Array[Dictionary] = []

var _main: Node
var _hub: HubWiring
var _hook: AcceptanceFrameHook
var _runner: AcceptanceRunner
var _step_id: String = ""
var _index: int = 0
var _frames: int = 0


## Opens the hub in the runner's scene on scratch files and starts looking.
static func start(runner: AcceptanceRunner, step_id: String, hook: AcceptanceFrameHook) -> BaseStationSigns:
	var work: BaseStationSigns = BaseStationSigns.new()
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return work._fail("the scene flies no run")
	work._main = main
	work._hub = hub
	work._hook = hook
	work._runner = runner
	work._step_id = step_id
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	hook.on_end(func() -> void: work.cleanup())  # Also holds the work until the step ends.
	if not hub.open_for(level_start.run) or hub.stations == null or not hub.stations.has_stations():
		return work._fail("the hub did not open on its stations")
	var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
	if arrival != "":
		return work._fail(arrival)
	work._open_next()
	return work


## What is wrong with the base while station `id` is in use, or "".
static func problem_for(stations: HubStations, id: String, template: Dictionary) -> String:
	if stations.in_use != id:
		return "%s is not in use" % id
	var own: Label3D = stations.signs.sign_of(id)
	if own == null:
		return "%s has no name sign" % id
	if own.is_visible_in_tree():
		return "with %s open, its own sign names it a second time" % id
	for other: String in stations.ids:
		if other == id:
			continue
		var sign: Label3D = stations.signs.sign_of(other)
		if sign != null and sign.is_visible_in_tree():
			return "with %s open, the sign over %s is shown" % [id, other]
		for found: Node in stations.screen(other).find_children("*", "Label3D", true, false):
			if (found as Label3D).no_depth_test and (found as Label3D).is_visible_in_tree():
				return "with %s open, %s on %s's screen draws through it" % [id, found.name, other]
	for found: Node in stations.screen(id).find_children("*", "HubItemCardView", true, false):
		var card_problem: String = HubListMeasure.card_text_problem(found as HubItemCardView, template)
		if card_problem != "":
			return "%s: %s" % [id, card_problem]
	return ""


## Closes the hub and removes the scratch files.
func cleanup() -> void:
	if _hub != null and _hub.is_open():
		_hub.close()
	_main = null
	_hub = null
	_hook = null  # The hook holds this work in its results; let go of it in turn.
	_runner = null
	_remove_scratch()


func _fail(why: String) -> BaseStationSigns:
	error = why
	done = true
	return self


func _open_next() -> void:
	var ids: Array[String] = _hub.stations.ids
	if _index >= ids.size():
		done = true
		return
	if not AcceptanceCraftAndFitCheck.choose_station(_main, _hub, ids[_index]):
		_fail("the stick and A did not take %s into use" % ids[_index])
		return
	_hub.stations.advance(HubStations.SETTLE_SECONDS)
	_frames = 0
	_hook.next_drawn_frame(_settled)


func _settled(_drawn: bool, _at_usec: int) -> void:
	if _hub == null:
		return
	_frames += 1
	if _frames < SETTLE_FRAMES:
		_hook.next_drawn_frame(_settled)
		return
	var id: String = _hub.stations.ids[_index]
	looked.append({"id": id, "problem": problem_for(_hub.stations, id, HubStationTemplate.load_file()),
		"screenshot": _screenshot(id)})
	_index += 1
	_open_next()


## Saves what the renderer last drew; nothing is forced, as the frame hook asks.
func _screenshot(id: String) -> String:
	if not _hook.draws:
		return "skipped: headless display, nothing is drawn"
	var got: Variant = _runner.screenshots.grab.call() if _runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped: %s" % str(got)
	var folder: String = _runner.screenshots.dir.path_join("station_signs")
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s_%s.png" % [_step_id, id])
	var saved: Error = (got as Image).save_png(path)
	return path if saved == OK else "skipped: cannot write %s: %s" % [path, error_string(saved)]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
