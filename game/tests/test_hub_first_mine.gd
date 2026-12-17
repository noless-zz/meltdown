extends RefCounted

## The hangar door's first-mine button (#1920, part 2 of #1837; RUN-1, RUN-8,
## CRF-7, CRW-2, ARC-3, MP-2): selectable at the Launch station under Launch,
## each press steps through the three shafts the run offers for level 1, each
## shown with its label, risk and reward in the shaft panel's words and data.
## Launching hands the pick, or none, to `RunWiring.start` (#1837's entry
## point) without counting a second run; no pick flies the seeded default, and
## the door names it once Launch is pressed. The pick changes no run before it.

const LaunchAsk: GDScript = preload("res://tests/test_hub_launch_ask.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const RUN_SEED: int = 12345
const LAUNCH: Dictionary = {"action": HubText.ACTION_LAUNCH}
const PICK: Dictionary = {"action": HubFirstMine.ACTION}


static func _shafts() -> ShaftOffer:
	return ShaftOffer.build(FileAccess.get_file_as_string(RunWiring.SHAFTS_FILE))


static func _run(run_seed: int = RUN_SEED) -> RunWiring:
	return RunWiring.new(run_seed, null, func() -> int: return run_seed + 1)


## A hub text at the Launch station on `run`'s first offer and the shipped shafts.
static func _hub(run: RunWiring) -> HubText:
	var hub: HubText = LaunchAsk._station(null)
	hub.model.shafts = run.shafts
	hub.model.first_mine = HubFirstMine.of(run.state)
	hub.move(0)
	return hub


static func _mine(hub: HubText) -> Dictionary:
	for button: Dictionary in hub.door():
		if button["id"] == HubDoor.FIRST_MINE:
			return button
	return {}


## Selects the first mine at the station and presses it `times` times.
static func _press(hub: HubText, times: int) -> String:
	for i: int in times:
		if not LaunchAsk._select(hub, PICK):
			return "the Launch station has no first-mine row: %s" % [LaunchAsk._actions(hub)]
		var reason: String = hub.press()
		if reason != "":
			return reason
	return ""


func test_the_pick_holds_the_runs_first_offer_and_its_seeded_shaft() -> String:
	var run: RunWiring = _run()
	var mine: HubFirstMine = HubFirstMine.of(run.state)
	if mine.offer != run.state.first_offer() or mine.offer.size() != 3:
		return "the pick offers %s, the run %s" % [mine.offer, run.state.first_offer()]
	if mine.seeded != run.state.plan.default_first(run.shafts) or mine.pick != "" or mine.shown() != "":
		return "seeded %s (plan %s), pick \"%s\", shown \"%s\"" % [mine.seeded,
			run.state.plan.default_first(run.shafts), mine.pick, mine.shown()]
	return ""


func test_each_press_steps_through_the_three_and_back_to_none() -> String:
	var mine: HubFirstMine = HubFirstMine.of(_run().state)
	var seen: Array[String] = []
	for i: int in 4:
		mine.step()
		seen.append(mine.pick)
	var want: Array[String] = [mine.offer[0], mine.offer[1], mine.offer[2], ""]
	if seen != want:
		return "the presses picked %s, not %s" % [seen, want]
	return ""


func test_no_offer_leaves_the_first_mine_read_only() -> String:
	var run: RunWiring = _run()
	for state: RunState in [null, RunState.new(run.state.plan, run.shafts, null, RunState.NO_FIRST_SHAFT),
			RunState.new(run.state.plan)]:
		var mine: HubFirstMine = HubFirstMine.of(state)
		mine.step()
		if mine.can_pick() or mine.pick != "":
			return "a run with no first offer can pick %s" % [mine.offer]
	var past: RunState = RunState.new(run.state.plan, run.shafts)
	past.level_index = 1
	if HubFirstMine.of(past).can_pick():
		return "a run past its first level can pick its first shaft"
	return ""


func test_the_station_row_sits_under_launch_and_the_door_button_is_selectable() -> String:
	var hub: HubText = _hub(_run())
	var actions: Array[Dictionary] = LaunchAsk._actions(hub)
	if actions.slice(0, 2) != [LAUNCH, PICK]:  # The door's card rows follow (#2546, test_hub_door_cards.gd).
		return "the Launch station acts %s" % [actions]
	if not LaunchAsk._select(hub, PICK):
		return "the first mine cannot be selected"
	var mine: Dictionary = _mine(hub)
	if not mine["selectable"] or not mine["selected"] or mine["main"] or mine["action"] != PICK:
		return "the first mine's button is %s" % mine
	var words: HubWords = LaunchAsk._words()
	if mine["text"] != words.row("first_mine_none_row") or str(mine["kind"]) != "":
		return "with nothing picked the button reads %s (%s)" % [mine["text"], mine["kind"]]
	for kind: String in hub.model.first_mine.offer:
		if not str(mine["notes"][0]).contains(HubDoor.short_name(str(hub.model.shafts.labels[kind]))):
			return "the note %s does not name %s" % [mine["notes"], kind]
	return ""


func test_each_pick_shows_its_label_risk_and_reward_as_the_shaft_panel_does() -> String:
	var hub: HubText = _hub(_run())
	var offer: Array[String] = hub.model.first_mine.offer
	var panel: ShaftPanelModel = ShaftPanelModel.build(offer, hub.model.shafts, ShaftPanelLook.load_file())
	var words: HubWords = LaunchAsk._words()
	for i: int in offer.size():
		var problem: String = _press(hub, 1)
		if problem != "":
			return problem
		var mine: Dictionary = _mine(hub)
		var kind: String = offer[i]
		if mine["kind"] != kind or hub.model.first_mine.pick != kind or not mine["selected"]:
			return "press %d shows %s, picked %s" % [i + 1, mine["kind"], hub.model.first_mine.pick]
		if mine["text"] != words.row("first_mine_pick_row", {"shaft": HubDoor.short_name(panel.labels[i])}):
			return "press %d reads %s" % [i + 1, mine["text"]]
		if hub.note() != panel.labels[i] or mine["notes"] != [panel.labels[i]]:
			return "press %d notes %s / %s, the panel's label %s" % [i + 1, hub.note(), mine["notes"], panel.labels[i]]
		var lines: Array[String] = HubDoorPanel.notes_of(mine, ShaftPanelLook.load_file())
		if lines != [panel.labels[i], panel.details[i]]:
			return "the door words %s as %s, the shaft panel as %s" % [kind, lines, panel.details[i]]
		if mine["risk"] != hub.model.shafts.risks[kind] or mine["reward"] != hub.model.shafts.rewards[kind]:
			return "the button carries %s %s for %s" % [mine["risk"], mine["reward"], kind]
	return ""


func test_each_of_the_three_reaches_the_run_start_counted_once() -> String:
	for i: int in 3:
		var run: RunWiring = _run()
		var hub: HubText = _hub(run)
		var started: int = run.profile.stats.runs_started
		var problem: String = _press(hub, i + 1)
		if problem != "":
			return problem
		var want: String = hub.model.first_mine.offer[i]
		var shafts: ShaftOffer = run.shafts
		var plan: RunPlan = run.state.plan
		if run.state.first_shaft() != plan.default_first(shafts):
			return "picking at the door changed the run before the launch"
		HubLaunch.start_run(run, hub.model.first_mine)
		if run.state.first_shaft() != want or run.state.plan.run_seed != RUN_SEED:
			return "pick %d flies %s on seed %d, not %s" % [i + 1, run.state.first_shaft(), run.state.plan.run_seed, want]
		if run.state.current_level_seed() != plan.level_seed_through(0, shafts, want):
			return "pick %d flies level seed %d" % [i + 1, run.state.current_level_seed()]
		if run.profile.stats.runs_started != started:
			return "the door's pick counted another run: %d, was %d" % [run.profile.stats.runs_started, started]
	return ""


func test_no_pick_flies_the_seeded_shaft_and_the_door_names_it_at_launch() -> String:
	var run: RunWiring = _run()
	var hub: HubText = _hub(run)
	var seeded: String = run.state.plan.default_first(run.shafts)
	if not LaunchAsk._select(hub, LAUNCH) or hub.press() != "" or hub.launched.is_empty():
		return "Launch did not launch"
	var mine: Dictionary = _mine(hub)
	var label: String = str(run.shafts.labels[seeded])
	if mine["kind"] != seeded or mine["notes"] != [label, LaunchAsk._words().row("first_mine_seeded_note")]:
		return "launching with no pick the door shows %s %s, the seed took %s" % [mine["kind"], mine["notes"], seeded]
	HubLaunch.start_run(run, hub.model.first_mine)
	if run.state.first_shaft() != seeded or hub.model.first_mine.pick != "":
		return "no pick flies %s, not the seeded %s" % [run.state.first_shaft(), seeded]
	return ""


func test_a_picked_then_stepped_back_to_none_flies_the_seeded_shaft() -> String:
	var run: RunWiring = _run()
	var hub: HubText = _hub(run)
	var problem: String = _press(hub, 4)
	if problem != "":
		return problem
	HubLaunch.start_run(run, hub.model.first_mine)
	if run.state.first_shaft() != run.state.plan.default_first(run.shafts):
		return "back at none the run flies %s" % run.state.first_shaft()
	return ""


## Through the hub wiring as the game launches: the hub opens on a lost run,
## the pick is pressed, and Launch flies the picked shaft once the fade is dark.
func test_the_hub_launch_flies_the_picked_shaft() -> String:
	var hub: HubWiring = HubWiring.new()
	var level_start: LevelStart = LevelStart.new()
	level_start.run = _run()
	var config: HubConfig = HubConfig.load_shipped()
	var result: String = ""
	if not hub.open_for(level_start.run, config):
		result = "the hub did not open"
	level_start.run.saves = null
	hub.level_start = level_start
	if result == "":
		hub.text.choose_station("launch")
		result = _press(hub.text, 2)
	var want: String = hub.text.model.first_mine.offer[1] if result == "" else ""
	if result == "":
		hub.launch()
		if level_start.run.state.first_shaft() != want or hub.is_open():
			result = "the hub's launch flies %s, not %s" % [level_start.run.state.first_shaft(), want]
		elif level_start.source != level_start.run.level_source():
			result = "the level flown is %s, the run's %s" % [level_start.source, level_start.run.level_source()]
	if hub.panel != null:
		hub.panel.free()
	return result


func test_the_door_panel_draws_three_notes_inside_the_door() -> String:
	var hub: HubText = Stations._hub(Profile.new())
	var run: RunWiring = _run()
	hub.model.shafts = run.shafts
	hub.model.first_mine = HubFirstMine.of(run.state)
	hub.model.set_waiting(LaunchAsk._save())
	var stations: HubStations = Stations._open(hub)
	var panel: HubDoorPanel = stations.door
	var room: HubRoom = stations.room()
	var result: String = ""
	Stations._use(stations, "launch")
	for i: int in 3:
		LaunchAsk._select(hub, PICK)  # Not the last row since the door's cards (#2546).
		hub.press()
		stations.redraw()
	if panel.ids() != [HubDoor.RESUME, HubDoor.LAUNCH, HubDoor.FIRST_MINE]:
		result = "the panel draws %s" % [panel.ids()]
	elif hub.model.first_mine.pick != hub.model.first_mine.offer[2]:
		result = "three presses picked %s" % hub.model.first_mine.pick
	elif not panel.is_selected(HubDoor.FIRST_MINE):
		result = "the picked first mine is not framed"
	else:
		var places: HubPlaces = HubPlaces.load_for(room.spec)
		var spot: Vector2 = places.places[places.index_of("launch")]["spot"]
		result = panel.problem(room, Vector3(spot.x, 0.0, spot.y))
	Stations._free(stations)
	return result
