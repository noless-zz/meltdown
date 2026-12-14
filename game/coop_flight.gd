class_name CoopFlight
extends RefCounted

## A co-op level launched from the base's Co-op station (#2297 part 4, MP-3,
## MP-4, MP-9): the hub hands it to `LevelStart`, which builds the level for
## this player alone (`level_path`) and then calls `fly`, which turns that
## session into the co-op game. The host opens the game on the network and
## launches the lobby with its port; a joiner joins the game at the address it
## reached the lobby on. Either way the session then flies through
## `LocalSession.fly_hosted`, so the view, the other ships and voice follow
## as they do for a hosted game. Lobby mutes go to the voice inbox by ship.
##
## It sits beside `main.gd` because it joins the station's lobby to the
## scene's session. It writes no simulation state (MP-2): the game's sims are
## built from the launch's header.

const LOG_PREFIX: String = "Meltdown: co-op:"

## The host's open lobby; null on a joiner.
var lobby_host: CoopLobbyHost = null
## A joiner's launch, from the host; null on the host.
var launched: CoopLaunch = null
## The host's address, as the joiner reached its lobby.
var address: String = ""
## The room-code relay a code-joined game passes through (#2297); null on
## this network. The game polls and closes it.
var relay: CoopRelay = null
## Ships whose voices this player muted in the lobby.
var muted_ships: Array[int] = []
var run_seed: int = 0
var level_seed: int = 0
## The game once `fly` has started it; null before or when it failed.
var coop: HostedCoop = null


static func hosting(lobby: CoopLobbyHost, muted: Array[int]) -> CoopFlight:
	var flight: CoopFlight = CoopFlight.new()
	flight.lobby_host = lobby
	flight.muted_ships = muted
	return flight


## A joiner's flight from the host's `launch`, reached at `host_address`.
static func joining(launch: CoopLaunch, host_address: String, muted: Array[int]) -> CoopFlight:
	var flight: CoopFlight = CoopFlight.new()
	flight.launched = launch
	flight.address = host_address
	flight.muted_ships = muted
	flight.run_seed = launch.run_seed
	flight.level_seed = launch.level_seed
	return flight


func is_host() -> bool:
	return lobby_host != null


## The level this player's session is built from: the launch's seed, drawn
## the same on every headset.
func level_path() -> String:
	return LevelSwitch.SEED_PREFIX + str(level_seed)


## Turns `session`, built from `level_path` for this player alone, into the
## co-op game, `input` flying this player's ship. Returns "" or why not; on a
## problem nothing is left open and `session` flies alone.
func fly(session: LocalSession, input: ShipInputSource) -> String:
	var problem: Array[String] = []
	var source: Replay = ServerMain.header_for(level_seed, 1, problem)
	var header: Replay = null
	if source != null:
		header = (_host_launch() if is_host() else launched).header(source, problem)
	if header == null:
		stop()
		return problem[0] if not problem.is_empty() else "the co-op level could not be built"
	coop = HostedCoop.new()
	coop.relay = relay
	var why: String = coop.open(header, input) if is_host() else \
		coop.join(header, input, address, launched.game_port)
	if why == "" and is_host():
		if relay != null:
			relay.game_port = coop.port()  # Joiners move on to the game through their seats.
		if lobby_host.launch(run_seed, level_seed, coop.port()) == null:
			why = lobby_host.lobby.refusal
		else:
			coop.lobby = lobby_host  # Hands the launch to each joiner in turn, then closes.
			lobby_host = null
	if why != "":
		stop()
		return why
	for ship: int in muted_ships:
		coop.client.voice.inbox.mute(ship, true)
	session.fly_hosted(coop)
	print("%s %s seed %d for %d players" % [LOG_PREFIX, "hosting" if launched == null else "joined",
		level_seed, header.ship_count])
	return ""


## Closes whatever is open: the lobby, the game.
func stop() -> void:
	if lobby_host != null:
		lobby_host.stop()
		lobby_host = null
	if coop != null:
		coop.stop()
		coop = null
	if relay != null:
		relay.stop()
		relay = null


## The host's launch as it will be sent: the lobby's players' ships in order.
func _host_launch() -> CoopLaunch:
	var ships: Array[String] = []
	for player: CoopLobbyPlayer in lobby_host.lobby.players:
		ships.append(player.ship)
	return CoopLaunch.new(run_seed, level_seed, ships)
