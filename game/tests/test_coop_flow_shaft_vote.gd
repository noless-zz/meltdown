extends RefCounted

## Co-op flows for the vote for the next shaft (#3151, decision record 0024,
## RUN-1, MP-1, MP-2, MP-8): teams of two and three over 127.0.0.1 escape level 1
## and vote. The time is the host game's own, 60 ticks a second.

const RUN_SEED: int = 3151
const WAIT: int = 10000
const FLOWN_TICKS: int = 120


## The team in level 1, everyone at the shaft choice but the players in `late`.
static func _at_the_choice(team: CoopTeamFlights, players: int, late: Array[int] = []) -> String:
	var problem: String = team.start(players, RUN_SEED)
	for player: int in players:
		if problem == "" and not late.has(player) and team.flights[player].coop_run.escape_for_choice({}).size() < 2:
			problem = "player %d was offered fewer than two shafts" % player
	return problem


## Frames as the scene has them, until `done`: each follows the run, then ticks.
static func _until(team: CoopTeamFlights, done: Callable) -> bool:
	return team._until(func() -> bool:
		for player: int in team.flights.size():
			if not team.idle.has(player):
				CoopNextLevel.follow(team.flights[player])
		return done.call())


static func _host_msec(team: CoopTeamFlights) -> int:
	return team.flights[0].coop.host.time_msec


static func _votes(team: CoopTeamFlights, player: int) -> Dictionary[int, String]:
	return team.flights[player].coop_run.vote.votes


## Everyone there hears the last votes and the shaft `kind`, drawn by lot when
## `tied`, goes on to level 2 and flies it in step.
static func _fly_on(team: CoopTeamFlights, kind: String, tied: bool = false) -> String:
	var run: CoopRun = team.flights[0].coop_run
	var seed: int = run.state.current_level_seed()
	var votes: Dictionary[int, String] = run.vote.votes.duplicate()
	if run.chose != kind:
		return "the team took \"%s\", not %s, with the votes %s" % [run.chose, kind, run.vote.votes]
	if not team.follow(0):
		return "the host did not move on"
	for player: int in range(1, team.flights.size()):
		if team.idle.has(player):
			continue
		var told: CoopRun = team.flights[player].coop_run
		if not _until(team, func() -> bool: return told.chose != ""):
			return "player %d never heard of the choice" % player
		if told.vote.votes != votes or told.vote.tied != tied:
			return "player %d was told %s (tied %s), the host counted %s" % [player, told.vote.votes, told.vote.tied, votes]
		var problem: String = team.bring(player)
		if problem != "":
			return problem
		if told.state.current_shaft() != kind or team.flights[player].level_seed != seed:
			return "player %d flies %s at seed %d, the host %s at %d" % [player, told.state.current_shaft(),
				team.flights[player].level_seed, kind, seed]
	if not team._until(team.everyone_flies):
		return "level 2 never started"
	return team.fly_in_step(FLOWN_TICKS)


func test_two_different_votes_lead_both_to_the_shaft_drawn() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = _at_the_choice(team, 2)
	if problem == "":
		problem = _two_vote(team)
	team.stop()
	return problem


static func _two_vote(team: CoopTeamFlights) -> String:
	var host: CoopRun = team.flights[0].coop_run
	var joiner: CoopRun = team.flights[1].coop_run
	var offer: Array[String] = host.state.offer()
	_until(team, func() -> bool: return true)
	host.choose(offer[0])
	if not _until(team, func() -> bool: return not joiner.vote.votes.is_empty()):
		return "the joiner never heard of the host's vote"
	if joiner.vote.votes != host.vote.votes or joiner.vote.seconds_left != 10 or host.chose != "":
		return "the joiner was told %s with %d s left" % [joiner.vote.votes, joiner.vote.seconds_left]
	joiner.choose(offer[1])
	if not _until(team, func() -> bool: return host.chose != ""):
		return "the host never chose"
	return _fly_on(team, CoopShaftVote.draw([offer[0], offer[1]], RUN_SEED, 1), true)


func test_one_vote_alone_waits_ten_seconds_and_counts_down_for_the_others() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = _at_the_choice(team, 3)
	if problem == "":
		problem = _one_votes(team)
	team.stop()
	return problem


static func _one_votes(team: CoopTeamFlights) -> String:
	var host: CoopRun = team.flights[0].coop_run
	var other: CoopRun = team.flights[2].coop_run
	var kind: String = host.state.offer()[1]
	team.flights[1].coop_run.choose(kind)
	if not _until(team, func() -> bool: return not host.vote.votes.is_empty()):
		return "the vote never reached the host"
	var from: int = _host_msec(team)
	var seconds: Array[int] = []
	var chosen: bool = _until(team, func() -> bool:
		if other.vote.seconds_left >= 0 and not seconds.has(other.vote.seconds_left):
			seconds.append(other.vote.seconds_left)
		return host.chose != "")
	var waited: int = _host_msec(team) - from
	if not chosen or waited < WAIT or waited > WAIT + 100:
		return "one vote chose after %d ms (chosen: %s)" % [waited, chosen]
	if seconds.slice(0, 10) != [10, 9, 8, 7, 6, 5, 4, 3, 2, 1]:
		return "the third pilot was told %s seconds" % [seconds]
	return _fly_on(team, kind)


## Three pilots: one changes their vote, and the two who agree win.
func test_three_votes_with_one_changed_go_to_the_most() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = _at_the_choice(team, 3)
	if problem == "":
		var host: CoopRun = team.flights[0].coop_run
		var offer: Array[String] = host.state.offer()
		_until(team, func() -> bool: return true)
		host.choose(offer[0])
		team.flights[1].coop_run.choose(offer[0])
		if not _until(team, func() -> bool: return _votes(team, 2).size() == 2):
			problem = "the third pilot sees the votes %s" % _votes(team, 2)
		team.flights[1].coop_run.choose(offer[1])
		if problem == "" and not _until(team, func() -> bool: return _votes(team, 2).get(1, "") == offer[1]):
			problem = "the changed vote never showed: %s" % _votes(team, 2)
		team.flights[2].coop_run.choose(offer[1])
		if problem == "" and not _until(team, func() -> bool: return host.chose != ""):
			problem = "the host never chose"
		if problem == "" and host.vote.tied:
			problem = "two votes to one were drawn by lot"
		if problem == "":
			problem = _fly_on(team, offer[1])
	team.stop()
	return problem


## The pilot who drops had voted; the two who stay do not wait for them, and their
## vote no longer counts.
func test_a_pilot_who_drops_is_not_waited_for() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = _at_the_choice(team, 3)
	if problem == "":
		var host: CoopRun = team.flights[0].coop_run
		var offer: Array[String] = host.state.offer()
		team.flights[2].coop_run.choose(offer[1])
		if not _until(team, func() -> bool: return _votes(team, 1).has(2)):
			problem = "the vote never reached the others"
		if problem == "":
			problem = team.drop(2)
		if problem == "" and not _until(team, func() -> bool: return _votes(team, 1).is_empty()):
			problem = "the dropped pilot's vote still shows: %s" % _votes(team, 1)
		var from: int = _host_msec(team)
		host.choose(offer[0])
		team.flights[1].coop_run.choose(offer[0])
		if problem == "" and not _until(team, func() -> bool: return host.chose != ""):
			problem = "the host never chose"
		if problem == "" and _host_msec(team) - from > WAIT / 2:
			problem = "the team waited %d ms for a pilot who had gone" % (_host_msec(team) - from)
		if problem == "":
			problem = _fly_on(team, offer[0])
	team.stop()
	return problem


## A vote sent while the host still reads its escape screen waits, and the host's
## own pilot gets the whole time once at the choice.
func test_a_vote_before_the_hosts_choice_opens_waits_for_it() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = _at_the_choice(team, 2, [0])
	if problem == "":
		var host: CoopRun = team.flights[0].coop_run
		var kind: String = team.flights[1].coop_run.state.offer()[1]
		var game: NetHost = team.flights[0].coop.host
		team.flights[1].coop_run.choose(kind)
		if not _until(team, func() -> bool: return not game.shaft_picks.is_empty()):
			problem = "the vote never reached the host"
		var from: int = _host_msec(team)
		_until(team, func() -> bool: return _host_msec(team) - from > WAIT)
		host.escape_for_choice({})
		_until(team, func() -> bool: return true)
		if problem == "" and (host.chose != "" or host.vote.votes_for(kind) != 1 or host.vote.seconds_left != 10):
			problem = "the host opened on %s with %d s left" % [host.vote.votes, host.vote.seconds_left]
		host.choose(kind)
		if problem == "" and not _until(team, func() -> bool: return host.chose != ""):
			problem = "the host never chose"
		if problem == "":
			problem = _fly_on(team, kind)
	team.stop()
	return problem


## A pilot goes home from the shaft choice while the vote runs, comes back and votes
## with the team (#3110), through the scene's own end screens and panels.
func test_a_pilot_who_comes_back_while_the_vote_runs_votes() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(RUN_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		problem = team.leave(1, "you left the team")
	if problem == "":
		problem = team.rejoin(1)
	if problem == "":
		problem = team.press_on(1)
	if problem == "":
		problem = team.pick(1)
	var host: CoopRun = team.pilots[0].flight().coop_run if problem == "" else null
	if problem == "" and not team.until(func() -> bool: return host.vote.votes.has(1)):
		problem = "the vote of the pilot who came back never counted"
	if problem == "" and host.chose != "":
		problem = "the vote of the pilot who came back chose alone"
	if problem == "":
		problem = team.pick(0)
	if problem == "" and not team.until(func() -> bool: return team.flies(0, 1) and team.flies(1, 1)):
		problem = "the team did not fly level 2 together"
	team.stop()
	return problem
