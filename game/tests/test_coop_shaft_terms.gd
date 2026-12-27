extends RefCounted

## A co-op level is flown with its shaft's terms, as in solo (#2933, RUN-1,
## COOP-1, CRF-7, RUN-6): for every shaft of one run seed the co-op level has the
## alarm, drop weights, reactor grant and drop stream of the solo level, and with
## one ship its robots too. A team's robots: `test_coop_level_ships.gd` (#3019).
## No network here; `test_coop_flow_shaft.gd` flies one.

const RUN_SEED: int = 2391


func test_every_shaft_gives_the_solo_levels_robots_and_rules() -> String:
	var kinds: Array[String] = _run(true).escape_for_choice({})
	if not kinds.has("chute") or kinds.size() < 3:
		return "run %d offers %s, too few to tell shafts apart" % [RUN_SEED, kinds]
	var counts: Dictionary[int, bool] = {}
	for kind: String in kinds:
		var solo: RunWiring = RunWiring.new(RUN_SEED)
		solo.escape_for_choice({})
		if not solo.choose(kind):
			return "solo could not choose %s" % kind
		var team: CoopRun = _run(true)
		team.escape_for_choice({})
		if not team.choose(kind):
			return "the team could not choose %s" % kind
		var sims: Array[Sim] = [_solo_sim(solo), _coop_sim(team, 1)]
		var problem: String = _same(sims[0], sims[1])
		if problem == "":
			problem = _same_robots(sims[0], _coop_sim(team, 1, 1))
		if problem != "":
			return "%s: %s" % [kind, problem]
		if _granted(sims[1].component_rules) == 0:
			return "%s: level 2's reactor grants nothing" % kind
		if sims[1].alarm.risk != float(team.state.shafts.risks[kind]["alarm"]):
			return "%s: the alarm rises by %s" % [kind, sims[1].alarm.risk]
		counts[sims[1].robots.size()] = true
	return "" if counts.size() > 1 else "every shaft gave %s robots" % [counts.keys()]


func test_the_first_level_flies_its_shaft_too() -> String:
	var solo: Sim = _solo_sim(RunWiring.new(RUN_SEED))
	var problem: String = _same(solo, _coop_sim(_run(true), 0))
	return problem if problem != "" else _same_robots(solo, _coop_sim(_run(true), 0, 1))


func test_a_joiner_builds_the_hosts_first_level_before_it_flies() -> String:
	var team: CoopRun = _run(true)
	var joiner: CoopFlight = CoopFlight.joining(
		CoopLaunch.new(RUN_SEED, team.state.current_level_seed(), _ships(), 3), "127.0.0.1", [])
	var host: CoopFlight = CoopFlight.new()
	host.ships = _ships()
	host.level_seed = team.state.current_level_seed()
	host.coop_run = team
	if joiner.level_path() != host.level_path() or SeedSource.ships_of(host.level_path()) != 2:
		return "the joiner draws %s, the host %s" % [joiner.level_path(), host.level_path()]
	return "" if joiner.coop_run != null and not joiner.coop_run.is_host else "the joiner follows no run"


func test_a_level_of_no_run_keeps_its_plain_source_and_seed() -> String:
	var joiner: CoopFlight = CoopFlight.joining(CoopLaunch.new(RUN_SEED, 7, _ships()), "127.0.0.1", [])
	var problem: Array[String] = []
	var header: Replay = joiner.level_terms().header(joiner.launched, problem)
	if joiner.level_path() != "seed:7:ships=2" or joiner.coop_run != null or header == null:
		return "a launch of level 7 flies %s: %s" % [joiner.level_path(), problem]
	if header.run_seed != RUN_SEED or header.alarm_rules.risk != 1.0 or not header.component_rules.tier_weights.is_empty():
		return "a level of no run took a shaft's terms"
	return ""


func test_a_rejoin_flies_the_dropped_level_though_the_run_moved_on() -> String:
	var joiner: CoopFlight = CoopFlight.joining(
		CoopLaunch.new(RUN_SEED, _run(true).state.current_level_seed(), _ships(), 3), "127.0.0.1", [])
	var flown: String = joiner.level_path()
	joiner.coop_run.escape_for_choice({})  # This pilot escaped; the host still flies the level.
	joiner.coop = HostedCoop.new()
	joiner.coop.client = NetClient.new(Sim.new(RUN_SEED, 2), ShipInputSource.new(), "test")
	joiner.coop.client.own_ship = 1
	joiner.coop.client.rejoin_token = 5
	joiner.coop.client.sim.tick = 1
	joiner.end_reason = "the host went quiet"
	var offer: CoopRejoin = CoopRejoin.after(joiner, 0.0)
	if offer == null:
		return "the dropped joiner was offered no rejoin"
	var back: String = offer.flight().level_path()
	return "" if back == flown else "the way back flies %s, the host %s" % [back, flown]


static func _run(host: bool) -> CoopRun:
	return CoopRun.new(RUN_SEED, host)


## Two unarmed default ships.
static func _ships() -> Array[String]:
	return [AcceptanceCoopRunPair._ship(), AcceptanceCoopRunPair._ship()]


## The solo run's current level, as the main scene builds it.
static func _solo_sim(run: RunWiring) -> Sim:
	var start: LevelStart = LevelStart.new()
	start.run = run
	var world: Node3D = Node3D.new()
	var session: LocalSession = start.session_for(world, run.level_source(), ShipInputSource.new())
	world.free()
	return session.sim


## The team's current level, as `CoopFlight.fly` builds it for `players` ships.
static func _coop_sim(run: CoopRun, index: int, players: int = 2) -> Sim:
	var flight: CoopFlight = CoopFlight.new()
	flight.run_seed = RUN_SEED
	flight.level_seed = run.state.current_level_seed()
	flight.coop_run = run
	flight.level_index = index
	flight.ships.assign(_ships().slice(0, players))
	var header: Replay = flight.level_terms().header(CoopLaunch.new(RUN_SEED, flight.level_seed, flight.ships), [])
	return header.run()


## "" when the co-op sim has the solo sim's walls, rules and drop stream.
static func _same(solo: Sim, coop: Sim) -> String:
	if coop.ships.size() != 2 or coop.crew != null:
		return "%d ships, crew bonus %s" % [coop.ships.size(), coop.crew]
	if coop.walls.boxes.size() != solo.walls.boxes.size():
		return "%d wall boxes, solo has %d" % [coop.walls.boxes.size(), solo.walls.boxes.size()]
	if coop.run_seed != solo.run_seed:
		return "drops roll from %d, solo from %d" % [coop.run_seed, solo.run_seed]
	if coop.alarm.risk != solo.alarm.risk:
		return "the alarm rises by %s, solo by %s" % [coop.alarm.risk, solo.alarm.risk]
	var ours_rules: ComponentPickup = coop.component_rules
	var theirs_rules: ComponentPickup = solo.component_rules
	if ours_rules.tier_weights != theirs_rules.tier_weights or ours_rules.tier_weights.is_empty():
		return "drops weigh %s, solo %s" % [ours_rules.tier_weights, theirs_rules.tier_weights]
	if _granted(ours_rules) != _granted(theirs_rules):
		return "the reactor grants %d, solo %d" % [_granted(ours_rules), _granted(theirs_rules)]
	return ""


## "" when `coop`, a level for one ship, has the solo sim's robots.
static func _same_robots(solo: Sim, coop: Sim) -> String:
	if coop.robots.size() != solo.robots.size() or solo.robots.is_empty():
		return "%d robots, solo has %d" % [coop.robots.size(), solo.robots.size()]
	for index: int in solo.robots.size():
		var ours: RobotState = coop.robots[index]
		var theirs: RobotState = solo.robots[index]
		if ours.position != theirs.position or ours.def.salvage != theirs.def.salvage or ours.def.hull != theirs.def.hull:
			return "robot %d is not the solo level's" % index
	return ""


## What the reactor grants, 0 where the level's depth gives nothing.
static func _granted(rules: ComponentPickup) -> int:
	return rules.reactor_grant.amount() if rules.reactor_grant != null else 0
