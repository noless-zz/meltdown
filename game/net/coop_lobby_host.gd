class_name CoopLobbyHost
extends RefCounted

## The host's end of the co-op lobby on the network (#2297 part 3, MP-4, MP-5):
## a `CoopLobby` with this player in it first, open to joiners on an ENet
## port and announced on the local network (`LanBeacon`). A joiner's JOIN adds
## them, their READY marks them, and their going removes them; after each
## change every joiner is sent the players as they should see them. Holds no
## nodes and runs only when `poll` is called with the time in seconds (ARC-1).
## `CoopLobbyIntake` follows what joiners send and `CoopLobbyPost` sends to them.
##
## A joiner whose name is taken gets the next free "name 2", "name 3", so
## headsets that all call their player the same still fit in one lobby.

## Connections at once: the lobby's other places and one more, so a joiner
## past a full lobby is told so instead of left waiting.
const PEERS: int = CoopLobby.MAX_PLAYERS

var lobby: CoopLobby = CoopLobby.new()
## The port joiners connect to, once started.
var port: int = 0
## The most recent socket problem; empty if none.
var error: String = ""
## The first launched player who left before their launch was sent, so will
## never reach the game; empty while none has.
var left_before_launch: String = ""
var beacon: LanBeacon = LanBeacon.new()
## Whether `offer_card` was called since `start`.
var card_offered: bool = false

var _connection: ENetConnection = null
var _ids: Dictionary[ENetPacketPeer, int] = {}
var _name: String = ""
var _beacon_address: String = ""
var _beacon_port: int = 0
var _launch_order: CoopLobbyLaunchOrder = CoopLobbyLaunchOrder.new()
## Who is on the way from the launch into the game (#3148).
var _way: CoopLobbyWay = CoopLobbyWay.new()
## The lists two pilots build together at a terminal (#3335).
var _deal_table: CoopLobbyDealTable = CoopLobbyDealTable.new()
## Whether a player went to another base (#3296) or has another ship (#3336) in this poll.
var _moved: bool = false


## Opens the lobby with this player as `name` flying `ship`, on `listen_port`
## (0 for any free one) of `address`, and announces it to `beacon_address`:
## `beacon_port` (tests send to 127.0.0.1 and a listener's port). Returns ""
## or why it could not.
func start(name: String, ship: String, listen_port: int = 0, address: String = "*",
		beacon_address: String = LanBeacon.BROADCAST, beacon_port: int = LanListener.PORT) -> String:
	stop()
	lobby = CoopLobby.new()
	_deal_table = CoopLobbyDealTable.new()
	card_offered = false
	lobby.my_id = lobby.join(name, ship)
	if lobby.my_id == 0:
		return lobby.refusal
	_name = name
	_beacon_address = beacon_address
	_beacon_port = beacon_port
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host_bound(address, listen_port, PEERS, CoopLobbyPoses.CHANNELS)
	if result != OK:
		_connection = null
		error = "could not open the lobby on port %d (%s)" % [listen_port, error_string(result)]
		return error
	port = _connection.get_local_port()
	if beacon.start(_announcement(), beacon_address, beacon_port) != OK:
		error = beacon.error  # Joining by address still works; only the listing is missing.
	return ""


func is_open() -> bool:
	return _connection != null


## Handles every waiting network event and announces the lobby when due.
## After the launch, sends it on: to every joiner at once when `in_game` is
## -1, otherwise to each joiner whose players before them, `in_game` of them,
## are in the game. Returns true when anything the tiles show changed: the
## players, their ready marks, links or guns.
func poll(now: float, in_game: int = -1) -> bool:
	if _connection == null:
		return false
	var before: String = lobby.describe()
	var shown_before: String = lobby.shown()
	_moved = false
	lobby.poses.pass_time(now)
	lobby.voice.pass_time(now)
	lobby.cards.pass_time(now)
	while true:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE:
			break
		if type == ENetConnection.EVENT_ERROR:
			error = "the lobby socket failed"
			break
		var peer: ENetPacketPeer = event[1]
		if type == ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = peer.get_packet()
			if event[3] != NetVoice.CHANNEL or not lobby.voice.pass_on(lobby, _ids, peer, bytes):
				_moved = CoopLobbyIntake.hear(lobby, _ids, _deal_table, peer, bytes) or _moved
		elif type == ENetConnection.EVENT_DISCONNECT:
			_left(peer)
	_moved = lobby.set_base(lobby.my_id, lobby.poses.here(lobby)) or _moved
	var changed: bool = lobby.describe() != before
	if changed:
		beacon.update(_announcement())
	if CoopLobbyLinks.rate(lobby, _ids) or changed or _moved:
		CoopLobbyPost.state(lobby, _ids)
	_deal_table.run(lobby, _ids, now)  # Before a launch, which closes every list.
	if lobby.launched != null:
		CoopLobbyPost.launches(lobby, _ids, _launch_order, _way, in_game)
	else:
		CoopLobbyPost.cards(lobby, _ids)  # After the state, which names their players.
		CoopLobbyPost.poses(lobby, _ids)
	beacon.poll(now)
	_connection.flush()
	return lobby.shown() != shown_before  # A new link counts too, though the beacon needs no new word.


## Marks this player ready or not and tells every joiner.
func set_ready(ready: bool) -> void:
	if lobby.set_ready(lobby.my_id, ready):
		CoopLobbyPost.state(lobby, _ids)


## Turns friendly fire on or off for the run to launch (#2744) and tells every joiner.
func set_friendly_fire(on: bool) -> void:
	if lobby.set_friendly_fire(on):
		CoopLobbyPost.state(lobby, _ids)


## Has the launch fly the kept run on from `level` of `levels`, or a new run with 0
## and 0 (#3211), and tells every joiner.
func set_kept_run(level: int, levels: int) -> void:
	if lobby.set_kept_run(level, levels):
		CoopLobbyPost.state(lobby, _ids)


## Gives the lobby this pilot's base `card` (#3292; empty for none), which the next
## poll sends round; `check` judges the others' (`CoopLobbyCards.check`).
func offer_card(card: PackedByteArray, check: Callable = Callable()) -> void:
	lobby.cards.check = check
	lobby.cards.put(lobby.my_id, card)
	card_offered = true


## This pilot's ship and card as a deal left them (#3336); the next poll sends the card.
func renew(ship: String, card: PackedByteArray) -> void:
	if lobby.renew(lobby.my_id, ship, card):
		CoopLobbyPost.state(lobby, _ids)


## Asks every joiner to this pilot's base before the launch, or calls that off with `why` (#3295).
func gather(on: bool, why: String = "") -> void:
	lobby.gather.turn(on, why)
	for peer: ENetPacketPeer in _ids:
		CoopLobbyPost.send(peer, lobby.gather.message())


## Sends one 20 ms Opus frame of this pilot's voice to every joiner (#3297); false when
## it is no voice frame, nobody is there or the run has started.
func speak(opus: PackedByteArray) -> bool:
	return lobby.voice.speak_to_all(lobby, _ids, opus)


## Starts the run once everyone is ready and sends it to every joiner, with
## the port the host's game listens on and the run's `levels`; null with `lobby.refusal` set otherwise.
func launch(run_seed: int, level_seed: int, game_port: int = 0, levels: int = 0) -> CoopLaunch:
	var launched: CoopLaunch = lobby.launch(run_seed, level_seed, levels)
	if launched != null:
		launched.game_port = game_port
		_launch_order.clear()
		_way.clear()
		beacon.stop()  # A started run takes no more joiners, so it stops being listed.
	return launched


## The launch led to no game because of `why` (#3331): the lobby goes on with everyone who
## still has their connection, those on their way into the game included, and they are
## told. Their connections keep the patience of `CoopLobbyWay`: one may be building the level now.
func call_off(why: String) -> void:
	lobby.call_off(why)
	left_before_launch = ""
	for player: CoopLobbyPlayer in lobby.players.duplicate():
		if player.id != lobby.my_id and not _ids.values().has(player.id):
			lobby.leave(player.id)
	for peer: ENetPacketPeer in _ids:
		CoopLobbyPost.send(peer, CoopLobbyGather.encode(CoopLobbyGather.HOME, why))
	CoopLobbyPost.state(lobby, _ids)
	beacon.start(_announcement(), _beacon_address, _beacon_port)
	_connection.flush()


## How many joiners are connected.
func joiner_count() -> int:
	return _ids.size()


## Whether the joiner at `index` of the lobby's players still has their connection.
func holds(index: int) -> bool:
	return _ids.values().has(lobby.players[index].id)


## Whether the joiner at `index` went after their launch (#3148), or came home from it.
func lost_on_way(index: int) -> bool:
	var id: int = lobby.players[index].id
	return _way.is_lost(id) or lobby.gather.is_home(id)


## Closes the lobby; joiners see a disconnect.
func stop() -> void:
	beacon.stop()
	if _connection == null:
		return
	for peer: ENetPacketPeer in _ids:
		if peer.is_active():
			peer.peer_disconnect()
	_connection.flush()
	_connection.destroy()
	_connection = null
	_ids.clear()
	lobby.deal_desk.end(CoopLobbyDeal.GONE)


## Closes the lobby but keeps its port open for the run's door (`CoopRunDoor`,
## #2963): joiners see a disconnect, as on `stop`. Null when it was not open.
func hand_over() -> ENetConnection:
	beacon.stop()
	var connection: ENetConnection = _connection
	if connection != null:
		for peer: ENetPacketPeer in _ids:
			if peer.is_active():
				peer.peer_disconnect()
		connection.flush()
	_connection = null
	_ids.clear()
	return connection


func _left(peer: ENetPacketPeer) -> void:
	if not _ids.has(peer):
		return
	var id: int = _ids[peer]
	# A launched player stays until the game starts; without one that goes before, it cannot.
	if lobby.launched != null and _launch_order.was_sent(id):
		_way.left(id)
	elif lobby.launched != null and left_before_launch == "":
		for player: CoopLobbyPlayer in lobby.players:
			if player.id == id:
				left_before_launch = player.name
	lobby.leave(id)
	_ids.erase(peer)


func _announcement() -> PackedByteArray:
	return LanAnnouncement.encode(_name, port, lobby.players.size(), CoopLobby.MAX_PLAYERS)
