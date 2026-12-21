extends RefCounted

## The m6 `dock_scene` step (#1826, CRW-2, CMF-8, decision record 0005): after
## the replay a lost run opens the hub; the room stays fully covered under the
## docking scene while the stations' walk runs and for at least the scene's
## `min_seconds`, then fades in with the scene gone and stays still for the
## watch after it (#2623). The bay's doors, clamps and cradle must be drawn
## while the scene plays and end in place (#2653). Headless, the screenshots
## are noted as skipped and never fail the step; with a stand-in for the
## renderer, each picture shows the scene as it stands when taken (#2722).
## The other stand-ins below are arrivals with a blip, which the watch must fail.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "dock_scene"
## The idle replay, the destroyed screen's fade, the restart and the arrival.
const FRAME_LIMIT: int = 20000
const DOCK_CHECK: GDScript = preload("res://acceptance/checks/dock_scene_check.gd")
const BayStandIn: GDScript = preload("res://tests/dock_bay_stand_in.gd")
const BAD_DATA_PATH: String = "user://t2623_dock_scene.json"
## The still preset, and a walking one, whose opening walk once hopped the pilot (#2544).
const PRESETS: Array[int] = [1, 2]

var _quit_codes: Array[int] = []


## The hop as it was before #2544: it follows the stations the opening walk
## takes into use, so their hops are queued behind the arrival's cover.
class WalkFollowingHop extends HubHop:
	func follow(stations: HubStations, seconds: float) -> float:
		if stations.opening() and stations.in_use != "" and stations.in_use != _using:
			_take_into_use(stations.in_use)
			_using = stations.in_use
			return advance(seconds)
		return super.follow(stations, seconds)


## Runs `act` once, on frame `at_frame` after the clear one, as a blip nobody
## asked for would come.
class LateHop extends HubHop:
	var launch: HubLaunch = null
	var act: Callable
	var at_frame: int = 0
	var _clear_frames: int = 0

	func follow(stations: HubStations, seconds: float) -> float:
		if not stations.opening() and launch.alpha() <= 0.0:
			_clear_frames += 1
			if _clear_frames == at_frame:
				act.call()
		return super.follow(stations, seconds)


## A stand-in for the renderer (#2722): after each runner frame it draws the
## docking scene as it stands then, and a picture shows what it drew last, as
## a moved node reaches the GPU only when its frame ends.
class DrawnPoses extends RefCounted:
	var frames: AcceptanceFrameHook = AcceptanceFrameHook.new()
	var hub: HubWiring = null
	var drawn: Array = []
	## [what was drawn last, the scene as it stands] at each picture of the open base.
	var shots: Array[Array] = []

	func _init(p_hub: HubWiring) -> void:
		hub = p_hub
		frames.draws = true

	## Where every bay piece and the hangar stand in the scene.
	func pose() -> Array:
		var dock: DockScene = hub.launching.dock
		var places: Array = []
		if dock != null:
			for node: MeshInstance3D in dock.bay_pieces() + dock.hangar_pieces():
				places.append(AcceptanceDockPieces._in_scene(dock, node).origin.snappedf(0.0001))
		return places

	func draw(runner: AcceptanceRunner) -> void:
		if runner.checks != null and runner.checks.drawn == null:
			runner.checks.drawn = frames
		runner.screenshots.grab = grab
		drawn = pose()
		frames.frame_drawn()

	func grab() -> Variant:
		if hub.is_open():
			shots.append([drawn, pose()])
		return "a stand-in renderer"


func test_each_picture_shows_the_scene_as_it_stands_when_taken() -> String:
	for preset: int in PRESETS:
		var poses: Array[DrawnPoses] = []
		var runner: AcceptanceRunner = _run(preset, func(hub: HubWiring) -> void: poses.append(DrawnPoses.new(hub)),
			func(each: AcceptanceRunner) -> void: poses[0].draw(each))
		var passed: bool = not runner.reports.is_empty() and runner.reports[0].passed()
		var message: String = "\n".join(runner.messages)
		_done(runner)
		if not passed:
			return "preset %d failed: %s" % [preset, message]
		var shots: Array[Array] = poses[0].shots
		if shots.size() != AcceptanceDockArrival.SHOTS.size():
			return "preset %d: %d pictures of the base, not %d" % [preset, shots.size(), AcceptanceDockArrival.SHOTS.size()]
		for i: int in shots.size():
			if str(shots[i][0]) != str(shots[i][1]):
				return "preset %d: the %s picture shows the scene of an earlier frame" % [preset, AcceptanceDockArrival.SHOTS[i]]
		if preset == 2 and str(shots[0][1]) == str(shots[1][1]):
			return "preset 2: the scene stood still from the start to the middle, so nothing was tried"
	return ""


func test_the_step_passes_covering_the_room_for_the_scene_and_notes_the_screenshots() -> String:
	for preset: int in PRESETS:
		var problem: String = _passing_problem(preset)
		if problem != "":
			return "preset %d: %s" % [preset, problem]
	return ""


func test_a_hop_queued_during_the_opening_walk_fails_the_step() -> String:
	return _failing_problem(func(hub: HubWiring) -> void:
		_stand_in(hub, WalkFollowingHop.new(hub.hop.places)), "after the room cleared: ")


func test_a_hop_or_a_launch_after_the_room_is_clear_fails_the_step_naming_the_frame() -> String:
	# What happens, how many frames after the clear one, and the words that name
	# it: from #2544's 0.15 s to the last frame of the watch.
	var blips: Array[Array] = [
		[func(hub: HubWiring) -> void: hub.hop._rejoin = true, 11, "a hop runs"],
		[func(hub: HubWiring) -> void: hub.hop.walk.position += Vector2(0.5, 0.0), 108, "the pilot is at"],
		[func(hub: HubWiring) -> void: hub.launching.start(), 216, "a launch runs"],
	]
	for blip: Array in blips:
		var problem: String = _failing_problem(func(hub: HubWiring) -> void:
			var late: LateHop = LateHop.new(hub.hop.places)
			late.launch = hub.launching
			late.act = (blip[0] as Callable).bind(hub)
			late.at_frame = blip[1]
			_stand_in(hub, late), "%.2f s after the room cleared: %s" % [float(blip[1]) / 72.0, blip[2]])
		if problem != "":
			return "%s at frame %d: %s" % [blip[2], blip[1], problem]
	return ""


func test_a_lost_or_unshut_bay_door_fails_the_step_naming_it() -> String:
	var breaks: Array[Array] = [
		[func(hub: HubWiring) -> void: BayStandIn.remove(hub.launching.dock, "Bay door left"),
			"playing: bay_door 'Bay door left' is missing"],
		[func(hub: HubWiring) -> void: BayStandIn.stop_half_way(hub.launching.dock, "Bay door right"),
			"the last before the cover clears: bay_door 'Bay door right' ended 0.54 m from its place"],
	]
	for each: Array in breaks:
		var problem: String = _failing_problem(each[0], each[1])
		if problem != "":
			return "%s: %s" % [each[1], problem]
	return ""


func test_the_watch_is_three_seconds_from_data_and_a_bad_value_is_named() -> String:
	if DOCK_CHECK.load_watch_seconds() != 3.0:
		return "the shipped watch is %s, not 3 s" % DOCK_CHECK.load_watch_seconds()
	var problem: String = ""
	for text: String in ["{}", "{\"watch_seconds\": 0}", "{\"watch_seconds\": \"3\"}"]:
		var file: FileAccess = FileAccess.open(BAD_DATA_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var read: Variant = DOCK_CHECK.load_watch_seconds(BAD_DATA_PATH)
		if not read is String or not (read as String).contains("watch_seconds"):
			problem = "%s was read as %s" % [text, read]
	DirAccess.remove_absolute(BAD_DATA_PATH)
	return problem


## Puts `hop` in place of `hub`'s own, with its walk.
static func _stand_in(hub: HubWiring, hop: HubHop) -> void:
	hop.walk = hub.hop.walk
	hub.hop = hop


## Runs the step on the walking preset with `change` made to the hub; "" when
## it fails with a message naming a frame and holding `words`.
func _failing_problem(change: Callable, words: String) -> String:
	var runner: AcceptanceRunner = _run(2, change)
	var message: String = "\n".join(runner.messages)
	var passed: bool = runner.reports.is_empty() or runner.reports[0].passed()
	_done(runner)
	if passed:
		return "the step passed: %s" % message
	return "" if message.contains("frame ") and message.contains(words) else "failed for another reason: %s" % message


func _passing_problem(preset: int) -> String:
	var runner: AcceptanceRunner = _run(preset)
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var least: float = float(DockScene.load_file()["min_seconds"])
		if float(measured.get("covered_seconds", 0.0)) < least - 0.02:
			problem = "the room was covered for %s s, under %.1f s" % [measured.get("covered_seconds"), least]
		elif int(measured.get("bay_pieces", 0)) < DockScenePieces.REQUIRED_ROLES.size():
			problem = "too few bay pieces were looked for: %s" % measured
		elif float(measured.get("shut_cover", 0.0)) < 1.0:
			problem = "the shut picture was not taken under the full cover: %s" % measured
		elif int(measured.get("walk_frames", 0)) < 1:
			problem = "no frame of the stations' walk was seen: %s" % measured
		for what: String in AcceptanceDockArrival.SHOTS:
			var key: String = "screenshot_%s" % what
			var shot: String = str(measured.get(key, ""))
			if problem == "" and not measured.has(key):
				problem = "no %s picture was noted: %s" % [what, measured]
			if problem == "" and DisplayServer.get_name() == "headless" and not shot.begins_with("skipped"):
				problem = "a headless run claims a screenshot: %s %s" % [key, shot]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	_done(runner)
	return problem


func _on_quit(code: int) -> void:
	_quit_codes.append(code)


## Runs the shipped step on `preset`, with `change` made to the hub before it
## starts and `each_frame` called with the runner after every frame.
func _run(preset: int, change: Callable = Callable(), each_frame: Callable = Callable()) -> AcceptanceRunner:
	_quit_codes.clear()
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			found.preset = preset
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	if change.is_valid():
		change.call(main.get("hub") as HubWiring)
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		if each_frame.is_valid():
			each_frame.call(runner)
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
