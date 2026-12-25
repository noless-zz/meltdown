class_name CoopNextLevel
extends RefCounted

## The step from one level of a co-op run to the next (#2391, RUN-1, MP-1,
## MP-2), split out of `CoopFlight` to keep it under 300 lines. Every peer's
## `CoopRun` is the same, so after an escape every peer offers the same shafts;
## the host takes the first valid pick from any player (decision record 0019,
## #2700), and the flight of the level it leads to is built here on every peer
## from the host's choice, never from a client's own panel.
##
## Host: the next flight hosts the chosen level and takes over the game of
## the level before (`CoopFlight.previous`), which hands the players on
## (`CoopHandoff`). Joiner: the host's next-level message names the shaft, the
## level's seed and the new game's port; `follow` takes the shaft into the run
## once this player's own escape has moved the run on, and the next flight
## joins that game. A message that does not fit this run ends the level for
## this pilot, who goes home, rather than flying a level the others do not.


## Call once per frame for the flight flown now. On the host it takes the
## first valid joiner pick (#2700); on a joiner it sends this player's pick to
## the host, then takes the host's next-level message into `flight`'s run once
## the run waits for the choice, acting once.
static func follow(flight: CoopFlight) -> void:
	var run: CoopRun = flight.coop_run
	if run == null or flight.end_reason != "" or flight.coop == null:
		return
	if flight.is_host():
		_take_joiner_picks(run, flight.coop.host)
		return
	if flight.coop.client != null:
		run.own_ship = flight.coop.client.own_ship
	if run.requested != run.requested_sent and flight.coop.client != null \
			and flight.coop.client.send_shaft_pick(run.state.level_index, run.requested):
		run.requested_sent = run.requested  # #2700: the host takes the first valid pick.
	if flight.next_port >= 0:
		return
	if flight.coop == null or flight.coop.client == null or not run.awaits_choice():
		return
	var message: Dictionary = flight.coop.client.next_level
	if message.is_empty():
		return
	var problem: String = run.take_host_choice(int(message["level_index"]), str(message["kind"]),
		int(message["picker"]))
	if problem == "" and int(message["level_seed"]) != run.state.current_level_seed():
		problem = "the host flies seed %d next, this run seed %d" % [message["level_seed"],
			run.state.current_level_seed()]
	if problem != "":
		flight.end_reason = "the run went out of step with the host: %s" % problem
		return
	flight.next_port = int(message["port"])


## Host: takes the first valid joiner pick once this host's choice is open
## (decision record 0019); picks made earlier wait, stale ones are dropped.
static func _take_joiner_picks(run: CoopRun, host: NetHost) -> void:
	if host == null or host.shaft_picks.is_empty():
		return
	if run.chose != "":
		host.shaft_picks.clear()
		return
	if not run.awaits_choice():
		return
	for pick: Dictionary in host.shaft_picks:
		if run.take_pick(int(pick["ship"]), int(pick["level_index"]), str(pick["kind"])):
			break
	host.shaft_picks.clear()


## The flight of the run's next level, once its shaft is chosen (and, on a
## joiner, the host's game for it is known); null before or without a run.
static func of(flight: CoopFlight) -> CoopFlight:
	var run: CoopRun = flight.coop_run
	# Only a shaft chosen past this flight's own level leads on (#2413).
	if flight.chosen_next != null or run == null or run.chose == "" or not run.active() \
			or run.state.level_index <= flight.level_index:
		return flight.chosen_next
	var next: CoopFlight = null
	if flight.is_host():
		next = CoopFlight.new()
		next.ships = flight.ships.duplicate()
		next.run_seed = flight.run_seed
		next.level_seed = run.state.current_level_seed()
	else:
		if flight.next_port < 0:
			return null
		var launch: CoopLaunch = CoopLaunch.new(flight.run_seed, run.state.current_level_seed(), flight.ships,
			flight.launched.levels)
		# A code-joined game's seat stays at the same local port; the relay moves it on.
		launch.game_port = flight.launched.game_port if flight.relay != null else flight.next_port
		next = CoopFlight.joining(launch, flight.address, flight.muted_ships)
		next.lobby_port = flight.lobby_port  # The run's door stays there (#2963).
		next.kept_ship = flight.coop.client.own_ship  # The same ship again (#2957).
		next.kept_token = flight.coop.client.rejoin_token
	next.muted_ships = flight.muted_ships.duplicate()
	next.coop_run = run
	next.level_index = run.state.level_index
	flight.chosen_next = next
	return next


## Leaves `flight` for `next`: the host's game and the room-code relay go on
## with `next` instead of closing with `flight`; a joiner's own old connection
## closes with `flight`, as it moves to the next game.
static func hand_on(flight: CoopFlight, next: CoopFlight) -> void:
	next.relay = flight.relay
	flight.relay = null
	if flight.coop != null:
		flight.coop.relay = null
		if flight.is_host():
			next.previous = flight.coop
			flight.coop = null
