extends RefCounted

## The `door_first_mine` check (#1920, part 2 of #1837; RUN-1, CRW-2, MP-2,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/base.json`:
##
##     {"id": "door_first_mine", "run": 12345, "preset": 2, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "door_first_mine"]}
##
## After the replay the ship is lost and restart pressed, opening the base on
## the next run as `hub_room` does. Scripted controller values go through the
## scene's own `apply_controls` and `advance_frame`: the stick and A take the
## Launch station into use, which hops the pilot to the hangar door. The first
## mine is a heading there (#2752): it repeats none of its cards' names, and
## neither the stick nor the aim selects it. The aim on Launch and A, with no
## card picked, must then name the shaft the run's seed takes on the door while
## the launch fades, and fly it into level 1 on the same run seed, without
## counting a second run. A frame of the door from its spot is saved as
## `<step id>_door.png` (skipped on a headless display, never failing the
## step). It moves the run on, so it is the step's last check. Picking a card is
## `door_three_shafts`.

const CHECK: String = "door_first_mine"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const LAUNCH_CHECK: GDScript = preload("res://acceptance/checks/base_launch_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var verdict: Array = ROOM_CHECK.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		verdict = _pick_and_launch(runner, step.id, hub, level_start.run, measurements)
	if hub.is_open():
		hub.close()
	return verdict


static func _pick_and_launch(runner: AcceptanceRunner, step_id: String, hub: HubWiring, run: RunWiring,
		measurements: Dictionary) -> Array:
	var main: Node = runner.main
	if hub.stations == null or hub.stations.door == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no hangar door panel"]
	var mine: HubFirstMine = hub.text.model.first_mine
	measurements["offer"] = mine.offer
	if mine.offer.size() != 3 or mine.offer != run.state.first_offer():
		return [AcceptanceReport.RESULT_FAIL, "the door offers %s, the run %s" % [mine.offer, run.state.first_offer()]]
	var run_seed: int = run.state.plan.run_seed
	var started: int = run.profile.stats.runs_started
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "launch"):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the launch station into use"]
	if LAUNCH_CHECK._standing_at(hub) != HubDoorPanel.PROP:
		return [AcceptanceReport.RESULT_FAIL, "the Launch station stands the pilot at %s" % LAUNCH_CHECK._standing_at(hub)]
	hub.stations.redraw()
	var door: HubDoorPanel = hub.stations.door
	var want: String = mine.seeded
	measurements["seeded"] = want
	var heading: String = _heading(door)
	measurements["door_heading"] = heading
	for kind: String in mine.offer:
		if heading.contains(HubDoor.short_name(str(run.shafts.labels[kind]))):
			return [AcceptanceReport.RESULT_FAIL, "the first mine's heading repeats its cards: \"%s\"" % heading]
	if HubDoorAim.choices(door).has(HubDoor.FIRST_MINE):
		return [AcceptanceReport.RESULT_FAIL, "the first mine's heading can be pressed"]
	var eye: Vector3 = LAUNCH_CHECK._eye(hub)
	var problem: String = door.problem(hub.room, eye)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	measurements["screenshot_door"] = LAYOUT_CHECK._view(runner, hub.room, "%s_door" % step_id, eye,
		HubScreenMeasure.in_space_of(door, hub.room).origin)
	if not AcceptanceDoorPick.press(main, hub, HubDoor.LAUNCH, false):
		return [AcceptanceReport.RESULT_FAIL, "the aim found no Launch on the door: %s" % hub.text.selected()]
	measurements["door_fading"] = _heading(door)
	if not _heading(door).contains(HubDoor.short_name(str(run.shafts.labels[want]))):
		return [AcceptanceReport.RESULT_FAIL, "as the launch fades the door says \"%s\", the seed took %s" %
			[_heading(door), want]]
	AcceptanceBaseWalk._finish_launch(main, hub)
	if hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "A on Launch at the door did not leave the base: %s" % hub.reason_text()]
	measurements["flown"] = run.state.first_shaft() if run.active() else ""
	if not run.active() or run.state.first_shaft() != want or run.state.plan.run_seed != run_seed:
		return [AcceptanceReport.RESULT_FAIL, "the launch flies %s on seed %s, not %s on %d" % [measurements["flown"],
			run.state.plan.run_seed if run.active() else 0, want, run_seed]]
	if run.profile.stats.runs_started != started:
		return [AcceptanceReport.RESULT_FAIL, "the launch counted a second run: %d started, was %d" %
			[run.profile.stats.runs_started, started]]
	return [AcceptanceReport.RESULT_PASS, "the door offered %s; Launch without a card named and flew the seed's %s on seed %d" %
		[mine.offer, want, run_seed]]


## What the first mine's heading says: its title, then its note.
static func _heading(door: HubDoorPanel) -> String:
	var mine: Node3D = door.button(HubDoor.FIRST_MINE)
	return "%s\n%s" % [(mine.get_node(HubDoorPanel.TITLE) as Label3D).text, (mine.get_node(HubDoorPanel.NOTE) as Label3D).text]
