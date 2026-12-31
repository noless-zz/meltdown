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
##
## The game's host welcomes players to ships in the order they connect, and
## the launch gives ship `i` the fitting of the lobby's player `i`. So with a
## game running (`poll`'s `in_game`), the launch goes to one joiner at a time,
## in lobby order, each once every player before them is in the game.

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
## Lobby ids the launch has been sent to.
var _launch_sent: Dictionary[int, bool] = {}
## Whether a player went to another base in this poll (#3296).
var _moved: bool = false


## Opens the lobby with this player as `name` flying `ship`, on `listen_port`
## (0 for any free one) of `address`, and announces it to `beacon_address`:
## `beacon_port` (tests send to 127.0.0.1 and a listener's port). Returns ""
## or why it could not.
func start(name: String, ship: String, listen_port: int = 0, address: String = "*",
		beacon_address: String = LanBeacon.BROADCAST, beacon_port: int = LanListener.PORT) -> String:
	stop()
	lobby = CoopLobby.new()
	card_offered = false
	lobby.my_id = lobby.join(name, ship)
	if lobby.my_id == 0:
		return lobby.refusal
	_name = name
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
				_receive(peer, bytes)
		elif type == ENetConnection.EVENT_DISCONNECT:
			_left(peer)
	_moved = lobby.set_base(lobby.my_id, lobby.poses.here(lobby)) or _moved
	var changed: bool = lobby.describe() != before
	if changed:
		beacon.update(_announcement())
	if _relink() or changed or _moved:
		_send_state()
	if lobby.launched != null:
		_send_launches(in_game)
	else:
		_send_cards()  # After the state, which names their players.
		_send_poses()
	beacon.poll(now)
	_connection.flush()
	return lobby.shown() != shown_before  # A new link counts too, though the beacon needs no new word.


## Rates each joiner's link from ENet's round trip (#2702); true when any
## changed. ENet's smoothed round trip starts at 500 ms and comes down slowly,
## so the latest one counts as well, or every joiner would join slow.
func _relink() -> bool:
	var changed: bool = false
	for peer: ENetPacketPeer in _ids:
		var player: CoopLobbyPlayer = lobby.find(_ids[peer])
		if player != null and peer.is_active():
			var rtt: float = minf(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME),
				peer.get_statistic(ENetPacketPeer.PEER_LAST_ROUND_TRIP_TIME))
			changed = lobby.set_link(player.id, CoopLobbyPlayer.link_for(rtt, player.link)) or changed
	return changed


## Marks this player ready or not and tells every joiner.
func set_ready(ready: bool) -> void:
	if lobby.set_ready(lobby.my_id, ready):
		_send_state()


## Turns friendly fire on or off for the run to launch (#2744) and tells every joiner.
func set_friendly_fire(on: bool) -> void:
	if lobby.set_friendly_fire(on):
		_send_state()


## Has the launch fly the kept run on from `level` of `levels`, or a new run with 0
## and 0 (#3211), and tells every joiner.
func set_kept_run(level: int, levels: int) -> void:
	if lobby.set_kept_run(level, levels):
		_send_state()


## Gives the lobby this pilot's base `card` (#3292; empty for none), which the next
## poll sends round; `check` judges the others' (`CoopLobbyCards.check`).
func offer_card(card: PackedByteArray, check: Callable = Callable()) -> void:
	lobby.cards.check = check
	lobby.cards.put(lobby.my_id, card)
	card_offered = true


## Asks every joiner to this pilot's base before the launch, or calls that off with `why` (#3295).
func gather(on: bool, why: String = "") -> void:
	lobby.gather.turn(on, why)
	for peer: ENetPacketPeer in _ids:
		_send(peer, lobby.gather.message())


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
		_launch_sent.clear()
		beacon.stop()  # A started run takes no more joiners, so it stops being listed.
	return launched


## How many joiners are connected.
func joiner_count() -> int:
	return _ids.size()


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


func _receive(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	var message: Dictionary = CoopLobbyMessages.decode(bytes)
	if message.has("error"):
		if not _ids.has(peer):
			# Not in yet: most likely a JOIN from another build. Its guest cannot
			# read this build's refusal either, so it ends on the version error at
			# once rather than waiting on "Joining" for a timeout.
			_send(peer, CoopLobbyMessages.encode_refused(str(message["error"])))
			peer.peer_disconnect_later()
		return  # A joined player's stray bytes change nothing.
	match int(message["type"]):
		CoopLobbyMessages.JOIN:
			if _ids.has(peer):
				return
			var id: int = lobby.join(lobby.free_name(str(message["name"]).strip_edges()), message["ship"])
			if id == 0:
				_send(peer, CoopLobbyMessages.encode_refused(lobby.refusal))
				peer.peer_disconnect_later()
				return
			_ids[peer] = id
		CoopLobbyMessages.READY:
			if _ids.has(peer):
				lobby.set_ready(_ids[peer], message["ready"])
		CoopLobbyMessages.CARD:
			if _ids.has(peer):
				lobby.cards.put(_ids[peer], message["card"])  # Their own, whatever id it names.
		CoopLobbyMessages.GATHER:
			if _ids.has(peer):
				lobby.gather.hear(_ids[peer])
		CoopLobbyMessages.POSE:
			if _ids.has(peer) and lobby.poses.hear(lobby, _ids[peer], message):
				_moved = lobby.set_base(_ids[peer], message["base"]) or _moved


func _left(peer: ENetPacketPeer) -> void:
	if not _ids.has(peer):
		return
	var id: int = _ids[peer]
	# A launched player leaves the lobby once it has its launch; one that goes
	# before then will never reach the game, which then cannot start.
	if lobby.launched != null and not _launch_sent.has(id) and left_before_launch == "":
		for player: CoopLobbyPlayer in lobby.players:
			if player.id == id:
				left_before_launch = player.name
	lobby.leave(id)
	_ids.erase(peer)


func _send_state() -> void:
	for peer: ENetPacketPeer in _ids:
		_send(peer, lobby.state_message(_ids[peer]))


func _send_cards() -> void:
	for peer: ENetPacketPeer in _ids:
		for id: int in lobby.cards.take_due(_ids[peer]):
			_send(peer, CoopLobbyMessages.encode_card(id, lobby.cards.bytes_of(id)))


## Each pilot's pose to the others in the same base, and to nobody else.
func _send_poses() -> void:
	var due: Dictionary[int, PackedByteArray] = lobby.poses.take_round(lobby)
	for id: int in due:
		for peer: ENetPacketPeer in _ids:
			if _ids[peer] != id and lobby.find(_ids[peer]).base == lobby.find(id).base and peer.is_active():
				peer.send(CoopLobbyPoses.CHANNEL, due[id], CoopLobbyPoses.FLAGS)


func _send_launches(in_game: int) -> void:
	for index: int in range(1, lobby.players.size()):
		var id: int = lobby.players[index].id
		if _launch_sent.has(id):
			continue
		if in_game >= 0 and in_game < index:
			return  # The ones after wait their turn too.
		for peer: ENetPacketPeer in _ids:
			if _ids[peer] == id:
				_send(peer, lobby.launch_message())
		_launch_sent[id] = true


func _send(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	if peer.is_active():
		peer.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)


func _announcement() -> PackedByteArray:
	return LanAnnouncement.encode(_name, port, lobby.players.size(), CoopLobby.MAX_PLAYERS)
