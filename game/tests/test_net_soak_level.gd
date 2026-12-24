extends RefCounted

## The network soak on a level as co-op plays it (#2935, MP-2, MP-6, ARC-2):
## two bots with prediction on fly one generated level to its end at 150 ms
## one way and 2% loss, through robots, drops, a miner, the alarm, the reactor
## and the meltdown, and every state hash matches the host's.

const NetSoak := preload("res://tests/net_soak.gd")
const NetSoakLevel := preload("res://tests/net_soak_level.gd")
## A short level in which the bots meet every rule a co-op launch turns on.
const LEVEL_SEED: int = 20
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
