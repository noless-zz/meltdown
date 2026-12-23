extends RefCounted

## The m6 `base_ship` step (#1770, GFX-2, CRW-2, decision record 0005): a lost
## run opens the hub, the cradle ship wears the canopy of the cockpit flown,
## and in every cockpit style the whole ship is in view from the seat, with a
## picture from the seat and one from beside the cradle per style. Headless,
## the pictures are noted as skipped and never fail the step.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "base_ship"
const CHECK: GDScript = preload("res://acceptance/checks/base_ship_check.gd")
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
## Builds the scene on a run with scratch files, for a base opened without the runner.
const ARRIVAL_TEST: GDScript = preload("res://tests/test_hub_room_arrival.gd")
## The idle replay, the destroyed screen's fade and the restart.
const FRAME_LIMIT: int = 20000


func test_the_step_passes_in_every_style_and_notes_its_pictures() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var widest: Dictionary = measured.get("widest_deg", {})
		for file: String in CHECK.cockpit_files():
			var style: String = HubRoomShip.style_of(file)
			if problem == "" and not widest.has(style):
				problem = "no view measured for the %s canopy: %s" % [style, measured]
			for place: String in ["seat", "cradle"]:
				var got: String = str(measured.get("screenshot_%s_%s" % [style, place], ""))
				if problem == "" and DisplayServer.get_name() == "headless" and not got.begins_with("skipped"):
					problem = "a headless run claims a %s %s screenshot: %s" % [style, place, got]
				elif problem == "" and DisplayServer.get_name() != "headless" and not (got.begins_with("skipped")
						or got.ends_with("%s_%s_%s.png" % [STEP_ID, style, place])):
					problem = "the %s %s screenshot was saved under another name: %s" % [style, place, got]
		var hub: HubWiring = runner.main.get("hub") as HubWiring
		if problem == "" and hub.is_open():
			problem = "the check left the hub open"
		if problem == "" and hub.room.ship().canopy_style() != measured.get("flown_style", ""):
			problem = "the check left the %s canopy on, not the flown %s" % [hub.room.ship().canopy_style(), measured.get("flown_style")]
	_done(runner)
	return problem


func test_a_room_without_a_ship_fails() -> String:
	var room: HubRoom = HubRoom.new()
	var ship: ShipModel = room.ship()
	room.remove_child(ship)
	ship.free()
	var said: String = CHECK.flown_problem(room, "", {})
	room.free()
	return "" if said.contains("no ship") else "a room with no ship gave \"%s\"" % said


## The rig hands its cockpit to the cradle ship on every frame (#2834).
func test_a_style_stays_on_the_ship_over_the_frames_drawn_before_its_picture() -> String:
	var scene: RefCounted = ARRIVAL_TEST.new()
	var main: Node = scene.call("_run_main")
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	base.runner = AcceptanceRunner.new()
	base.runner.main = main
	base.hub = main.get("hub") as HubWiring
	var problem: String = "" if base.hub.open_for((main.get("level_start") as LevelStart).run) else "the hub did not open"
	for file: String in CHECK.cockpit_files():
		if problem != "":
			break
		CHECK._wear(base, file)
		for i: int in AcceptanceDrawnBase.SETTLE_FRAMES:
			ROOM_CHECK._frame(main, {})
		var worn: String = base.hub.room.ship().canopy_style()
		if worn != HubRoomShip.style_of(file):
			problem = "after the %s canopy was put on, a frame gave back the %s one" % [HubRoomShip.style_of(file), worn]
	base.hub.close()
	base.runner.free()
	main.free()
	scene.call("_clean")
	return problem


func _run() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
