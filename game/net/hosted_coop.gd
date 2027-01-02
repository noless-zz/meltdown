class_name HostedCoop
extends RefCounted

## A headset hosting a co-op game for its own player (#2311, PRF-9, MP-3):
## the `NetHost` runs here over 127.0.0.1, the player's own `NetClient`
## connects to it first and so flies ship 0 with prediction, and the other
## ships are flown by `NetBot`s (scripted players with no sim of their own) or
## by remote headsets. The scene draws `sim()`, the player's predicted sim, and
## `others`, guessed with it and smoothed (`NetOthers`, #2964). Everything runs
## only when `tick` is called, once per local 60 Hz tick, so the work a hosting
## headset does is measured in its frames. `HostedCoopOpening` starts it (#3029).

var host: NetHost = null
var client: NetClient = null
var bots: Array[NetBot] = []
var others: NetOthers = NetOthers.new()
## Local ticks that could not be flown because the agreed sim lagged.
var stalls: int = 0
## Sets how fast this player's ticks are flown, so that it stays no further ahead of
## the agreed game than it must (#3095).
var lead: LeadKeeper = LeadKeeper.new()
## True when the latest `tick` flew nothing because none was due at `lead.pace`.
var rested: bool = false
## Links holding packets back into host and player (`condition`); empty for a clean 127.0.0.1.
var links: Array[NetLink] = []
## The lobby the game was launched from (`CoopLobbyHost`, #2297 part 4): it hands the
## launch to each joiner in turn until every player is in, then is closed; null when none.
var lobby: CoopLobbyHost = null
## Joiner: the lobby the launch came from, kept until the game starts, so that the host
## knows at once when they are gone (#3148) and they when there is no game after all (#3331).
var lobby_guest: CoopLobbyGuest = null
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
## Host: the run's door for a dropped player on the lobby's port, once the lobby is
## done (`CoopRunDoor`, #2963); it moves on with the game. Null when none.
var run_door: CoopRunDoor = null
## Host: the door's RUN_AT for this level's game; empty until the flight sets it.
var where: PackedByteArray = PackedByteArray()
## Called once a joiner's host has said which ship this player flies (#2994).
var welcomed: Callable = func() -> void: pass

## Calls to `tick`, which move the links' clocks on by a 60 Hz tick each.
var _ticks_run: int = 0
## A joiner takes the other ships once welcomed, in `tick`.
var _others_due: bool = false


## Hosts `header`, a replay header with no ticks and one ship per player, on
## a free port: ship 0 flies `own_source`, ship `i + 1` the bot of
## `bot_sources[i]`, with `bot_heads[i]` (a Callable taking the tick) as its
## head when given. Returns "" or why it could not start.
func start(header: Replay, own_source: ShipInputSource, bot_sources: Array[ShipInputSource],
		bot_heads: Array[Callable] = []) -> String:
	return HostedCoopOpening.new(self, _poll).start(header, own_source, bot_sources, bot_heads)


## Hosts `header` for players on other headsets (#2297 part 4): the host
## listens on `listen_port` of `listen_address` (0 for any free port, "*" for
## every interface), and this player's client flies ship 0. Waits only for
## this player's welcome: the others join while the game is flown, and the
## agreed sim starts once all have (`waiting`). With `before`, the game of the
## run's level before, each player keeps the ship they flew there (#2957).
## Returns "" or why not.
func open(header: Replay, own_source: ShipInputSource, listen_address: String = "*",
		listen_port: int = 0, before: HostedCoop = null) -> String:
	return HostedCoopOpening.new(self, _poll).open(header, own_source, listen_address, listen_port, before)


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
	var problem: String = HostedCoopOpening.new(self, _poll).join(header, own_source, address, port)
	if problem.is_empty():
		_others_due = true
	return problem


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
## False when none was flown: the game has not started, the host is too far
## behind, or none was due yet (`rested`).
func tick() -> bool:
	# The host's voice budget runs on this time (#2310): net/ reads no clock.
	_poll(_advance_links())
	if _others_due and client.own_ship >= 0:
		_others_due = false
		others.take(client.sim, client.own_ship, client.heads)
		welcomed.call()
	rested = not lead.pass_tick(client)
	if rested:
		return false
	if not fly_tick():
		_poll()
		if not fly_tick():
			stalls += 0 if lead.holds(client) else 1
			return false
	return true


## Flies the player's ship one tick ahead, and draws the others with it (#2964).
func fly_tick() -> bool:
	if lead.holds(client):
		return false
	others.before_tick(client)
	var next: int = client.prediction.local_tick
	if not client.tick_local():
		return false
	lead.flew(next)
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
	if lobby_guest != null:
		lobby_guest.stop()
		lobby_guest = null
	if run_door != null:
		run_door.stop()
		run_door = null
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
			# Everyone is in the game: the lobby's port answers a dropped player from now on.
			run_door = CoopRunDoor.new(lobby.hand_over())
			lobby = null
	if run_door != null and host != null:
		run_door.poll(host.slots, host.sim.ships.size(), where)
	if handoff != null and handoff.poll(host, elapsed_msec):
		handoff = null
	for bot: NetBot in bots:
		bot.poll()
	if relay != null:
		relay.poll()
	if lobby_guest != null:
		lobby_guest.keep_open()  # Before the client, as the host says why before it closes the game.
	if client != null:
		# A relay's cuts are in its own connections (#3005).
		client.poll(elapsed_msec if host == null and relay == null else 0)
	if lobby_guest != null and not waiting():
		lobby_guest.stop()
		lobby_guest = null
