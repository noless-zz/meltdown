extends RefCounted

## A co-op level that cannot be built brings the pilot home as a game that cannot be
## opened does (#3102, #3100, MP-8, MP-1): on the host and on a joiner, on level 1 and on
## level 2. The other pilot reads why. The checks at home are `test_coop_no_game`'s.

const NoGame: GDScript = preload("res://tests/test_coop_no_game.gd")
const TEAM_SEED: int = 3102
const NOT_BUILT: String = "the co-op level could not be built"
## A source no level is built from, as a seed the validators turn down.
const NO_LEVEL: String = "seed:1:robots=0"
const SOON: int = 60


func test_a_host_whose_first_level_cannot_be_built_is_home_with_the_reason() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var before: String = NoGame._solo(team, 0)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	if problem == "":
		var flight: CoopFlight = _spoil_launch(team.pilots[0])
		team._frame(0, false)
		problem = _home(team, 0, flight)
	if problem == "":
		problem = NoGame._in_lobby(team, SOON, NOT_BUILT)
	if problem == "" and NoGame._solo(team, 0) != before:
		problem = "the solo run changed from %s to %s" % [before, NoGame._solo(team, 0)]
	team.stop()
	return problem


func test_a_joiner_whose_first_level_cannot_be_built_is_home_with_the_reason() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var before: String = NoGame._solo(team, 1)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	var station: CoopStation = team.pilots[1].hub.coop
	if problem == "" and not NoGame._until(func() -> bool: return station.flight != null, func() -> void:
			team._frame(0, false)
			station.poll(CoopShaftPilots.FRAME)):
		problem = "the launch never reached the joiner"
	if problem == "":
		var flight: CoopFlight = _spoil_launch(team.pilots[1])
		team._frame(1, false)
		problem = _home(team, 1, flight)
	if problem == "" and NoGame._solo(team, 1) != before:
		problem = "the solo run changed from %s to %s" % [before, NoGame._solo(team, 1)]
	team.stop()
	return problem


func test_a_host_whose_second_level_cannot_be_built_keeps_what_level_one_banked() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		var flight: CoopFlight = team.pilots[0].flight()
		var run: CoopRun = flight.coop_run
		run.take_vote(1, run.state.level_index, run.state.offer()[0])  # As the joiner's vote reaches the host.
		run.count_votes([1], 0)
		problem = _second_level(team, 0)
	if problem == "" and not NoGame._until(func() -> bool: return team.pilots[1].hub.is_open(),
			func() -> void: team._frame(1, false), SOON):
		problem = "the joiner still waits at the shaft choice"
	if problem == "" and not team.station_text(1).contains("the host left the game"):
		problem = "the joiner reads \"%s\"" % team.station_text(1)
	for player: int in 2:
		if problem == "":
			problem = team.counted_once(player, 1)
	team.stop()
	return problem


func test_a_joiner_whose_second_level_cannot_be_built_keeps_what_level_one_banked() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = team.pick(0)
	if problem == "":
		var flight: CoopFlight = team.pilots[1].flight()
		if not NoGame._until(func() -> bool:
				CoopNextLevel.follow(flight)
				return CoopNextLevel.of(flight) != null, func() -> void:
					team._frame(0, false)
					team.pilots[1].step()):  # Hears the host; the frame that flies level 2 comes after.
			problem = "the joiner never heard of level 2"
	if problem == "":
		problem = _second_level(team, 1)
	if problem == "":
		problem = team.counted_once(1, 1)
	team.stop()
	return problem


## Hands the launch waiting at `pilot`'s station to their level start, as the base does,
## and gives its level a source that cannot be built.
static func _spoil_launch(pilot: CoopBasePilot) -> CoopFlight:
	pilot.hub.step_coop(CoopShaftPilots.FRAME)
	var flight: CoopFlight = pilot.level_start.coop
	flight.level_terms().source = NO_LEVEL
	return flight


## `player`'s chosen level 2 cannot be built: home within `SOON` frames.
static func _second_level(team: CoopShaftPilots, player: int) -> String:
	var next: CoopFlight = CoopNextLevel.of(team.pilots[player].flight())
	next.level_terms().source = NO_LEVEL
	for frame: int in SOON:
		if not team.pilots[player].hub.is_open():
			team._frame(player, false)
	return _home(team, player, next, NoGame.KEPT)


static func _home(team: CoopShaftPilots, player: int, flight: CoopFlight, words: String = NoGame.NEVER) -> String:
	return NoGame._home(team, player, flight, NOT_BUILT, words)
