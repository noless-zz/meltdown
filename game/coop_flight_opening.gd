class_name CoopFlightOpening
extends RefCounted

## Opens a co-op flight's game on the network (MP-3, MP-4, MP-8), split out of
## `CoopFlight` to keep it under 250 lines (#3253). `CoopFlight.fly` calls it once
## the level's header is built. The host opens its game and sends the players to
## it: the lobby's on the level the team was launched on, the old game's on a run's
## next level (`CoopHandoff`). A joiner joins the host's game, taking back the ship
## it had when it returns or follows.
##
## Static; it writes no simulation state.


## Opens or joins the game of `flight`, whose `coop` is made and has its relay, with
## `header`'s level and `input` flying this player's ship. Returns "" or why not; the
## flight then closes what was left open.
static func open(flight: CoopFlight, header: Replay, input: ShipInputSource) -> String:
	var coop: HostedCoop = flight.coop
	var run: CoopRun = flight.coop_run
	if flight.rejoin != null:
		coop.rejoin_ship = flight.rejoin.ship
		coop.rejoin_token = flight.rejoin.token
	elif flight.kept_ship >= 0:
		coop.take_ship(flight.kept_ship, flight.kept_token)
	coop.lobby_guest = flight.lobby_guest
	flight.lobby_guest = null
	var why: String = coop.open(header, input, "*", flight.listen_port, flight.previous) if flight.is_host() \
		else coop.join(header, input, flight.address, flight.launched.game_port)
	if why == "" and flight.is_host():
		coop.where = CoopRunCatchUp.where(flight)  # What the run's door tells a dropped player (#2963).
		if flight.relay != null:
			if flight.previous != null:
				flight.relay.host.phases += 1  # Each seat moves on once more, to this level's game.
			flight.relay.game_port = coop.port()  # Joiners move on to the game through their seats.
		if flight.previous != null:
			coop.handoff = CoopHandoff.new(flight.previous, NetSessionMessages.encode_next(flight.level_index,
				run.chose, flight.level_seed, coop.port(), run.chosen_by, run.vote.tied))
			flight.previous = null
		elif flight.lobby_host.launch(flight.run_seed, flight.level_seed, coop.port(), flight.run_levels()) == null:
			why = flight.lobby_host.lobby.refusal
		else:
			CoopRunRelaunch.name_level(flight.lobby_host.lobby.launched, run)
			if flight.relay != null:
				flight.lobby_host.lobby.launched.seat_phase = flight.relay.host.phases - 1
			coop.lobby = flight.lobby_host  # Hands the launch to each joiner in turn, then closes.
			flight.lobby_host = null
	return why
