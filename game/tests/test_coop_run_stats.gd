extends RefCounted

## What a co-op run counts in a pilot's own statistics (#2997, RUN-1, RUN-7,
## COOP-5, CRW-2), without the network: the level's end is taken home through the
## hub, as the scene takes it. `test_coop_flow_run_stats` flies a whole run.

const RUN_SEED: int = 2997
const OWN_SEED: int = 12345
const LEVELS: int = 3
const LAST: int = LEVELS - 1


## A store in memory that counts its saves and keeps the last text.
class CountingStore extends ProfileStore:
	var saves: int = 0
	var text: String = ""

	func load_profile() -> Profile:
		return Profile.new()

	func save(profile: Profile) -> bool:
		saves += 1
		text = profile.to_json()
		return true


func test_the_last_level_escaped_is_a_win_saved_once() -> String:
	var level_start: LevelStart = _at_level(LAST)
	var sim: Sim = _ended(true)
	sim.collected = {"scrap_alloy": 3, "power_cell": 2}
	sim.rescue = MinerRescue.new()
	sim.rescue.carried = [2, 5]  # Ship 1 was lost with its five.
	return _home(level_start, sim, {"levels_escaped": 1, "deepest_level": LEVELS, "components_banked": 5,
		"miners_rescued": 2, "runs_won": 1})


func test_an_earlier_level_escaped_is_no_win() -> String:
	var sim: Sim = _ended(true)
	sim.collected = {"scrap_alloy": 3}
	return _home(_at_level(0), sim, {"levels_escaped": 1, "deepest_level": 1, "components_banked": 3})


func test_every_ship_lost_is_a_loss() -> String:
	var sim: Sim = _ended(false)
	sim.collected = {"scrap_alloy": 3}
	return _home(_at_level(LAST), sim, {"runs_lost": 1})


## Also on the last level, and also when this pilot's own ship is already lost.
func test_a_level_that_ended_early_is_neither() -> String:
	for reason: String in ["the host left the game", RunAbandon.LEFT_REASON, RunAbandon.ENDED_REASON]:
		var level_start: LevelStart = _at_level(LAST)
		level_start.coop_flown.end_reason = reason
		var sim: Sim = Sim.new(RUN_SEED, 2)
		sim.ships[1].hull = 0.0
		var problem: String = _home(level_start, sim, {})
		if problem != "":
			return "%s: %s" % [reason, problem]
	return ""


## The host closed the game while this pilot still read the escape screen.
func test_a_host_gone_after_the_last_escape_still_leaves_a_win() -> String:
	var level_start: LevelStart = _at_level(LAST)
	level_start.coop_flown.end_reason = "the host left the game"
	return _home(level_start, _ended(true), {"levels_escaped": 1, "deepest_level": LEVELS, "runs_won": 1})


func test_a_level_outside_a_run_counts_nothing_and_is_banked() -> String:
	var level_start: LevelStart = _at_level(0)
	level_start.coop_flown.coop_run = null
	var sim: Sim = _ended(true)
	sim.collected = {"scrap_alloy": 3}
	var problem: String = _home(level_start, sim, {})
	if problem != "":
		return problem
	return "" if level_start.run.profile.count_of("scrap_alloy") == 3 else "nothing was banked"


func test_the_start_waits_for_the_game_and_is_counted_once() -> String:
	var level_start: LevelStart = _at_level(0)
	var store: CountingStore = level_start.run.store
	var flight: CoopFlight = level_start.coop_flown
	var stats: ProfileStats = level_start.run.profile.stats
	var saves: int = store.saves
	var started: int = stats.runs_started
	CoopRunStats.follow(level_start)
	flight.coop = _game()
	CoopRunStats.follow(level_start)
	if stats.runs_started != started or store.saves != saves:
		return "a game still waiting for its players counted a start"
	flight.coop.client.sim.tick = 1
	for frame: int in 3:
		CoopRunStats.follow(level_start)
	if stats.runs_started != started + 1 or store.saves != saves + 1:
		return "%d starts with %d saves" % [stats.runs_started - started, store.saves - saves]
	return "" if Profile.parse_json(store.text).stats.runs_started == started + 1 else "the start is not in the saved profile"


## A dropped player's way back keeps the run, so neither its start nor a level's
## end that was taken home before is counted or banked again.
func test_a_rejoin_starts_no_second_run_and_ends_no_level_twice() -> String:
	var level_start: LevelStart = _at_level(LAST)
	var stats: ProfileStats = level_start.run.profile.stats
	level_start.coop_flown.coop = _game()
	level_start.coop_flown.coop.client.sim.tick = 1
	CoopRunStats.follow(level_start)
	var sim: Sim = _ended(true)
	sim.collected = {"scrap_alloy": 3}
	CoopRunStats.end_level(level_start.coop_flown, level_start.run, sim)
	var before: Dictionary = stats.to_dict()
	var offer: CoopRejoin = CoopRejoin.new()
	offer.launch = level_start.coop_flown.launched
	offer.run = level_start.coop_flown.coop_run
	offer.level_index = LAST
	level_start.coop_flown = offer.flight()
	level_start.coop_flown.coop = _game()
	level_start.coop_flown.coop.client.sim.tick = 1
	CoopRunStats.follow(level_start)
	CoopRunStats.end_level(level_start.coop_flown, level_start.run, sim)
	if stats.to_dict() != before or level_start.run.profile.count_of("scrap_alloy") != 3:
		return "back in the game: %s, was %s; banked %s" % [stats.to_dict(), before, level_start.run.profile.banked]
	return ""


## The next solo run is longer also when it is the one already waiting at its first level.
func test_the_first_solo_launch_after_a_win_is_one_level_longer() -> String:
	var level_start: LevelStart = _at_level(LAST)
	var problem: String = _home(level_start, _ended(true), {"levels_escaped": 1, "deepest_level": LEVELS, "runs_won": 1})
	if problem != "":
		return problem
	HubLaunch.start_run(level_start.run, HubFirstMine.of(level_start.run.state))
	var state: RunState = level_start.run.state
	return "" if state.plan.level_count() == LEVELS + 1 and state.plan.run_seed == OWN_SEED \
		else "run %d has %d levels" % [state.plan.run_seed, state.plan.level_count()]


## Takes `level_start`'s co-op level home as `sim` left it: the statistics grow by
## exactly `want`, the profile is saved once and the solo run stays as it was.
static func _home(level_start: LevelStart, sim: Sim, want: Dictionary) -> String:
	var own: RunWiring = level_start.run
	var store: CountingStore = own.store
	var state: RunState = own.state
	var expected: Dictionary = own.profile.stats.to_dict()
	for key: String in want:
		expected[key] += want[key]
	var saves: int = store.saves
	var source: String = own.level_source()
	level_start.coop_flown.coop = _game(sim)
	var hub: HubWiring = HubWiring.new()
	var opened: bool = hub.open_after(level_start, LocalSession.new(RUN_SEED, ShipInputSource.new()))
	if hub.coop != null:
		hub.coop.stop()
	if hub.panel != null:
		hub.panel.free()
	if not opened:
		return "the base did not open"
	if own.profile.stats.to_dict() != expected:
		return "the statistics are %s, expected %s" % [own.profile.stats.to_dict(), expected]
	if store.saves != saves + 1 or Profile.parse_json(store.text).stats.to_dict() != expected:
		return "%d saves, the last with %s" % [store.saves - saves, Profile.parse_json(store.text).stats.to_dict()]
	if own.state != state or own.ended != null or own.level_source() != source or state.plan.level_count() != LEVELS:
		return "the solo run at the base changed to %s" % own.level_source()
	return ""


## A joiner's flight on level `index` (from 0) of the team's run, over an own run waiting at its first level.
static func _at_level(index: int) -> LevelStart:
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(OWN_SEED, CountingStore.new())
	var team: CoopRun = CoopRun.new(RUN_SEED, false, LEVELS)
	var flight: CoopFlight = CoopFlight.joining(CoopLaunch.new(RUN_SEED, team.state.current_level_seed(), [], LEVELS),
		"127.0.0.1", [])
	flight.coop_run = team
	flight.level_index = index
	level_start.coop_flown = flight
	return level_start


## A joiner's game with the agreed `sim`, on no network.
static func _game(sim: Sim = Sim.new(RUN_SEED, 2)) -> HostedCoop:
	var game: HostedCoop = HostedCoop.new()
	game.client = NetClient.new(sim)
	return game


## Two ships, ship 1 destroyed and ship 0 escaped or destroyed.
static func _ended(escaped: bool) -> Sim:
	var sim: Sim = Sim.new(RUN_SEED, 2)
	sim.ships[1].hull = 0.0
	if escaped:
		sim.ships[0].escaped = true
	else:
		sim.ships[0].hull = 0.0
	return sim
