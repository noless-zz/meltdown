class_name CoopReturnTeam
extends CoopShaftPilots

## Three pilots at their bases whose launches lead to no game (#3331), for
## `test_coop_lobby_return*`: on one network, or the two joiners by room code through a
## server in this process. Pilot 2 has muted pilot 3, the host has turned friendly fire on.

## Frames the team may take for what goes at once.
const SOON: int = 1200
const NEVER: String = "The co-op game did not start: "

var by_code: bool = false
var service: RoomService = RoomService.new(RoomRegistry.new(3331))
## A port of this machine in use, as another app would hold it.
var taken: ENetConnection = ENetConnection.new()
## Pilots whose headset is gone: no frame of theirs runs.
var gone: Array[int] = []
## What each lobby held before the launch: the players with their guns, and the cards.
var before: String = ""
var _clock: float = 0.0


func _init(team_seed: int, p_by_code: bool) -> void:
	super(team_seed)
	by_code = p_by_code
	pilots[0].stop()
	pilots[0] = CoopBasePilot.new(1, [team_seed, team_seed + 1, team_seed + 2])
	pilots.append(CoopBasePilot.new(3))
	ends.append(DestroyedWiring.new())
	taken.create_host_bound("*", 0, 1)


## Opens the lobby and lets both joiners in. "" or what went wrong.
func meet() -> String:
	if by_code and service.start(0, "127.0.0.1") != OK:
		return "the room server did not start: %s" % service.error
	for player: int in pilots.size():
		station(player).gathers = true
		station(player).server_address = "127.0.0.1" if by_code else ""
		station(player).server_port = service.port
	station(0).press(CoopStationRows.HOST)
	if by_code and not soon(func() -> bool: return station(0).room_code != ""):
		return "the host got no room code"
	for player: int in [1, 2]:
		if by_code:
			station(player).press(CoopStationRows.TYPE_CODE)
			for key: String in CoopCodePad.keys_for(station(0).room_code):
				station(player).press(CoopStationRows.KEY + key)
			station(player).press(CoopStationRows.JOIN_CODE)
		else:
			station(player).press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, station(0).lobby_host.port])
		if not soon(func() -> bool: return station(player).lobby != null):
			return "player %d never got in" % player
	station(0).press(CoopStationRows.FRIENDLY_FIRE)
	station(1).press(CoopStationRows.MUTE + "3")
	if not soon(func() -> bool: return _all([0, 1, 2], func(player: int) -> bool: return _cards_there(player, 3))):
		return "the base cards never went round"
	before = held([0, 1, 2])
	return ""


## Everyone gets ready and the host presses Launch, which brings the team together first.
func launch() -> String:
	for player: int in pilots.size():
		if not gone.has(player):
			station(player).press(CoopStationRows.READY)
	if not soon(func() -> bool: return station(0).lobby.launch_problem() == ""):
		return "the team was never ready: %s" % station(0).lobby.launch_problem()
	var refused: String = station(0).press(CoopStationRows.LAUNCH)
	return refused if refused != "" or station(0).lobby.gather.on else "the launch did not bring the team together"


## Frames until the host's launch has left the lobby, its game not open yet.
func launched() -> CoopFlight:
	for tries: int in TRIES:
		pilots[0].hub.step_coop(FRAME)
		if pilots[0].level_start.coop != null:
			return pilots[0].level_start.coop
		service.poll(_clock)
		for player: int in [1, 2]:
			_frame(player, false)
	return null


## Frames until `player` has their launch and holds it, as a headset that is still
## building the level does.
func on_the_way(player: int) -> CoopFlight:
	for tries: int in TRIES:
		for other: int in pilots.size():
			if other != player:
				_frame(other, false)
		_tick_server()
		pilots[player].hub.step_coop(FRAME)
		if pilots[player].level_start.coop != null:
			return pilots[player].level_start.coop
		OS.delay_usec(300)
	return null


## "" when `players` are home in one lobby that is as before the launch, nobody ready, and
## each reads why there was no game: `reasons` in their order.
func back(players: Array[int], reasons: Array[String]) -> String:
	if not soon(func() -> bool: return _all(players, func(player: int) -> bool:
			return pilots[player].hub.is_open() and station(player).lobby != null \
				and station(player).lobby.players.size() == players.size() and station(player).ended != "")):
		return "not everyone is back: %s" % [players.map(func(player: int) -> String: return "home %s, %s, %s" % [
			pilots[player].hub.is_open(), station(player).screen(), station_text(player)])]
	for index: int in players.size():
		var player: int = players[index]
		if station(player).screen() != CoopStationRows.LOBBY or not station_text(player).begins_with(NEVER + reasons[index]):
			return "player %d is at %s and reads \"%s\"" % [player, station(player).screen(), station_text(player)]
		if station(player).hosting != (player == 0) or station(player).rejoin != null:
			return "player %d hosts %s, with Rejoin %s" % [player, station(player).hosting, station(player).rejoin]
		if station(player).lobby.players.any(func(one: CoopLobbyPlayer) -> bool: return one.ready) \
				or station(player).lobby.gather.on or station(player).lobby.launched != null:
			return "player %d's lobby is not as before a launch" % player
		if player == 0 and station(0).lobby_host.beacon.targets().is_empty():
			return "the lobby is not announced on this network any more"
		if not station(player).lobby.friendly_fire or not _cards_there(player, players.size()):
			return "player %d lost friendly fire or a base card" % player
	if players.size() == 3 and held(players) != before:
		return "the lobbies hold\n%s\nand not\n%s" % [held(players), before]
	if players.has(1) and players.has(2) and (station(1).muted != {3: true} or not station(1).lobby.voice.inbox.is_muted(3)):
		return "pilot 2 mutes %s" % station(1).muted
	return ""


## "" when everyone still there flies level `index`, each on the ship of their place in the lobby.
func all_fly(index: int = 0) -> String:
	var players: Array = [0, 1, 2].filter(func(player: int) -> bool: return not gone.has(player))
	if not until(func() -> bool: return _all(players, func(player: int) -> bool: return flies(player, index))):
		return "they did not fly level %d: %s" % [index + 1, players.map(station_text)]
	for player: int in players:
		var flight: CoopFlight = pilots[player].flight()
		if flight.coop.client.own_ship != players.find(player) or flight.ship_count() != players.size():
			return "player %d flies ship %d of %d" % [player, flight.coop.client.own_ship, flight.ship_count()]
		if flight.coop.lobby != null or flight.coop.lobby_guest != null:
			return "player %d flies and is still in the lobby" % player
	return ""


## `player`'s headset is gone, without a word of why.
func lose(player: int) -> void:
	var start: LevelStart = pilots[player].level_start
	for flight: CoopFlight in [start.coop, start.coop_flown]:
		if flight != null:
			flight.stop()
	pilots[player].hub.coop.stop()
	gone.append(player)


func station(player: int) -> CoopStation:
	return pilots[player].hub.coop


func held(players: Array[int]) -> String:
	var lines: PackedStringArray = []
	for player: int in players:
		for one: CoopLobbyPlayer in station(player).lobby.players:
			lines.append("%d: %d %s %s %s" % [player, one.id, one.name, one.guns, station(player).lobby.cards.bytes_of(one.id).hex_encode().md5_text()])
			if player == 0:
				lines.append(one.ship)
	return "\n".join(lines)


## Everyone's frames until `done`; false when it is not after `SOON` of them.
func soon(done: Callable) -> bool:
	for frame: int in SOON:
		if done.call():
			return true
		for player: int in pilots.size():
			_frame(player, false)
		OS.delay_usec(500)
	return false


func stop() -> void:
	super()
	service.stop()
	taken.destroy()


func _frame(player: int, pressed: bool) -> void:
	if player == 0:
		_tick_server()
	if not gone.has(player):
		super(player, pressed)


func _tick_server() -> void:
	_clock += FRAME
	if by_code:
		service.poll(_clock)


func _cards_there(player: int, count: int) -> bool:
	var lobby: CoopLobby = station(player).lobby
	return lobby.players.size() == count and lobby.players.all(func(one: CoopLobbyPlayer) -> bool:
		return lobby.cards.state(one.id) == CoopLobbyCards.THERE)


static func _all(players: Array, holds: Callable) -> bool:
	return players.all(holds)
