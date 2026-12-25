class_name HostedCoopOpening
extends RefCounted

## Starts a `HostedCoop`: builds the level, opens the host's port, connects this
## player's own client and, in a game with bots, the bots, and waits for those who
## must be in first. Made for one call and then let go; what it sets up is the
## game's. The game's `_poll` is handed over as a `Callable`, as `NetHostDoor` is
## given the host's `send`, so a game that polls in its own way still does.

## A stuck connection fails `start` after this many waits of `WAIT_USEC`
## (about five seconds) instead of hanging; counted, not timed, so the net
## layer reads no clock (ARC-1).
const CONNECT_WAITS: int = 25000
const WAIT_USEC: int = 200

var _game: HostedCoop
## `HostedCoop._poll`, taking the milliseconds since the last call.
var _poll: Callable
## Microseconds waited in `start` not yet handed to the host as whole msec.
var _waited_usec: int = 0


func _init(game: HostedCoop, poll: Callable) -> void:
	_game = game
	_poll = poll


## See `HostedCoop.start`.
func start(header: Replay, own_source: ShipInputSource, bot_sources: Array[ShipInputSource],
		bot_heads: Array[Callable]) -> String:
	if header == null or not header.frames.is_empty() or header.ship_count != bot_sources.size() + 1:
		return "hosting needs a header with no ticks and one ship per player"
	var host_sim: Sim = header.run()
	var own_sim: Sim = header.run()
	if host_sim == null or own_sim == null:
		return "the level could not be built: %s" % header.run_error
	_game.host = NetHost.new(host_sim, "hosting")
	if _game.host.start() != OK:
		return "the host could not open a port: %s" % _game.host.error
	_new_client(own_sim, own_source)
	if _game.client.connect_to(_game.host.port) != OK:
		return _game.client.error
	if not _wait(func() -> bool: return _game.client.own_ship >= 0 or not _game.client.refusal.is_empty()):
		return "the player's own client was not welcomed: %s" % _game.client.refusal
	for index: int in bot_sources.size():
		var bot: NetBot = NetBot.new(bot_sources[index], "bot-%d" % (index + 1))
		if index < bot_heads.size():
			bot.head_source = bot_heads[index]
		if bot.connect_to(_game.host.port) != OK:
			return bot.error
		_game.bots.append(bot)
	if not _wait(func() -> bool: return _game.host.started):
		return "only %d of %d players joined" % [_game.host.client_count(), header.ship_count]
	_game.others.take(_game.client.sim, _game.client.own_ship, _game.client.heads)
	return ""


## See `HostedCoop.open`.
func open(header: Replay, own_source: ShipInputSource, listen_address: String, listen_port: int,
		before: HostedCoop) -> String:
	if header == null or not header.frames.is_empty():
		return "hosting needs a header with no ticks"
	var host_sim: Sim = header.run()
	if host_sim == null:
		return "the level could not be built: %s" % header.run_error
	_game.host = NetHost.new(host_sim, "hosting")
	if _game.host.start(listen_port, listen_address) != OK:
		return "the host could not open a port: %s" % _game.host.error
	if before != null:
		_game.run_door = before.run_door  # The run's door stays on its port (#2963).
		before.run_door = null
		_game.host.door.keep_seats(before.host.slots)
		_game.take_ship(0, _game.host.slots.token(0))
	return _connect_own(header, own_source, "127.0.0.1", _game.host.port)


## See `HostedCoop.join`.
func join(header: Replay, own_source: ShipInputSource, address: String, port: int) -> String:
	if header == null or not header.frames.is_empty():
		return "joining needs a header with no ticks"
	return _connect_own(header, own_source, address, port, false)


func _connect_own(header: Replay, own_source: ShipInputSource, address: String, port: int,
		wait: bool = true) -> String:
	var own_sim: Sim = header.run()
	if own_sim == null:
		return "the level could not be built: %s" % header.run_error
	_new_client(own_sim, own_source)
	if _game.client.connect_to(port, address) != OK:
		return _game.client.error
	if not wait:
		return ""
	if not _wait(func() -> bool: return _game.client.own_ship >= 0 or not _game.client.refusal.is_empty() \
			or _game.client.disconnected):
		return "no answer from the game at %s:%d" % [address, port]
	if _game.client.own_ship < 0:
		return "the game did not let this player in: %s" % _game.client.refusal
	_game.others.take(_game.client.sim, _game.client.own_ship, _game.client.heads)
	return ""


## The player's own client, its input behind `away`, taking back a dropped
## ship when `rejoin_ship` is set (#2393).
func _new_client(own_sim: Sim, own_source: ShipInputSource) -> void:
	_game.away = HeadsetAway.new(own_source, true)
	_game.client = NetClient.new(own_sim, _game.away, "hosting")
	# Held by the client for the whole game, so it captures the game and not this object.
	var game: HostedCoop = _game
	_game.client.heads.away_source = func() -> bool: return game.away.away
	_game.client.enable_prediction()
	if _game.rejoin_ship >= 0:
		_game.client.rejoin_as(_game.rejoin_ship, _game.rejoin_token, not _game.next_level)
	if _game.next_level:
		_game.client.heads.expect_all(own_sim.ships.size())
	_game.others.follow(_game.client)


func _wait(done: Callable) -> bool:
	for wait: int in CONNECT_WAITS:
		if done.call():
			return true
		_poll.call(_waited_usec / 1000)
		_waited_usec %= 1000
		OS.delay_usec(WAIT_USEC)
		_waited_usec += WAIT_USEC
	return done.call()
