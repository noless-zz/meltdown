extends RefCounted

## The end screens of a kept team run flown on from a later level (#3237, RUN-8,
## COOP-5): on the level it was launched on they do not say that earlier escapes kept
## nothing, as the profiles of those who flew then hold it; after that they list what
## was kept since the launch. Read from the screens as `test_coop_end_lists` does.

const LISTS: GDScript = preload("res://tests/test_coop_end_lists.gd")
## The level launched on, from 0: the run's second.
const LAUNCHED_AT: int = 1
const SINCE: String = "Kept since this launch"


func test_the_escape_lists_what_was_kept_since_the_launch() -> String:
	return _on_both_levels(func(later: bool) -> String:
		var wiring: DestroyedWiring = LISTS._wiring(_flown_on(later))
		LISTS._frames(wiring, LISTS._escaped())
		var expected: Dictionary = {"Banked": ["component/core_glass 2"],
			"You brought out": ["component/core_glass 2", "logbook/miners_rescued 0"],
			"Pilot 2 brought out": ["logbook/miners_rescued 0"]}
		if later:
			expected[SINCE] = ["component/scrap_alloy 4"]
		var problem: String = _shown(wiring.escape.screen.list_rows(), wiring.escape.screen.lists_text(), expected)
		LISTS._free(wiring)
		return problem)


func test_the_lost_screen_lists_what_was_kept_since_the_launch() -> String:
	return _on_both_levels(func(later: bool) -> String:
		var session: LocalSession = LISTS._session()
		for ship: ShipState in session.sim.ships:
			ship.hull = 0.0
		return _lost(later, session, {"Lost on this level": ["component/core_glass 2", "logbook/miners_rescued 0"]}))


func test_a_lost_pilot_whose_team_flies_on_reads_the_same() -> String:
	return _on_both_levels(func(later: bool) -> String:
		var session: LocalSession = LISTS._session()
		session.sim.ships[0].hull = 0.0
		return _lost(later, session, {"Still counts if a teammate escapes": ["component/core_glass 2"]}))


## The run is one level on by then, but the screen is still that of the level launched on.
func test_a_pilot_back_at_the_shaft_choice_reads_nothing_of_it() -> String:
	var run: CoopRun = _flown_on(false)
	run.escape_for_choice(LISTS.LEVEL_TOOK.duplicate())
	var wiring: DestroyedWiring = LISTS._wiring(run)
	var told: EndScreenLists.Kept = wiring.escape.kept_told()
	var rows: Array[Dictionary] = wiring.escape.banked_rows(LISTS._escaped())
	LISTS._free(wiring)
	return "" if told == EndScreenLists.Kept.LEFT_OUT and rows.size() == 3 else "told %s in %s" % [told, rows]


## The solo run that waits at the base is never told from the team's launch.
func test_solo_after_such_a_run_is_told_as_ever() -> String:
	var wiring: DestroyedWiring = LISTS._wiring(_flown_on(true))
	wiring.escape.in_coop = false
	var lost: String = wiring.lost_lists(LISTS._session())
	var expected: String = wiring.escape.lists.destroyed_text(LISTS.SOLO_BANKED, LISTS.LEVEL_TOOK, 0)
	LISTS._free(wiring)
	return "" if lost == expected else "a solo loss lists \"%s\"" % lost


static func _on_both_levels(check: Callable) -> String:
	for later: bool in [false, true] as Array[bool]:
		var problem: String = check.call(later)
		if problem != "":
			return "%s: %s" % ["the level after" if later else "the level launched on", problem]
	return ""


static func _lost(later: bool, session: LocalSession, level_row: Dictionary) -> String:
	var wiring: DestroyedWiring = LISTS._wiring(_flown_on(later))
	LISTS._frames(wiring, session)
	var expected: Dictionary = {SINCE: ["component/scrap_alloy 4"]} if later else {}
	expected.merge(level_row)
	var problem: String = _shown(wiring.screen.list_rows(), wiring.screen.lists_text(), expected)
	LISTS._free(wiring)
	return problem


## Why the rows drawn, or the words logged with them, are not `expected`; "" when they are.
static func _shown(rows: EndScreenIconRows, text: String, expected: Dictionary) -> String:
	var drawn: Dictionary = LISTS._drawn(rows)
	if drawn != expected:
		return "the screen draws %s" % drawn
	return "" if text.contains(SINCE) == expected.has(SINCE) and not text.contains("earlier escapes") \
		else "the screen lists \"%s\"" % text


## A joiner's run as the launch of a kept one names it, on the level launched on or,
## `later`, on the next with the team's haul kept.
static func _flown_on(later: bool) -> CoopRun:
	var host: CoopRun = LISTS._team_run(LAUNCHED_AT)
	host.launched_at = LAUNCHED_AT
	var launch: CoopLaunch = CoopLaunch.new()
	launch.run_seed = LISTS.RUN_SEED
	launch.levels = host.state.plan.level_count()
	launch.level_seed = host.state.current_level_seed()
	CoopRunRelaunch.name_level(launch, host)
	var run: CoopRun = CoopRunRelaunch.joined(launch)
	if later:
		run.choose(run.escape_for_choice(LISTS.TEAM_BANKED.duplicate())[0])
		if run.state.needs_choice():  # A joiner's choice is the host's.
			run.state.choose(run.state.offer()[0])
		run.begin_level()
	return run
