extends RefCounted

## The out-of-step line names a level that can be built again (#3028, MP-2,
## MP-8, ARC-2). Since #2933 the simulation's run seed is the level's drop
## stream, so the line used to name a seed that built another mine. A team of
## two over 127.0.0.1 flies on to level 2 of a run; one value of the joiner's
## agreed game is changed by hand; the source its line names builds the walls
## and robots the joiner flies. The host's and the joiner's start lines name the
## same source and drop stream on every level, so their two logs can be matched.

const RUN_SEED: int = 3028
const TICKS: int = 60
const NetResyncTest := preload("res://tests/test_net_resync.gd")


func test_both_start_lines_name_the_source_and_the_drop_stream_on_each_level() -> String:
	var printed: NetResyncTest.PrintedLines = NetResyncTest.PrintedLines.new()
	OS.add_logger(printed)
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(2, RUN_SEED)
	if problem == "":
		problem = _check_start_lines(team, printed.lines)
	printed.lines.clear()
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(1)
	if problem == "":
		problem = _check_start_lines(team, printed.lines)
	team.stop()
	OS.remove_logger(printed)
	return problem


## The host's and the joiner's start line, one each, against the level they fly.
static func _check_start_lines(team: CoopTeamFlights, lines: Array[String]) -> String:
	var starts: Array[String] = ["hosting", "joined"]
	for player: int in starts.size():
		var found: Array[String] = lines.filter(func(line: String) -> bool:
			return line.begins_with("%s %s level " % [CoopFlight.LOG_PREFIX, starts[player]]))
		if found.size() != 1:
			return "%d '%s' lines on level %d: %s" % [found.size(), starts[player], team.flights[0].level_index + 1, lines]
		# Both against the host's source: what matches the two logs is that they agree.
		for part: String in [" level %s for 2 players" % team.flights[0].level_terms().source,
				"drop stream %d" % team.flights[0].coop.client.sim.run_seed]:
			if not found[0].contains(part):
				return "'%s' does not say '%s'" % [found[0], part]
	return ""


func test_a_difference_on_level_two_names_the_level_it_was_seen_on() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(2, RUN_SEED)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(1)
	if problem == "":
		problem = team.fly_in_step(TICKS)
	if problem == "":
		problem = _check(team)
	team.stop()
	return problem


static func _check(team: CoopTeamFlights) -> String:
	var joiner: CoopFlight = team.flights[1]
	var host: CoopFlight = team.flights[0]
	if joiner.level_index != 1 or SeedSource.depth_of(joiner.level_terms().source) != 2:
		return "the joiner flies level index %d from %s" % [joiner.level_index, joiner.level_terms().source]
	var client: NetClient = joiner.coop.client
	if client.resync.level_source != joiner.level_terms().source \
			or host.coop.client.resync.level_source != host.level_terms().source:
		return "the games were told %s and %s" % [client.resync.level_source, host.coop.client.resync.level_source]
	client.sim.ships[0].hull -= 7.0
	if not team._until(func() -> bool: return client.resync.last_line != ""):
		return "no difference was logged: %s" % [client.desyncs]
	var source: String = NetResync.source_in(client.resync.last_line)
	if source != host.level_terms().source:
		return "the line '%s' names %s; the host flies %s" % [client.resync.last_line, source, host.level_terms().source]
	if not client.resync.last_line.contains("drop stream %d" % client.sim.run_seed):
		return "the line '%s' does not name the drop stream %d" % [client.resync.last_line, client.sim.run_seed]
	var problem: Array[String] = []
	var flown: Replay = joiner.level_terms().header(joiner.launched, problem)
	var again: Replay = ServerMain.header_from(source, problem)
	if flown == null or again == null:
		return "a level could not be built: %s" % [problem]
	var why: String = _same_mine(again, flown)
	if why != "":
		return "the source in the line builds another mine: %s" % why
	# The old line's seed, the drop stream, builds another mine: the reason for this fix.
	var old: Replay = ServerMain.header_from(SeedSource.write(client.sim.run_seed), problem)
	return "" if old == null or _same_mine(old, flown) != "" else "the drop stream builds the same mine"


## Why `a` and `b` have other walls or robots, or "".
static func _same_mine(a: Replay, b: Replay) -> String:
	if a.box_mins_mm != b.box_mins_mm or a.box_maxs_mm != b.box_maxs_mm:
		return "%d and %d boxes" % [a.box_mins_mm.size(), b.box_mins_mm.size()]
	if a.robots.size() != b.robots.size():
		return "%d and %d robots" % [a.robots.size(), b.robots.size()]
	for index: int in a.robots.size():
		if a.robots[index].id != b.robots[index].id or a.robots[index].position_mm != b.robots[index].position_mm:
			return "robot %d is %s at %s and %s at %s" % [index, a.robots[index].id, a.robots[index].position_mm,
				b.robots[index].id, b.robots[index].position_mm]
	return ""
