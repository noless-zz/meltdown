extends RefCounted

## A co-op team with a player who joined by room code flies its whole run of
## three levels (#3007, MP-4, MP-1, RUN-1, MP-8): a room server, the host, ship 1
## joined by address and ship 2 by code through the relay, all in this process
## over 127.0.0.1. The relay seat is taken once, in the lobby, and must carry
## every later level's game too. Every pilot flies the shipped ship with its
## weapons, whose launch crosses the relay as parts (#3047).

const RUN_SEED: int = 3007
const PARTS: GDScript = preload("res://tests/test_relay_parts.gd")
const BY_ADDRESS: int = 1
const BY_CODE: int = 2
const TICKS: int = 180


func test_a_team_with_a_code_joined_player_flies_all_three_levels() -> String:
	var team: CoopCodeTeam = _team()
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = _fly_level(team, 0)
	if problem == "":
		problem = _on_to(team, 1, BY_CODE)  # This pick reaches the host through the relay.
	if problem == "":
		problem = _on_to(team, 2, BY_ADDRESS)
	if problem == "":
		problem = _end_run(team)
	if problem == "":
		team.go_home(0)  # The host first: the player by code still holds their seat.
		if not team.server_holds(0, 0):
			problem = "with the host home the server holds %d rooms, %d seats" % [
				team.service.registry.open_rooms(), team.service.relay.seated()]
	team.stop()
	return problem


func test_the_player_by_code_flies_on_when_the_one_by_address_has_gone() -> String:
	var team: CoopCodeTeam = _team()
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = _fly_level(team, 0)
	if problem == "":
		problem = team.drop(BY_ADDRESS)
	if problem == "":
		problem = _on_to(team, 1, BY_CODE)
	if problem == "":
		problem = _on_to(team, 2, BY_CODE)
	if problem == "" and not team.flights[0].coop.host.slots.is_empty(BY_ADDRESS):
		problem = "the player who left does not count as dropped"
	if problem == "":
		problem = _end_run(team)
	if problem == "":
		team.go_home(BY_CODE)  # The player by code first: the room outlives the seat.
		if not team.server_holds(1, 0):
			problem = "the seat stayed taken after its player went home"
	if problem == "":
		team.go_home(0)
		if not team.server_holds(0, 0):
			problem = "the room stayed open after the host went home"
	team.stop()
	return problem


## Everyone there escapes, `picker` picks, and all fly level index `level`.
func _on_to(team: CoopCodeTeam, level: int, picker: int) -> String:
	var problem: String = team.pick_from(picker)
	for player: int in range(1, team.flights.size()):
		if problem == "" and not team.idle.has(player):
			problem = team.bring(player)
	return problem if problem != "" else _fly_level(team, level)


## Flies the level in step, and checks that all fly the run's level index
## `level` in their own ship and that the one by code still does so by relay.
func _fly_level(team: CoopCodeTeam, level: int) -> String:
	var name: String = "level %d" % (level + 1)
	var relayed: int = team.relayed_bytes(BY_CODE)
	var problem: String = team.fly_in_step(TICKS)
	if problem != "":
		return "%s: %s" % [name, problem]
	var sim: Sim = team.flights[0].coop.host.sim
	var level_seed: int = team.flights[0].coop_run.state.current_level_seed()
	for player: int in team.flights.size():
		if team.idle.has(player):
			continue
		var flight: CoopFlight = team.flights[player]
		if flight.level_index != level or flight.level_seed != level_seed or flight.coop.client.own_ship != player:
			return "%s: player %d flies ship %d on level index %d, seed %d; the run's seed is %d" % [name, player,
				flight.coop.client.own_ship, flight.level_index, flight.level_seed, level_seed]
		if flight.coop.handoff != null:
			return "%s: the game of the level before stayed open" % name
		if sim.ships[player].orientation.is_equal_approx(sim.start_orientations[player]):
			return "%s: player %d's turning never reached the host" % [name, player]
	# On one machine a joiner could reach the host's port without the relay.
	if team.relayed_bytes(BY_CODE) <= relayed or team.relayed_bytes(BY_ADDRESS) != 0:
		return "%s: the wrong player flies through the relay" % name
	if not team.server_holds(1, 1):
		return "%s: the server holds %d rooms and %d seats" % [name, team.service.registry.open_rooms(),
			team.service.relay.seated()]
	if team.service.error != "" or team.service.budget.dropped > 0:
		return "%s: the relay dropped %d packets: %s" % [name, team.service.budget.dropped, team.service.error]
	return ""


## Everyone there escapes the last level: no shaft follows, for any of them.
func _end_run(team: CoopCodeTeam) -> String:
	for player: int in team.flights.size():
		if team.idle.has(player):
			continue
		var flight: CoopFlight = team.flights[player]
		if not flight.coop_run.escape_for_choice({}).is_empty() or CoopNextLevel.of(flight) != null:
			return "player %d's run goes on after its third level" % player
	return ""


func _team() -> CoopCodeTeam:
	var team: CoopCodeTeam = CoopCodeTeam.new()
	team.by_code = [BY_CODE]
	team.ship_text = PARTS.armed_ship()
	return team
