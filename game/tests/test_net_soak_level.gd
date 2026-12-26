extends RefCounted

## The network soak on a level as co-op plays it (#2935, MP-2, MP-6, ARC-2):
## two bots with prediction on fly one generated level to its end at 150 ms
## one way and 2% loss, through robots, drops, a miner, the alarm, the reactor
## and the meltdown, and every state hash matches the host's.

const NetSoak := preload("res://tests/net_soak.gd")
const NetSoakLevel := preload("res://tests/net_soak_level.gd")
## A short level in which the bots meet every rule a co-op launch turns on.
const LEVEL_SEED: int = 205
const LINK_SEED: int = 7
const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
const PLAYERS: int = 2
## About twice the frames the level takes.
const MAX_FRAMES: int = 8000


func test_two_clients_match_the_host_through_a_whole_level() -> String:
	var soak: NetSoak = NetSoak.new(LEVEL_SEED, LINK_SEED, LATENCY_MSEC, LOSS, true, 0, true)
	var level: NetSoakLevel = NetSoakLevel.new(LEVEL_SEED, PLAYERS)
	soak.players = PLAYERS
	soak.start_together = true
	soak.level = level
	var problem: String = soak.start(MAX_FRAMES)
	if problem.is_empty() and not soak.run_until(level.ended, MAX_FRAMES):
		problem = soak.error if not soak.error.is_empty() else "the level did not end in %d frames: %s" % [
				MAX_FRAMES, level.summary()]
	if problem.is_empty():
		problem = soak.check()
	if problem.is_empty():
		print("  level soak: %s; %s" % [level.summary(), soak.summary()])
		problem = level.missing()
	for kind: SimEvent.Kind in [SimEvent.Kind.COMPONENT_COLLECTED, SimEvent.Kind.MINER_RESCUED,
			SimEvent.Kind.ALARM_RAISED]:
		if problem.is_empty() and level.counts.get(kind, 0) == 0:
			problem = "the level had no %s" % NetSoakLevel.COUNTED[kind]
	if problem.is_empty() and soak.links.any(func(link: NetLink) -> bool: return link.lost == 0):
		problem = "a link lost no packet, so the loss was not exercised"
	soak.stop()
	return problem


func test_every_peer_starts_the_level_with_the_co_op_rules_on() -> String:
	var level: NetSoakLevel = NetSoakLevel.new(LEVEL_SEED, 4)
	if not level.error.is_empty():
		return level.error
	var sim: Sim = level.new_sim()
	if sim.ships.size() != 4 or sim.robots.is_empty() or sim.reactor == null or sim.debris == null:
		return "the level has %d ships and %d robots, reactor %s, debris %s" % [
				sim.ships.size(), sim.robots.size(), sim.reactor, sim.debris]
	if sim.component_rules == null or sim.rescue == null or sim.alarm == null or sim.pods == null:
		return "a rule is off: components %s, rescue %s, alarm %s, pods %s" % [
				sim.component_rules, sim.rescue, sim.alarm, sim.pods]
	var other: Sim = level.new_sim()
	if other == sim or other.reactor == sim.reactor:
		return "two peers share state, so a desync could not show"
	if other.state_hash() != sim.state_hash():
		return "two peers start from different states"
	return ""


## The robots are held to `data/run/coop.json` itself, so a hull scaled twice or
## not at all fails too (COOP-1, #3105).
func test_the_level_is_the_one_a_launch_for_that_many_players_builds() -> String:
	for players: int in range(2, CoopScaling.MAX_SHIPS + 1):
		var soaked: NetSoakLevel = NetSoakLevel.new(LEVEL_SEED, players)
		var flight: CoopFlight = CoopFlight.new()
		flight.run_seed = LEVEL_SEED
		flight.level_seed = LEVEL_SEED
		for player: int in players:
			flight.ships.append(AcceptanceCoopRunPair._ship())
		var launched: Replay = flight.level_terms().header(CoopLaunch.new(LEVEL_SEED, LEVEL_SEED, flight.ships), [])
		var sim: Sim = soaked.new_sim()
		var problem: String = CoopLevelMatch.differs(launched.run(), sim)
		if problem.is_empty():
			problem = CoopLevelMatch.robots_problem(flight, sim)
		if problem.is_empty() and _rules(soaked.header) != _rules(launched):
			problem = "the soak flies by other rules than the launch"
		if problem.is_empty() and _spawns(soaked._level) != _spawns(LevelSwitch.load_level(flight.level_path())):
			problem = "the bots read a level with other robots than they meet"
		if not problem.is_empty():
			return "%d players: %s" % [players, problem]
	return ""


func test_a_flight_without_a_drop_a_hit_or_a_meltdown_is_named() -> String:
	var level: NetSoakLevel = NetSoakLevel.new(LEVEL_SEED, PLAYERS)
	var said: Array[String] = [level.missing()]
	level.counts[SimEvent.Kind.SALVAGE_DROPPED] = 1
	said.append(level.missing())
	level.counts[SimEvent.Kind.ROBOT_HIT] = 1
	said.append(level.missing())
	level.meltdown_at = 100
	level.last_tick = 100
	said.append(level.missing())
	level.last_tick = 101
	said.append(level.missing())
	var expected: Array[String] = ["nothing was dropped", "no robot was hit",
			"the meltdown never started", "the meltdown never started", ""]
	return "" if said == expected else "said %s" % [said]


func test_a_level_that_was_not_built_stops_the_soak_with_the_reason() -> String:
	var soak: NetSoak = NetSoak.new(LEVEL_SEED, LINK_SEED, LATENCY_MSEC, LOSS, true, 0, true)
	soak.level = NetSoakLevel.new(LEVEL_SEED, 0)
	var problem: String = soak.start(10)
	soak.stop()
	return "" if problem.begins_with("level seed %d: " % LEVEL_SEED) else "started with '%s'" % problem


## Every line of `header` but the ships' own, which the soak picks itself.
static func _rules(header: Replay) -> PackedStringArray:
	var bare: Replay = Replay.from_text(header.to_text())
	bare.ship_tunings.clear()
	bare.ship_loadouts.clear()
	return bare.to_text().split("\n")


static func _spawns(level: LevelDef) -> Array:
	return level.robots.spawns.map(func(spawn: RobotSpawn) -> Array: return [spawn.id, spawn.position()])
