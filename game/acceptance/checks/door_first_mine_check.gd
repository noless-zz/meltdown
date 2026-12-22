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
## counting a second run. A picture of the door from its spot, taken once it has been
## drawn (`AcceptanceDrawnBase`, #2834), is saved as `<step id>_door.png` (skipped on a headless display, never failing the
## step). It moves the run on, so it is the step's last check. Picking a card is
## `door_three_shafts`.

const CHECK: String = "door_first_mine"
const LAUNCH_CHECK: GDScript = preload("res://acceptance/checks/base_launch_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin_lost(CHECK, runner, frames)
	base.run(frames, [base.lose_run, _go_to_door.bind(base), LAUNCH_CHECK.shoot_door.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var verdict: Array = AcceptanceDrawnBase.judge(CHECK, runner, measurements)
	return verdict if verdict[0] != AcceptanceReport.RESULT_PASS else _launch(runner.main, measurements)


static func _go_to_door(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var run: RunWiring = (main.get("level_start") as LevelStart).run
	var measurements: Dictionary = base.measured
	if hub.stations == null or hub.stations.door == null:
		return "the base has no hangar door panel"
	var mine: HubFirstMine = hub.text.model.first_mine
	measurements["offer"] = mine.offer
	if mine.offer.size() != 3 or mine.offer != run.state.first_offer():
		return "the door offers %s, the run %s" % [mine.offer, run.state.first_offer()]
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "launch"):
		return "the stick and A did not take the launch station into use"
	if LAUNCH_CHECK._standing_at(hub) != HubDoorPanel.PROP:
		return "the Launch station stands the pilot at %s" % LAUNCH_CHECK._standing_at(hub)
	hub.stations.redraw()
	var door: HubDoorPanel = hub.stations.door
	measurements["seeded"] = mine.seeded
	var heading: String = _heading(door)
	measurements["door_heading"] = heading
	for kind: String in mine.offer:
		if heading.contains(HubDoor.short_name(str(run.shafts.labels[kind]))):
			return "the first mine's heading repeats its cards: \"%s\"" % heading
	if HubDoorAim.choices(door).has(HubDoor.FIRST_MINE):
		return "the first mine's heading can be pressed"
	return door.problem(hub.room, LAUNCH_CHECK._eye(hub))


## With no card picked, the aim on Launch and A at the door: [result, message].
static func _launch(main: Node, measurements: Dictionary) -> Array:
	var hub: HubWiring = main.get("hub") as HubWiring
	var run: RunWiring = (main.get("level_start") as LevelStart).run
	var door: HubDoorPanel = hub.stations.door
	var mine: HubFirstMine = hub.text.model.first_mine
	var want: String = mine.seeded
	var run_seed: int = run.state.plan.run_seed
	var started: int = run.profile.stats.runs_started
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
