class_name HostedCoop
extends RefCounted

## A headset hosting a co-op game for its own player (#2311, PRF-9, MP-3):
## the `NetHost` runs here over 127.0.0.1, the player's own `NetClient`
## connects to it first and so flies ship 0 with prediction, and the other
## ships are flown by `NetBot`s (scripted players with no sim of their own) or
## by remote headsets. The scene draws `sim()`, the player's predicted sim, and
## `others`, copied from the agreed sim after each agreed tick (#2306, MP-2). Everything runs only when `tick` is called, once per local
## 60 Hz tick, so the work a hosting headset does is measured in its frames.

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
## Links holding packets back into the host and into the player (`condition`);
## empty for a clean 127.0.0.1.
var links: Array[NetLink] = []

## Calls to `tick`, which move the links' clocks on by a 60 Hz tick each.
var _ticks_run: int = 0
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
	client = NetClient.new(own_sim, own_source, "hosting")
	client.enable_prediction()
	others.follow(client)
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
	if not client.tick_local():
		_poll()
		if not client.tick_local():
			stalls += 1
			return false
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
	for bot: NetBot in bots:
		bot.stop()
	if client != null:
		client.stop()
	if host != null:
		host.stop()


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
	host.poll(elapsed_msec)
	for bot: NetBot in bots:
		bot.poll()
	if client != null:
		client.poll()


func _wait(done: Callable) -> bool:
	for wait: int in CONNECT_WAITS:
		if done.call():
			return true
		_poll(_waited_usec / 1000)
		_waited_usec %= 1000
		OS.delay_usec(WAIT_USEC)
		_waited_usec += WAIT_USEC
	return done.call()
