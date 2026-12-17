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
## Launch station into use, which hops the pilot to the hangar door, and A on
## the first mine twice picks the second of the three shafts the run offers
## for its first level. The door must name it with its label, and its risk and
## reward lines must stand on its card (#2566: the first mine's note no longer
## repeats the picked card's lines, which ran past the door), and a frame of the door from its spot is saved as
## `<step id>_door.png` (skipped on a headless display, never failing the
## step). A on Launch must then fly that shaft into level 1 on the same run
## seed, without counting a second run. It moves the run on, so it is the
## step's last check.

const CHECK: String = "door_first_mine"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const LAUNCH_CHECK: GDScript = preload("res://acceptance/checks/base_launch_check.gd")
const LAUNCH: Dictionary = {"action": HubText.ACTION_LAUNCH}
const PICK: Dictionary = {"action": HubFirstMine.ACTION}
## The offer's index the step picks: the second of the three.
const PICKED: int = 1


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
	for i: int in PICKED + 1:
		if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, PICK):
			return [AcceptanceReport.RESULT_FAIL, "no first mine to press at the door: %s" % [hub.stations.texts()]]
	var want: String = mine.offer[PICKED]
	measurements["picked"] = mine.pick
	if mine.pick != want:
		return [AcceptanceReport.RESULT_FAIL, "two presses picked %s, not %s" % [mine.pick, want]]
	hub.stations.redraw()
	var door: HubDoorPanel = hub.stations.door
	var label: String = str(run.shafts.labels[want])
	var notes: String = str((door.button(HubDoor.FIRST_MINE).get_node(HubDoorPanel.NOTE) as Label3D).text)
	measurements["door_notes"] = notes
	var lines: String = ShaftPanelLook.detail_line(ShaftPanelLook.load_file(), run.shafts.risks[want],
		run.shafts.rewards[want])
	var card: PackedStringArray = door.cards().texts(HubDoor.card_id(PICKED)) if door.cards() != null \
		else PackedStringArray()
	if not door.is_selected(HubDoor.FIRST_MINE) or not notes.contains(label) or card.size() < 2 or card[1] != lines:
		return [AcceptanceReport.RESULT_FAIL, "the door's first mine reads \"%s\", its card %s, framed %s" % [notes,
			card, door.is_selected(HubDoor.FIRST_MINE)]]
	var eye: Vector3 = LAUNCH_CHECK._eye(hub)
	var problem: String = door.problem(hub.room, eye)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	measurements["screenshot_door"] = LAYOUT_CHECK._view(runner, hub.room, "%s_door" % step_id, eye,
		HubScreenMeasure.in_space_of(door, hub.room).origin)
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, LAUNCH):
		return [AcceptanceReport.RESULT_FAIL, "no Launch at the door: %s" % [hub.stations.texts()]]
	if hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "A on Launch at the door did not leave the base: %s" % hub.reason_text()]
	measurements["flown"] = run.state.first_shaft() if run.active() else ""
	if not run.active() or run.state.first_shaft() != want or run.state.plan.run_seed != run_seed:
		return [AcceptanceReport.RESULT_FAIL, "the launch flies %s on seed %s, not %s on %d" % [measurements["flown"],
			run.state.plan.run_seed if run.active() else 0, want, run_seed]]
	if run.profile.stats.runs_started != started:
		return [AcceptanceReport.RESULT_FAIL, "the pick counted a second run: %d started, was %d" %
			[run.profile.stats.runs_started, started]]
	return [AcceptanceReport.RESULT_PASS, "the door offered %s; two presses picked %s and Launch flew it on seed %d" %
		[mine.offer, want, run_seed]]
