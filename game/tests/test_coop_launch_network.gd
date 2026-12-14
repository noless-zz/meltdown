extends RefCounted

## Launching a co-op game from the lobby on the network (#2297 part 4, MP-3,
## MP-4): the host opens its game and launches; the launch reaches each joiner
## in lobby order with the game's port, each joins the game at that port and
## is welcomed to the ship of their place in the lobby, so they fly their own
## fitting; once all are in, the agreed sim steps and the lobby is closed.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const LEVEL_SEED: int = 7
const RUN_SEED: int = 2297
const TRIES: int = 2000


func test_each_joiner_flies_the_ship_of_their_place_in_the_lobby() -> String:
	var lobby: CoopLobbyHost = CoopLobbyHost.new()
	if lobby.start("Noa", _ship(20.0), 0, "127.0.0.1", "127.0.0.1", 9) != "":
		return "the lobby could not open"
	var guests: Array[CoopLobbyGuest] = []
	for speed: float in [22.0, 24.0]:
		var guest: CoopLobbyGuest = CoopLobbyGuest.new()
		guest.start("127.0.0.1", lobby.port, "Pilot", _ship(speed))
		guests.append(guest)
		# One at a time, so the lobby's order is the order written here.
		_until(lobby, guests, [], func() -> bool: return guest.is_in())
	for guest: CoopLobbyGuest in guests:
		guest.set_ready(true)
	lobby.set_ready(true)
	_until(lobby, guests, [], func() -> bool: return lobby.lobby.launch_problem() == "")
	var problem: Array[String] = []
	var source: Replay = ServerMain.header_for(LEVEL_SEED, 1, problem)
	var ships: Array[String] = []
	for player: CoopLobbyPlayer in lobby.lobby.players:
		ships.append(player.ship)
	var host: HostedCoop = HostedCoop.new()
	var opened: String = host.open(CoopLaunch.new(RUN_SEED, LEVEL_SEED, ships).header(source, problem),
		ShipInputSource.new(), "127.0.0.1")
	if opened != "":
		return opened
	if lobby.launch(RUN_SEED, LEVEL_SEED, host.port()) == null:
		return lobby.lobby.refusal
	host.lobby = lobby
	var games: Array[HostedCoop] = [host]
	var joined: Array[HostedCoop] = [null, null]
	var started: bool = _until(null, guests, games, func() -> bool:
		for index: int in guests.size():
			var launched: CoopLaunch = guests[index].lobby.launched
			if joined[index] == null and launched != null:
				var game: HostedCoop = HostedCoop.new()
				var why: String = game.join(launched.header(source, problem), ShipInputSource.new(),
					"127.0.0.1", launched.game_port)
				if why != "":
					problem.append(why)
				joined[index] = game
				games.append(game)
		return not host.waiting() and host.sim().tick > 10 and joined[1] != null and not joined[1].waiting())
	var result: String = ""
	if not problem.is_empty():
		result = problem[0]
	elif not started:
		result = "the game did not start: %s" % host.problems()
	elif host.lobby != null:
		result = "the lobby stayed open after everyone was in"
	else:
		for index: int in joined.size():
			var game: HostedCoop = joined[index]
			if game.client.own_ship != index + 1:
				result = "joiner %d flies ship %d" % [index + 1, game.client.own_ship]
			elif not is_equal_approx(game.client.sim.ships[index + 1].max_speed, 22.0 + 2.0 * index):
				result = "joiner %d's ship flies at %.1f" % [index + 1, game.client.sim.ships[index + 1].max_speed]
			elif game.problems() != "":
				result = game.problems()
	for game: HostedCoop in games:
		game.stop()
	for guest: CoopLobbyGuest in guests:
		guest.stop()
	return result


## Polls the lobby, the guests and ticks the games until `done` holds.
func _until(lobby: CoopLobbyHost, guests: Array[CoopLobbyGuest], games: Array[HostedCoop],
		done: Callable) -> bool:
	for tries: int in TRIES:
		if lobby != null:
			lobby.poll(0.0)
		for guest: CoopLobbyGuest in guests:
			guest.poll()
		for game: HostedCoop in games.duplicate():
			game.tick()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func _ship(speed: float) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))
	data["max_speed"] = speed
	var tuning: ShipTuning = ShipTuning.parse_json(JSON.stringify(data))
	return ReplayShipLines.ship_text(tuning, ShipLoadout.from_data({"primary": []}))
