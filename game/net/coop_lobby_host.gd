class_name CoopLobbyHost
extends RefCounted

## The host's end of the co-op lobby on the network (#2297 part 3, MP-4, MP-5):
## a `CoopLobby` with this player in it first, open to joiners on an ENet
## port and announced on the local network (`LanBeacon`). A joiner's JOIN adds
## them, their READY marks them, and their going removes them; after each
## change every joiner is sent the players as they should see them. Holds no
## nodes and runs only when `poll` is called with the time in seconds (ARC-1).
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
var beacon: LanBeacon = LanBeacon.new()

var _connection: ENetConnection = null
var _ids: Dictionary[ENetPacketPeer, int] = {}
var _name: String = ""


## Opens the lobby with this player as `name` flying `ship`, on `listen_port`
## (0 for any free one) of `address`, and announces it to `beacon_address`:
## `beacon_port` (tests send to 127.0.0.1 and a listener's port). Returns ""
## or why it could not.
func start(name: String, ship: String, listen_port: int = 0, address: String = "*",
		beacon_address: String = LanBeacon.BROADCAST, beacon_port: int = LanListener.PORT) -> String:
	stop()
	lobby = CoopLobby.new()
	lobby.my_id = lobby.join(name, ship)
	if lobby.my_id == 0:
		return lobby.refusal
	_name = name
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host_bound(address, listen_port, PEERS, 1)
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
## Returns true when the players changed.
func poll(now: float) -> bool:
	if _connection == null:
		return false
	var before: String = lobby.describe()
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
			_receive(peer, peer.get_packet())
		elif type == ENetConnection.EVENT_DISCONNECT:
			_left(peer)
	var changed: bool = lobby.describe() != before
	if changed:
		_send_state()
		beacon.update(_announcement())
	beacon.poll(now)
	_connection.flush()
	return changed


## Marks this player ready or not and tells every joiner.
func set_ready(ready: bool) -> void:
	if lobby.set_ready(lobby.my_id, ready):
		_send_state()


## Starts the run once everyone is ready and sends it to every joiner; null
## with `lobby.refusal` set otherwise.
func launch(run_seed: int, level_seed: int) -> CoopLaunch:
	var launched: CoopLaunch = lobby.launch(run_seed, level_seed)
	if launched != null:
		_send_all(lobby.launch_message())
		beacon.stop()  # A started run takes no more joiners, so it stops being listed.
	return launched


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


func _receive(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	var message: Dictionary = CoopLobbyMessages.decode(bytes)
	if message.has("error"):
		return  # Anything may reach the port; a joiner on another build is refused at JOIN below.
	match int(message["type"]):
		CoopLobbyMessages.JOIN:
			if _ids.has(peer):
				return
			var id: int = lobby.join(_free_name(str(message["name"]).strip_edges()), message["ship"])
			if id == 0:
				_send(peer, CoopLobbyMessages.encode_refused(lobby.refusal))
				peer.peer_disconnect_later()
				return
			_ids[peer] = id
		CoopLobbyMessages.READY:
			if _ids.has(peer):
				lobby.set_ready(_ids[peer], message["ready"])


func _left(peer: ENetPacketPeer) -> void:
	if _ids.has(peer):
		lobby.leave(_ids[peer])
		_ids.erase(peer)


## `name`, or the first of "name 2", "name 3", ... not in the lobby.
func _free_name(name: String) -> String:
	var taken: Dictionary[String, bool] = {}
	for player: CoopLobbyPlayer in lobby.players:
		taken[player.name] = true
	if not taken.has(name):
		return name
	var number: int = 2
	while taken.has("%s %d" % [name, number]):
		number += 1
	return "%s %d" % [name, number]


func _send_state() -> void:
	for peer: ENetPacketPeer in _ids:
		_send(peer, lobby.state_message(_ids[peer]))


func _send_all(bytes: PackedByteArray) -> void:
	for peer: ENetPacketPeer in _ids:
		_send(peer, bytes)


func _send(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	if peer.is_active():
		peer.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)


func _announcement() -> PackedByteArray:
	return LanAnnouncement.encode(_name, port, lobby.players.size(), CoopLobby.MAX_PLAYERS)
