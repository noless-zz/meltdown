extends RefCounted

## The hangar door's first mine (#1920, part 2 of #1837; RUN-1, RUN-8, CRF-7,
## CRW-2, ARC-3, MP-2): a heading over the three shafts the run offers for
## level 1 (#2752). Launching hands the pick, or none, to `RunWiring.start`
## (#1837's entry point) without counting a second run; no pick flies the
## seeded default, and the door names it once Launch is pressed. The pick
## changes no run before it, and waits only for the confirm of the press that
## made it.

const LaunchAsk: GDScript = preload("res://tests/test_hub_launch_ask.gd")
const RUN_SEED: int = 12345
const LAUNCH: Dictionary = {"action": HubText.ACTION_LAUNCH}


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


## Selects the offered shaft `index`'s card at the station and presses it.
static func _press(hub: HubText, index: int) -> String:
	var action: Dictionary = HubDoor.fly_action(hub.model.first_mine.offer[index])
	if not LaunchAsk._select(hub, action):
		return "the Launch station has no row %s: %s" % [action, LaunchAsk._actions(hub)]
	return hub.press()


func test_the_pick_holds_the_runs_first_offer_and_its_seeded_shaft() -> String:
	var run: RunWiring = _run()
	var mine: HubFirstMine = HubFirstMine.of(run.state)
	if mine.offer != run.state.first_offer() or mine.offer.size() != 3:
		return "the pick offers %s, the run %s" % [mine.offer, run.state.first_offer()]
	if mine.seeded != run.state.plan.default_first(run.shafts) or mine.pick != "" or mine.shown() != "":
		return "seeded %s (plan %s), pick \"%s\", shown \"%s\"" % [mine.seeded,
			run.state.plan.default_first(run.shafts), mine.pick, mine.shown()]
	return ""


func test_choosing_takes_an_offered_shaft_or_none() -> String:
	var mine: HubFirstMine = HubFirstMine.of(_run().state)
	for kind: String in mine.offer + (["", "no_such_shaft"] as Array[String]):
		mine.choose(kind)
		if mine.pick != (kind if mine.offer.has(kind) else ""):
			return "choosing \"%s\" picked \"%s\"" % [kind, mine.pick]
	return ""


func test_no_offer_leaves_nothing_to_pick() -> String:
	var run: RunWiring = _run()
	for state: RunState in [null, RunState.new(run.state.plan, run.shafts, null, RunState.NO_FIRST_SHAFT),
			RunState.new(run.state.plan)]:
		var mine: HubFirstMine = HubFirstMine.of(state)
		mine.choose("steady")
		if mine.can_pick() or mine.pick != "":
			return "a run with no first offer can pick %s" % [mine.offer]
	var past: RunState = RunState.new(run.state.plan, run.shafts)
	past.level_index = 1
	if HubFirstMine.of(past).can_pick():
		return "a run past its first level can pick its first shaft"
	return ""


func test_the_first_mine_is_a_heading_that_repeats_no_card() -> String:
	var hub: HubText = _hub(_run())
	var mine: Dictionary = _mine(hub)
	if mine["selectable"] or mine["selected"] or mine["main"] or not (mine["action"] as Dictionary).is_empty():
		return "the first mine can be pressed: %s" % mine
	if mine["text"] != LaunchAsk._words().row("first_mine_none_row") or str(mine["kind"]) != "":
		return "with nothing picked the heading reads %s (%s)" % [mine["text"], mine["kind"]]
	if not (mine["notes"] as Array).is_empty():
		return "the heading still has lines under it: %s" % [mine["notes"]]
	return ""


func test_a_pick_waiting_for_the_confirm_is_named_by_the_heading_and_its_card() -> String:
	for i: int in 3:
		var hub: HubText = _hub(_run())
		hub.model.set_waiting(LaunchAsk._save())
		hub.move(0)
		var problem: String = _press(hub, i)
		if problem != "" or not hub.model.launch_asking:
			return "card %d did not ask: %s" % [i, problem]
		var mine: Dictionary = _mine(hub)
		var kind: String = hub.model.first_mine.offer[i]
		var shaft_name: String = HubDoor.short_name(str(hub.model.shafts.labels[kind]))
		if mine["text"] != LaunchAsk._words().row("first_mine_pick_row", {"shaft": shaft_name}) or mine["kind"] != kind:
			return "with %s picked the heading reads %s" % [kind, mine["text"]]
		if not (mine["notes"] as Array).is_empty():
			return "the heading repeats the card: %s" % [mine["notes"]]
		for j: int in 3:
			if mine["cards"][j]["picked"] != (i == j):
				return "with card %d picked, card %d shows picked %s" % [i, j, mine["cards"][j]["picked"]]
	return ""


func test_leaving_the_question_drops_the_pick_so_launch_flies_the_seeds_shaft() -> String:
	var run: RunWiring = _run()
	var hub: HubText = _hub(run)
	hub.model.set_waiting(LaunchAsk._save())
	hub.move(0)
	if _press(hub, 1) != "" or hub.model.first_mine.pick == "":
		return "the card did not wait for a confirm"
	hub.leave_station()
	hub.choose_station("launch")
	if hub.model.first_mine.pick != "":
		return "back at the door %s is still picked" % hub.model.first_mine.pick
	for action: Dictionary in [{"action": HubText.ACTION_LAUNCH_ASK}, LAUNCH]:
		if not LaunchAsk._select(hub, action) or hub.press() != "":
			return "no %s at the door" % action
	HubLaunch.start_run(run, hub.model.first_mine)
	if run.state.first_shaft() != run.state.plan.default_first(run.shafts):
		return "Launch flies %s" % run.state.first_shaft()
	return ""


func test_a_refused_card_picks_nothing() -> String:
	var hub: HubText = _hub(_run())
	hub.model.fitting.primary[0] = "arc_lance"  # Not crafted: the fitting check refuses it.
	if _press(hub, 1) == "" or hub.model.first_mine.pick != "" or not hub.launched.is_empty():
		return "a refused card left %s picked, launched %s" % [hub.model.first_mine.pick, hub.launched]
	return ""


func test_each_of_the_three_reaches_the_run_start_counted_once() -> String:
	for i: int in 3:
		var run: RunWiring = _run()
		var hub: HubText = _hub(run)
		var started: int = run.profile.stats.runs_started
		var problem: String = _press(hub, i)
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
	var named: String = LaunchAsk._words().row("first_mine_pick_row", {"shaft": HubDoor.short_name(str(run.shafts.labels[seeded]))})
	if mine["kind"] != seeded or mine["text"] != named or mine["notes"] != [LaunchAsk._words().row("first_mine_seeded_note")]:
		return "launching with no pick the door shows %s %s, the seed took %s" % [mine["kind"], mine["notes"], seeded]
	HubLaunch.start_run(run, hub.model.first_mine)
	if run.state.first_shaft() != seeded or hub.model.first_mine.pick != "":
		return "no pick flies %s, not the seeded %s" % [run.state.first_shaft(), seeded]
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
		result = _press(hub.text, 1)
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
