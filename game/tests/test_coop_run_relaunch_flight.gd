extends RefCounted

## A kept team run flown on over 127.0.0.1 with the same or other players
## (#3207, RUN-8, MP-1, MP-2, COOP-1, COOP-5, ARC-2): one evening ends at the
## shaft choice after level 1, another team launches the run from level 2 and
## flies it to its end, every state hash matching.

const STEPS: GDScript = preload("res://tests/coop_rejoin_steps.gd")
const TEAM_SEED: int = 32070
const LEVELS: int = 3
const PATH: String = "user://t3207_flight_coop_run.json"


func test_two_stop_and_two_fly_on() -> String:
	return _two_evenings(2, 2)


func test_two_stop_and_three_fly_on() -> String:
	return _two_evenings(2, 3)


func test_three_stop_and_the_host_flies_on_with_one_other() -> String:
	return _two_evenings(3, 2)


func test_two_stop_and_four_fly_on() -> String:
	return _two_evenings(2, 4)


func test_a_dropped_player_comes_back_to_the_level_flown_on_from() -> String:
	return _drop_and_return(false)


func test_a_dropped_player_comes_back_after_the_team_moved_on() -> String:
	return _drop_and_return(true)


## The host is not left waiting for ever, as on a next level that starts without
## a player, and the kept run stays for another try.
func test_a_player_who_never_comes_ends_the_launch_and_keeps_the_run() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	team.kept = _kept_store()
	var problem: String = team.launch(2, 0)
	if problem == "":
		var host: CoopFlight = team.flights[0]
		var early: bool = host.ended_early(0) or host.ended_early(CoopFlight.START_WAIT_MSEC - 1)
		CoopRunKeep.follow(host)
		if early or not host.ended_early(CoopFlight.START_WAIT_MSEC):
			problem = "the host's wait ended early: %s, or never" % early
		elif not host.end_reason.contains("did not reach the game") or not team.kept.has_save():
			problem = "\"%s\", run kept: %s" % [host.end_reason, team.kept.has_save()]
	team.stop()
	team.kept.discard()
	return problem


## From the base and home again: the save goes, the win counts for both, and the
## run's start only for the joiner, who may never have flown its first part.
func test_the_run_flown_on_counts_once_for_everyone() -> String:
	var store: CoopRunSaveStore = _kept_store()
	var team: CoopShaftPilots = CoopShaftPilots.new(1)
	team.pilots[0].hub.coop.kept.store = store
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1], [CoopStationRows.KEPT_RUN])
	for index: int in range(1, LEVELS):
		if problem == "" and index > 1:
			problem = team.pick(0)
			team.pick(1)
		if problem == "" and not team.until(func() -> bool: return team.flies(0, index) and team.flies(1, index)):
			problem = "the team did not fly level %d" % (index + 1)
		if problem == "" and store.has_save():
			problem = "the save stayed once the team flew"
		if problem == "":
			team.escape()
			if index < LEVELS - 1:
				problem = team.press_together()
	if problem == "":
		for player: int in 2:
			team.until(team.prompted.bind(player))
		for player: int in 2:
			team.press(player)
		if not team.until(func() -> bool: return team.pilots.all(
				func(pilot: CoopBasePilot) -> bool: return pilot.hub.is_open())):
			problem = "the team did not come home from the last level"
	for player: int in 2:
		if problem == "":
			problem = _counted(team, player, player)
	team.stop()
	store.discard()
	return problem


## `player`'s statistics grew by `starts` starts, two escapes with their haul, and one win.
static func _counted(team: CoopShaftPilots, player: int, starts: int) -> String:
	var want: Dictionary = team._before[player].duplicate()
	want["runs_started"] += starts
	want["levels_escaped"] += LEVELS - 1
	want["deepest_level"] = LEVELS
	want["runs_won"] += 1
	want["components_banked"] += (LEVELS - 1) * int(CoopShaftPilots.CARRIED["scrap_alloy"])
	var profile: Profile = team.pilots[player].level_start.run.profile
	return "" if profile.stats.to_dict() == want and profile.count_of("scrap_alloy") == want["components_banked"] \
		else "player %d counts %s, expected %s" % [player, profile.stats.to_dict(), want]


## `before` players fly level 1 and stop; `after` players fly the rest.
static func _two_evenings(before: int, after: int) -> String:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	store.discard()
	var first: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = first.start(before, TEAM_SEED)
	if problem == "":
		problem = first.fly_in_step(60)
	if problem == "":
		for flight: CoopFlight in first.flights:
			flight.coop_run.escape_for_choice({})
		problem = CoopRunKeep.save(first.flights[0].coop_run, store)
	first.stop()
	var second: CoopTeamFlights = CoopTeamFlights.new()
	second.kept = store
	if problem == "":
		problem = second.start(after, 0)
	for index: int in range(1, LEVELS):
		if problem == "" and index > 1:
			problem = second.pick_and_move_on()
			for player: int in range(1, after):
				problem = second.bring(player) if problem == "" else problem
			if problem == "" and not second._until(second.everyone_flies):
				problem = "level %d never started" % (index + 1)
		if problem == "":
			problem = _same_level(second, after, index)
		if problem == "":
			problem = second.fly_in_step(120)
	if problem == "" and not second.flights.all(func(flight: CoopFlight) -> bool: return flight.coop_run.on_last_level()):
		problem = "the run does not end on level %d for everyone" % LEVELS
	second.stop()
	store.discard()
	return problem


## Everyone is on level `index` of the run of the first evening, built for `ships` ships.
static func _same_level(team: CoopTeamFlights, ships: int, index: int) -> String:
	var never_stopped: CoopRun = CoopRun.new(TEAM_SEED, true, LEVELS)
	for _level: int in index:
		never_stopped.choose(never_stopped.escape_for_choice({})[0])
		never_stopped.begin_level()
	var source: String = SeedSource.for_ships(never_stopped.level_source(), ships)
	for player: int in ships:
		var flight: CoopFlight = team.flights[player]
		var problem: String = CoopLevelMatch.of(flight)
		if problem == "" and player > 0:
			problem = STEPS.same_run(team, player)
		if problem != "":
			return problem
		if flight.level_index != index or flight.level_path() != source or flight.ship_count() != ships:
			return "player %d flies index %d, %s for %d ships; expected %s" % [player, flight.level_index,
				flight.level_path(), flight.ship_count(), source]
	return ""


## A player drops on the level the run is flown on from and presses Rejoin, there
## or once the team is on the next level.
static func _drop_and_return(moved_on: bool) -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	team.kept = _kept_store()
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(3, 0)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = STEPS.drop(team, 1, offers)
	if problem == "" and moved_on:
		problem = team.pick_and_move_on()
		if problem == "":
			problem = team.bring(2)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "":
		problem = STEPS.same_run(team, 1)
	if problem == "" and team.flights[1].level_index != (2 if moved_on else 1):
		problem = "the player came back to level index %d" % team.flights[1].level_index
	if problem == "":
		problem = team.fly_in_step(180)
	team.stop()
	team.kept.discard()
	return problem


## A run whose first level was flown on another evening.
static func _kept_store() -> CoopRunSaveStore:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	store.discard()
	var run: CoopRun = CoopRun.new(TEAM_SEED, true, LEVELS)
	run.escape_for_choice({})
	CoopRunKeep.save(run, store)
	return store
