extends RefCounted

## Teams of two and four fly a run over 127.0.0.1 and meet the robots
## `data/run/coop.json` gives them (#3019, COOP-1, MP-1, MP-2, ARC-2): on level 1
## and on level 2 behind a shaft with more robots, what every headset draws is
## what every sim flies, and no state hash differs. A player who drops keeps
## their seat, so the next level is still built for the ships that were launched.

const RUN_SEED: int = 2391
## The shaft with the most robots; the run offers it after level 1.
const KIND: String = "chute"
const FLOWN_TICKS: int = 180


func test_two_players_meet_the_files_robots_on_both_levels() -> String:
	return _fly_run(2, false)


func test_four_players_meet_the_files_robots_on_both_levels() -> String:
	return _fly_run(4, false)


func test_a_dropped_player_still_counts_on_the_next_level() -> String:
	return _fly_run(3, true)


## `players` fly level 1 and level 2; with `one_drops`, the last is gone before level 2.
static func _fly_run(players: int, one_drops: bool) -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(players, RUN_SEED)
	if problem == "":
		problem = _check(team, players)
	if problem == "" and one_drops:
		problem = team.drop(players - 1)
	if problem == "":
		problem = _take_the_chute(team)
	for player: int in range(1, players - 1 if one_drops else players):
		if problem == "":
			problem = team.bring(player)
	if problem == "":
		problem = _check(team, players)
	team.stop()
	return problem


static func _check(team: CoopTeamFlights, players: int) -> String:
	for player: int in team.flights.size():
		if team.idle.has(player):
			continue
		if SeedSource.ships_of(team.flights[player].level_path()) != players:
			return "player %d flies %s with %d ships launched" % [player, team.flights[player].level_path(), players]
		var problem: String = CoopLevelMatch.of(team.flights[player])
		if problem != "":
			return problem
	return team.fly_in_step(FLOWN_TICKS)


static func _take_the_chute(team: CoopTeamFlights) -> String:
	for player: int in team.flights.size():
		if not team.idle.has(player):
			team.flights[player].coop_run.escape_for_choice({})
	if not team.flights[0].coop_run.choose(KIND):
		return "the %s was not on offer" % KIND
	return "" if team.follow(0) else "the host did not move on"
