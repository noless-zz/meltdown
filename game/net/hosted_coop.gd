class_name HostedCoop
extends RefCounted

## A headset hosting a co-op game for its own player (#2311, PRF-9, MP-3):
## the `NetHost` runs here over 127.0.0.1, the player's own `NetClient`
## connects to it first and so flies ship 0 with prediction, and the other
## ships are flown by `NetBot`s (scripted players with no sim of their own) or
## by remote headsets. The scene draws `sim()`, the player's predicted sim, and
## `others`, guessed with it and smoothed (`NetOthers`, #2964). Everything runs
## only when `tick` is called, once per local 60 Hz tick, so the work a hosting
## headset does is measured in its frames.

## A stuck connection fails `start` after this many waits of `WAIT_USEC`
## (about five seconds) instead of hanging; counted, not timed, so the net
## layer reads no clock (ARC-1).
const CONNECT_WAITS: int = 25000
const WAIT_USEC: int = 200

var host: NetHost = null
var client: NetClient = null
var bots: Array[NetBot] = []
var others: NetOthers = NetOthers.new()
## Local ticks that could not be flown because the agreed sim lagged.
var stalls: int = 0
## Links holding packets back into host and player (`condition`); empty for a clean 127.0.0.1.
var links: Array[NetLink] = []
## The lobby the game was launched from (`CoopLobbyHost`, #2297 part 4): it hands the
## launch to each joiner in turn until every player is in, then is closed; null when none.
var lobby: CoopLobbyHost = null
## The room-code relay a code-joined game passes through, polled with the game
## (`CoopRelay`, #2297); null when everyone is on this network.
var relay: CoopRelay = null
## Set before `join` to take back a dropped player's ship with its token
## (#2393, MP-8): the client asks the host for its ship and state (`NetClient.rejoin_as`).
var rejoin_ship: int = -1
var rejoin_token: int = 0
## True when that ship was flown in the run's level before and is taken in the
## next one's new game (`CoopHandoff`, #2957).
var next_level: bool = false
## This player's headset off or on (#2394, PLT-7), between their input and the client: while
## away the ship gets neutral input, the game goes on, and the head message tells the others.
var away: HeadsetAway = null
## The game of the level before, handing its players on to this one
## (`CoopHandoff`, #2391); null when none or once everyone is in.
var handoff: CoopHandoff = null
## Called once a joiner's host has said which ship this player flies (#2994).
var welcomed: Callable = func() -> void: pass

## Calls to `tick`, which move the links' clocks on by a 60 Hz tick each.
var _ticks_run: int = 0
## A joiner takes the other ships once welcomed, in `tick`.
var _others_due: bool = false
## Microseconds waited in `start` not yet handed to the host as whole msec.
var _waited_usec: int = 0


## Hosts `header`, a replay header with no ticks and one ship per player, on
## a free port: ship 0 flies `own_source`, ship `i + 1` the bot of
## `bot_sources[i]`, with `bot_heads[i]` (a Callable taking the tick) as its
## head when given. Returns "" or why it could not start.
func start(header: Replay, own_source: ShipInputSource, bot_sources: Array[ShipInputSource],
		bot_heads: Array[Callable] = []) -> String:
	if header == null or not header.frames.is_empty() or header.ship_count != bot_sources.size() + 1:
		return "hosting needs a header with no ticks and one ship per player"
	var host_sim: Sim = header.run()
	var own_sim: Sim = header.run()
	if host_sim == null or own_sim == null:
		return "the level could not be built: %s" % header.run_error
	host = NetHost.new(host_sim, "hosting")
	if host.start() != OK:
		return "the host could not open a port: %s" % host.error
	_new_client(own_sim, own_source)
	if client.connect_to(host.port) != OK:
		return client.error
	if not _wait(func() -> bool: return client.own_ship >= 0 or not client.refusal.is_empty()):
		return "the player's own client was not welcomed: %s" % client.refusal
	for index: int in bot_sources.size():
		var bot: NetBot = NetBot.new(bot_sources[index], "bot-%d" % (index + 1))
		if index < bot_heads.size():
			bot.head_source = bot_heads[index]
		if bot.connect_to(host.port) != OK:
			return bot.error
		bots.append(bot)
	if not _wait(func() -> bool: return host.started):
		return "only %d of %d players joined" % [host.client_count(), header.ship_count]
	others.take(client.sim, client.own_ship, client.heads)
	return ""


## Hosts `header` for players on other headsets (#2297 part 4): the host
## listens on `listen_port` of `listen_address` (0 for any free port, "*" for
## every interface), and this player's client flies ship 0. Waits only for
## this player's welcome: the others join while the game is flown, and the
## agreed sim starts once all have (`waiting`). With `before`, the game of the
## run's level before, each player keeps the ship they flew there (#2957).
## Returns "" or why not.
func open(header: Replay, own_source: ShipInputSource, listen_address: String = "*",
		listen_port: int = 0, before: HostedCoop = null) -> String:
	if header == null or not header.frames.is_empty():
		return "hosting needs a header with no ticks"
	var host_sim: Sim = header.run()
	if host_sim == null:
		return "the level could not be built: %s" % header.run_error
	host = NetHost.new(host_sim, "hosting")
	if host.start(listen_port, listen_address) != OK:
		return "the host could not open a port: %s" % host.error
	if before != null:
		host.door.keep_seats(before.host.slots)
		take_ship(0, host.slots.token(0))
	return _connect_own(header, own_source, "127.0.0.1", host.port)


## Before `open` or `join` in a run's next level: this player's client takes
## `ship`, flown in the level before, with its `token` (#2957).
func take_ship(ship: int, token: int) -> void:
	rejoin_ship = ship
	rejoin_token = token
	next_level = true


## Joins the game hosted at `address`:`port` with `header`, the run's header
## as the launch builds it (`CoopLaunch.header`); this player flies the ship
## the host welcomes them to. Waits for nothing: `tick` stalls until the
## welcome, and `join_problem` says if none came. Returns "" or why not.
func join(header: Replay, own_source: ShipInputSource, address: String, port: int) -> String:
	if header == null or not header.frames.is_empty():
		return "joining needs a header with no ticks"
	return _connect_own(header, own_source, address, port, false)


## Why a joiner was not let in: refused, or the game gone before the welcome; "" otherwise.
func join_problem() -> String:
	if client == null or client.own_ship >= 0:
		return ""
	if not client.refusal.is_empty():
		return client.refusal
	return "the game closed before letting this player in" if client.disconnected else ""


## True until every player is in and the agreed sim has started: the host's
## count of players, or, on a joiner, whether the agreed sim has stepped.
func waiting() -> bool:
	if host != null:
		return not host.started
	return client == null or client.sim.tick == 0


## The port the hosted game listens on; 0 on a joiner.
func port() -> int:
	return host.port if host != null else 0


## Holds every packet into the host and into the player's client back by
## `latency_msec` and loses `loss` of them, as `NetLink` does (#2286, MP-6,
## G5), so a hosted soak runs at the gate's 150 ms and 2% loss. Call it after
## `start`; the links' clocks move one tick per `tick`, stalled or not.
func condition(latency_msec: int, loss: float, link_seed: int, jitter_msec: int = 20) -> void:
	links = [NetLink.new(link_seed, latency_msec, loss, jitter_msec),
		NetLink.new(link_seed + 1, latency_msec, loss, jitter_msec)]
	host.link = links[0]
	client.link = links[1]


## The sim the player sees: their own ship flown ahead.
func sim() -> Sim:
	return client.prediction.predicted


## Handles the network for host, player and bots and flies one local tick.
## False when the tick could not be flown because the host is too far behind.
func tick() -> bool:
	# The host's voice budget runs on this time (#2310): net/ reads no clock.
	_poll(_advance_links())
	if _others_due and client.own_ship >= 0:
		_others_due = false
		others.take(client.sim, client.own_ship, client.heads)
		welcomed.call()
	if not fly_tick():
		_poll()
		if not fly_tick():
			stalls += 1
			return false
	return true


## Flies the player's ship one tick ahead, and draws the others with it (#2964).
func fly_tick() -> bool:
	others.before_tick(client)
	if not client.tick_local():
		return false
	others.after_tick(client)
	return true


## Problems seen by any end, joined; empty when none.
func problems() -> String:
	var found: Array[String] = []
	if host != null and not host.error.is_empty():
		found.append("host: " + host.error)
	if client != null and not client.error.is_empty():
		found.append("player: " + client.error)
	if client != null and not client.desyncs.is_empty():
		found.append("player desynced at tick %d" % client.desyncs[0]["tick"])
	for bot: NetBot in bots:
		if not bot.error.is_empty():
			found.append("bot %d: %s" % [bot.own_ship, bot.error])
	return "; ".join(found)


func stop() -> void:
	if handoff != null:
		handoff.stop()
		handoff = null
	if lobby != null:
		lobby.stop()
		lobby = null
	for bot: NetBot in bots:
		bot.stop()
	if client != null:
		client.stop()
	if host != null:
		host.stop()
	if relay != null:
		relay.stop()
		relay = null


## Moves the links on by one tick in whole milliseconds, so 60 ticks move a
## link one second, and returns those milliseconds.
func _advance_links() -> int:
	var msec: int = (_ticks_run + 1) * 1000 / 60 - _ticks_run * 1000 / 60
	_ticks_run += 1
	for link: NetLink in links:
		link.advance(msec)
	return msec


## `elapsed_msec` is the time since the last poll that the host is told about.
func _poll(elapsed_msec: int = 0) -> void:
	if host != null:
		host.poll(elapsed_msec)
	if lobby != null:
		lobby.poll(float(_ticks_run) / 60.0, host.client_count() if host != null else -1)
		if host != null and host.started:
			lobby.stop()  # Everyone is in the game: the lobby has nothing more to say.
			lobby = null
	if handoff != null and handoff.poll(host, elapsed_msec):
		handoff = null
	for bot: NetBot in bots:
		bot.poll()
	if relay != null:
		relay.poll()
	if client != null:
		# A relay's cuts are in its own connections (#3005).
		client.poll(elapsed_msec if host == null and relay == null else 0)


func _connect_own(header: Replay, own_source: ShipInputSource, address: String, port: int,
		wait: bool = true) -> String:
	var own_sim: Sim = header.run()
	if own_sim == null:
		return "the level could not be built: %s" % header.run_error
	_new_client(own_sim, own_source)
	if client.connect_to(port, address) != OK:
		return client.error
	if not wait:
		_others_due = true
		return ""
	if not _wait(func() -> bool: return client.own_ship >= 0 or not client.refusal.is_empty() \
			or client.disconnected):
		return "no answer from the game at %s:%d" % [address, port]
	if client.own_ship < 0:
		return "the game did not let this player in: %s" % client.refusal
	others.take(client.sim, client.own_ship, client.heads)
	return ""


## The player's own client, its input behind `away`, taking back a dropped
## ship when `rejoin_ship` is set (#2393).
func _new_client(own_sim: Sim, own_source: ShipInputSource) -> void:
	away = HeadsetAway.new(own_source, true)
	client = NetClient.new(own_sim, away, "hosting")
	client.heads.away_source = func() -> bool: return away.away
	client.enable_prediction()
	if rejoin_ship >= 0:
		client.rejoin_as(rejoin_ship, rejoin_token, not next_level)
	if next_level:
		client.heads.expect_all(own_sim.ships.size())
	others.follow(client)


func _wait(done: Callable) -> bool:
	for wait: int in CONNECT_WAITS:
		if done.call():
			return true
		_poll(_waited_usec / 1000)
		_waited_usec %= 1000
		OS.delay_usec(WAIT_USEC)
		_waited_usec += WAIT_USEC
	return done.call()
