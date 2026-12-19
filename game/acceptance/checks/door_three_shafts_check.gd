extends RefCounted

## The `door_three_shafts` check (#2546, part 6 of #2519; RUN-8, CRW-2, DEV-7,
## decision record 0005), lane-c's file under `acceptance/checks/`. In
## `suites/m6/story.json`:
##
##     {"id": "door_three_shafts", "run": 12345, "preset": 2, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "door_three_shafts"]}
##
## After the replay the ship is lost and restart pressed, opening the base on
## the next run as `hub_room` does. The stick and A take the Launch station
## into use, which hops the pilot to the hangar door. The door must show the
## three shafts the run offers for its first level as cards side by side, each
## with its short name and what it changes (#2566), and Random; a frame of
## the door from its spot is saved as `<step id>_door.png` (skipped on a
## headless display, never failing the step), with the stick moved down to the
## second card, which the door frames. The aim on that card and A (#2752) then
## fly its shaft into level 1 on the same run seed, without counting a second run. It moves the run on, so
## it is the step's last check.

const CHECK: String = "door_three_shafts"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const LAUNCH_CHECK: GDScript = preload("res://acceptance/checks/base_launch_check.gd")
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
		verdict = _pick_card(runner, step.id, hub, level_start.run, measurements)
	if hub.is_open():
		hub.close()
	return verdict


static func _pick_card(runner: AcceptanceRunner, step_id: String, hub: HubWiring, run: RunWiring,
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
	var cards: HubDoorCards = door.cards()
	if cards == null:
		return [AcceptanceReport.RESULT_FAIL, "the door shows no shaft cards"]
	var shown: Array[String] = []
	for i: int in 3:
		var texts: PackedStringArray = cards.texts(HubDoor.card_id(i))
		var kind: String = mine.offer[i]
		var name: String = HubDoor.short_name(str(run.shafts.labels[kind]))
		# The shaft panel card's words (#2566): its short name, then one line per change.
		var lines: String = ShaftPanelLook.detail_line(ShaftPanelLook.load_file(), run.shafts.risks[kind],
			run.shafts.rewards[kind])
		shown.append(" / ".join(texts))
		if texts.size() < 2 or texts[0] != name or texts[1] != lines:
			return [AcceptanceReport.RESULT_FAIL, "card %d reads %s, not \"%s\" with what it changes" % [i, texts, name]]
	measurements["door_cards"] = shown
	if cards.card(HubDoor.RANDOM) == null:
		return [AcceptanceReport.RESULT_FAIL, "the door shows no Random card"]
	var want: String = mine.offer[PICKED]
	if not _select(main, hub, HubDoor.fly_action(want)) or not cards.is_selected(HubDoor.card_id(PICKED)):
		return [AcceptanceReport.RESULT_FAIL, "the stick did not frame the second card: %s" % hub.text.selected()]
	var eye: Vector3 = LAUNCH_CHECK._eye(hub)
	var problem: String = door.problem(hub.room, eye)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	measurements["screenshot_door"] = LAYOUT_CHECK._view(runner, hub.room, "%s_door" % step_id, eye,
		HubScreenMeasure.in_space_of(door, hub.room).origin)
	if not AcceptanceDoorPick.press(main, hub, HubDoor.card_id(PICKED)):
		return [AcceptanceReport.RESULT_FAIL, "the aim found no second card on the door: %s" % hub.text.selected()]
	measurements["picked"] = mine.pick
	if hub.is_open():
		return [AcceptanceReport.RESULT_FAIL, "A on the second card did not leave the base: %s" % hub.reason_text()]
	measurements["flown"] = run.state.first_shaft() if run.active() else ""
	if not run.active() or run.state.first_shaft() != want or run.state.plan.run_seed != run_seed:
		return [AcceptanceReport.RESULT_FAIL, "the card flies %s on seed %s, not %s on %d" % [measurements["flown"],
			run.state.plan.run_seed if run.active() else 0, want, run_seed]]
	if run.profile.stats.runs_started != started:
		return [AcceptanceReport.RESULT_FAIL, "the card counted a second run: %d started, was %d" %
			[run.profile.stats.runs_started, started]]
	return [AcceptanceReport.RESULT_PASS, "the door showed %s side by side and Random; A on the second card flew %s on seed %d"
		% [mine.offer, want, run_seed]]


## Moves the stick from the top row down until the selected row does `want`,
## without pressing, and lets a frame draw it; false when no row does.
static func _select(main: Node, hub: HubWiring, want: Dictionary) -> bool:
	for i: int in AcceptanceBaseWalk.MAX_MOVES:
		var before: int = hub.text.selected_line()
		AcceptanceBaseWalk._tap(main, {}, AcceptanceBaseWalk.STICK_UP)
		if hub.text.selected_line() == before:
			break
	for i: int in AcceptanceBaseWalk.MAX_MOVES:
		if hub.text.selected() == want:
			AcceptanceBaseWalk._frame(main, {}, Vector2.ZERO)
			return true
		var line: int = hub.text.selected_line()
		AcceptanceBaseWalk._tap(main, {}, AcceptanceBaseWalk.STICK_DOWN)
		if hub.text.selected_line() == line:
			return false
	return false
