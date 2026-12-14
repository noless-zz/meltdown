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

## True once every ship has a client; ticks run only from then on.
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
## Before the start the ship stays its own, and the game cannot start; after
## it the ship waits for its player (#2303).
func disconnected(peer: ENetPacketPeer) -> int:
	_refused.erase(peer)
	_rejoining.erase(peer)
	if not _ships.has(peer):
		return -1
	left += 1
	var ship: int = _ships[peer]
	if started:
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
	if started:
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
	rejoins += 1
	_send.call(peer, NetSessionMessages.encode_welcome(ship, _slots.token(ship)))
	_send.call(peer, NetSessionMessages.encode_state(_sim.tick, SimWire.encode(_sim)))


func _refuse(peer: ENetPacketPeer, reason: int) -> void:
	_refused[peer] = true
	peer.peer_disconnect_later(reason)
