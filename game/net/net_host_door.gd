class_name NetHostDoor
extends RefCounted

## Who a `NetHost` lets into its game and which ship each player flies.
##
## A client's first packet must be a hello with this build's protocol (MP-11).
## The host answers every hello with its own, so the client learns the host's
## protocol and build, and then refuses a client whose protocol differs. Before
## the start ships are handed out in the order clients are accepted, each with
## a welcome naming the ship and the token that takes it back (#2291, #2303).
## After the start only a player taking back a dropped ship gets in: a hello,
## then a rejoin with that token. The host then gets the welcome again and the
## agreed state, and flies in lockstep from that tick (#2303, MP-8).
##
## In a run's next level (`keep_seats`, #2957) the ships are already given: each
## player takes the one they flew with the same rejoin, and one who comes before
## the start needs no state. The host may start without those who did not come.

## True once every ship has a client, or `start_without_missing` was called;
## ticks run only from then on.
var started: bool = false
## Why each refused client was refused, in order.
var refusals: Array[String] = []
## Accepted clients away now (dropped and not rejoined), so a dedicated server
## knows when every player has left (#2292, #2303).
var left: int = 0
## Players who dropped and came back, in order.
var rejoins: int = 0
## Clients in ship order; null while a ship's player is away.
var clients: Array[ENetPacketPeer] = []
## True when every ship belongs to a player of the level before (#2957).
var seats_kept: bool = false

var _sim: Sim
var _slots: NetSlots
var _build: String
## Sends `(peer, bytes)` reliably, counted by the host's meter. A `Callable`
## holds no reference to the host, so the two do not keep each other alive.
var _send: Callable
## Ship index of every accepted client, by its peer.
var _ships: Dictionary[ENetPacketPeer, int] = {}
## Clients that said hello after the start, until their rejoin arrives.
var _rejoining: Dictionary[ENetPacketPeer, bool] = {}
## Refused clients still waiting to be disconnected; their packets are ignored.
var _refused: Dictionary[ENetPacketPeer, bool] = {}


func _init(game_sim: Sim, slots: NetSlots, build: String, send: Callable) -> void:
	_sim = game_sim
	_slots = slots
	_build = build
	_send = send


## Gives every ship to the player who flew it in the level before, whose slots
## were `before`: each counts as dropped until they take it with the token they
## hold. Call before any client connects.
func keep_seats(before: NetSlots) -> void:
	seats_kept = true
	_slots.keep_tokens(before)
	for ship: int in _sim.ships.size():
		clients.append(null)
		_slots.drop(ship, _sim.tick)
		left += 1


## Ships whose player is not here, in ship order.
func away_ships() -> Array[int]:
	var away: Array[int] = []
	for ship: int in clients.size():
		if clients[ship] == null:
			away.append(ship)
	return away


## Starts with the players who are here; the other ships stay dropped.
func start_without_missing() -> void:
	started = seats_kept


## The ship `peer` flies, or -1 for a peer that is not flying one.
func ship_of(peer: ENetPacketPeer) -> int:
	return _ships.get(peer, -1)


func is_refused(peer: ENetPacketPeer) -> bool:
	return _refused.has(peer)


## Handles `message` when `peer` is not flying a ship yet; returns false for a
## peer that is, whose message is the host's to handle.
func admit(peer: ENetPacketPeer, message: Dictionary) -> bool:
	if _rejoining.has(peer):
		_rejoin(peer, message)
		return true
	if not _ships.has(peer):
		_greet(peer, message)
		return true
	return false


## Forgets `peer` after ENet reports it gone. Returns the ship it flew, or -1.
## Before the start of a run's first level the ship stays its own, and the game
## cannot start; otherwise the ship waits for its player (#2303, #2957).
func disconnected(peer: ENetPacketPeer) -> int:
	_refused.erase(peer)
	_rejoining.erase(peer)
	if not _ships.has(peer):
		return -1
	left += 1
	var ship: int = _ships[peer]
	if started or seats_kept:
		_ships.erase(peer)
		clients[ship] = null
		_slots.drop(ship, _sim.tick)
	return ship


func _greet(peer: ENetPacketPeer, message: Dictionary) -> void:
	var is_hello: bool = message.get("type", -1) == NetMessages.TYPE_HELLO
	var reason: int = 0
	if message.has("error"):
		# A protocol mismatch is the one decode error a newer or older build
		# sends on purpose; anything else is not a hello at all.
		is_hello = String(message["error"]).begins_with("protocol version mismatch")
		reason = NetHost.REFUSED_PROTOCOL if is_hello else NetHost.REFUSED_NOT_HELLO
		refusals.append(message["error"])
	elif not is_hello:
		reason = NetHost.REFUSED_NOT_HELLO
		refusals.append("first packet was not a hello")
	if is_hello:
		# Answered even when refusing, so the client can name the host's version.
		_send.call(peer, NetMessages.encode_hello(_build))
	if reason != 0:
		_refuse(peer, reason)
		return
	if started or seats_kept:
		_rejoining[peer] = true
		return
	var ship: int = clients.size()
	_ships[peer] = ship
	clients.append(peer)
	_send.call(peer, NetSessionMessages.encode_welcome(ship, _slots.token(ship)))
	started = clients.size() == _sim.ships.size()


func _rejoin(peer: ENetPacketPeer, message: Dictionary) -> void:
	_rejoining.erase(peer)
	if message.get("type", -1) != NetSessionMessages.TYPE_REJOIN:
		refusals.append("every ship already has a client")
		_refuse(peer, NetHost.REFUSED_FULL)
		return
	var ship: int = message["ship"]
	var problem: String = _slots.check_rejoin(ship, message["token"])
	if not problem.is_empty():
		refusals.append(problem)
		_refuse(peer, NetHost.REFUSED_REJOIN)
		return
	_slots.rejoin(ship)
	left -= 1
	_ships[peer] = ship
	clients[ship] = peer
	_send.call(peer, NetSessionMessages.encode_welcome(ship, _slots.token(ship)))
	if not started:
		started = not clients.has(null)
		return
	rejoins += 1
	send_state(peer)


## The agreed state as it stands, for a player who came back or whose own copy
## fell out of step (#2931).
func send_state(peer: ENetPacketPeer) -> void:
	_send.call(peer, NetSessionMessages.encode_state(_sim.tick, SimWire.encode(_sim)))


func _refuse(peer: ENetPacketPeer, reason: int) -> void:
	_refused[peer] = true
	peer.peer_disconnect_later(reason)
