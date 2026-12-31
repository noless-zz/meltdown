class_name CoopLevelTerms
extends RefCounted

## What one level of a co-op run is flown with (#2933, RUN-1, RUN-6, CRF-7): its
## source with the run depth, the launched ships (COOP-1, #3019) and the shaft's
## robot scale, its drop stream, the shaft's tier weights and alarm scale. Read once from the team's run
## (`RunLevelTerms`, as a solo run's level reads them) and kept on the flight:
## the run moves on at a pilot's escape, while a pilot who drops after that must
## rejoin the level the host still flies (`CoopRejoin`).

var source: String = ""
var drop_seed: int = 0
var tier_weights: Array[float] = []
var alarm_scale: float = 1.0
var depth: int = 1


## The terms of the level `flight` flies: its run's current level, or, for a
## launch of one level outside a run, the plain level of its seed.
static func of(flight: CoopFlight) -> CoopLevelTerms:
	var terms: CoopLevelTerms = CoopLevelTerms.new()
	var run: CoopRun = flight.coop_run
	if run == null or not run.active() or run.state.current_level_seed() != flight.level_seed:
		terms.source = SeedSource.write(flight.level_seed, 1.0, 1, flight.ship_count())
		terms.drop_seed = flight.run_seed
		return terms
	terms.source = SeedSource.for_ships(run.level_source(), flight.ship_count())
	terms.drop_seed = RunLevelTerms.level_drop_seed(run)
	terms.tier_weights = RunLevelTerms.level_reward(run)
	terms.alarm_scale = RunLevelTerms.level_alarm_scale(run)
	terms.depth = run.state.current_depth()
	return terms


## The one-ship level widened to `launch`'s ships, the same on every headset
## (MP-2), or null with the reason in `problem`. The rules
## have no crew bonus: each pilot's crew is their own, so its salvage slots (#3250) and
## its seconds of meltdown (#3251) come with their ship. `source` already has the robots for
## that many ships; their hulls are scaled here, once (COOP-1).
func header(launch: CoopLaunch, problem: Array[String]) -> Replay:
	var rules: RunLevelRules = RunLevelRules.load_files(RunLevelRules.COMPONENTS_DIR, RunLevelRules.RESCUE_FILE,
		tier_weights, RunLevelRules.ALARM_FILE, alarm_scale, null, depth)
	var one_ship: Replay = ServerMain.header_from(source, problem, rules)
	var widened: Replay = launch.header(one_ship, problem) if one_ship != null else null
	if widened != null:
		ServerMain.scale_hulls(widened)
		widened.run_seed = drop_seed  # The launch names the run; drops roll from the level's own stream.
	return widened
