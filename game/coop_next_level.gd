class_name CoopNextLevel
extends RefCounted

## The step from one level of a co-op run to the next (#2391, RUN-1, MP-1,
## MP-2), split out of `CoopFlight` to keep it under 300 lines. Every peer's
## `CoopRun` is the same, so after an escape every peer offers the same shafts;
## the team votes and the host counts (decision record 0024, #3151), and the
## flight of the level it leads to is built here on every peer from the host's
## choice, never from a client's own panel.
##
## Host: the next flight hosts the chosen level and takes over the game of
## the level before (`CoopFlight.previous`), which hands the players on
## (`CoopHandoff`). Joiner: the host's next-level message names the shaft, the
## level's seed and the new game's port; `follow` takes the shaft into the run
## once this player's own escape has moved the run on, and the next flight
## joins that game. A message that does not fit this run ends the level for
## this pilot, who goes home, rather than flying a level the others do not.


## Call once per frame for the flight flown now, before its shaft panel. On the
## host it counts the votes (#3151); on a joiner it sends this player's vote to
## the host, takes what the host says of the vote, and then the host's next-level
## message into `flight`'s run once the run waits for the choice, acting once.
static func follow(flight: CoopFlight) -> void:
	var run: CoopRun = flight.coop_run
	if run == null or flight.end_reason != "" or flight.coop == null:
		return
	if CoopRunSuspend.follow(flight):
		return  # The host has put the run by (#3209): no vote and no next level.
	if flight.is_host():
		_count_votes(run, flight.coop.host)
		return
	if flight.coop.client != null:
		run.own_ship = flight.coop.client.own_ship
	if run.requested != run.requested_sent and flight.coop.client != null \
			and flight.coop.client.send_shaft_pick(run.state.level_index, run.requested):
		run.requested_sent = run.requested  # A changed vote goes again (#3151).
	if flight.next_port >= 0:
		return
	if flight.coop == null or flight.coop.client == null or not run.awaits_choice():
		return
	var votes: Dictionary = flight.coop.client.shaft_votes
	if not votes.is_empty() and int(votes["level_index"]) == run.state.level_index:
		run.vote.hear(votes)
	var message: Dictionary = flight.coop.client.next_level
	if message.is_empty():
		return
	var problem: String = run.take_host_choice(int(message["level_index"]), str(message["kind"]),
		int(message["picker"]), bool(message["tied"]))
	if problem == "" and int(message["level_seed"]) != run.state.current_level_seed():
		problem = "the host flies seed %d next, this run seed %d" % [message["level_seed"],
			run.state.current_level_seed()]
	if problem != "":
		flight.end_reason = "the run went out of step with the host: %s" % problem
		return
	flight.next_port = int(message["port"])


## Host: counts the votes once this host's choice is open, and tells the joiners
## each change of the votes and of the seconds left. Votes sent earlier wait, so
## the time to vote starts when the host's own pilot can vote too.
static func _count_votes(run: CoopRun, host: NetHost) -> void:
	if host == null:
		return
	if run.chose != "":
		host.shaft_picks.clear()
		return
	if not run.awaits_choice():
		return
	for pick: Dictionary in host.shaft_picks:
		run.take_vote(int(pick["ship"]), int(pick["level_index"]), str(pick["kind"]))
	host.shaft_picks.clear()
	run.count_votes(host.present_ships(), host.time_msec)
	if run.vote.votes.is_empty() and run.votes_told.is_empty():
		return
	var told: PackedByteArray = NetSessionMessages.encode_shaft_votes(run.state.level_index, run.vote.votes,
		maxi(run.vote.seconds_left, 0))
	if told == run.votes_told:
		return
	run.votes_told = told
	for ship: int in run.pilots:
		if ship != run.own_ship:
			host.send_to_ship(ship, told)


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
		next.friendly_fire = flight.friendly_fire
		next.run_seed = flight.run_seed
		next.level_seed = run.state.current_level_seed()
	else:
		if flight.next_port < 0:
			return null
		# A code-joined game's seat stays at the same local port; the relay moves it on.
		var port: int = flight.launched.game_port if flight.relay != null else flight.next_port
		next = CoopFlight.joining(flight.launched.for_level(run.state.current_level_seed(), port),
			flight.address, flight.muted_ships)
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
