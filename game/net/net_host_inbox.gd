class_name NetHostInbox
extends RefCounted

## What a `NetHost` does with each message from a client: the door's hello and
## rejoin, a head direction, a vote for a shaft, a press on the escape screen, a call for the agreed state or for what
## was missed, and the inputs to step with (MP-2, MP-8, MP-11). It keeps nothing
## itself, as `NetClientInbox`; what a message changes is the host's.


## Handles one packet from `peer`, already past `NetHost.link`.
static func receive(host: NetHost, peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	if host.door.is_refused(peer):
		return
	var message: Dictionary = NetMessages.decode(bytes)
	if host.door.admit(peer, message):
		return
	var ship: int = host.door.ship_of(peer)
	if message.has("error"):
		host.error = "ship %d sent a bad packet: %s" % [ship, message["error"]]
		return
	if message["type"] == NetSessionMessages.TYPE_HEAD:
		_relay_head(host, peer, ship, message)
	if message["type"] == NetSessionMessages.TYPE_SHAFT_PICK and ship >= 0:
		host.shaft_picks.append({"ship": ship, "level_index": message["level_index"], "kind": message["kind"]})
	if message["type"] == NetEscapeMessages.TYPE_PRESS and ship >= 0:
		host.escape_presses[ship] = message["level_index"]
	if message["type"] == NetSessionMessages.TYPE_RESYNC and ship >= 0:
		host.door.send_state(peer)  # Only to a player in the game: it is large (#2931).
	if message["type"] == NetSessionMessages.TYPE_CATCH_UP and ship >= 0:
		for missed: PackedByteArray in host.history.answer(peer, message["attempt"], message["tick"], host.sim.tick):
			host.send(peer, missed)
	if message["type"] != NetMessages.TYPE_INPUT:
		return
	var tick: int = message["tick"]
	host.quiet.clear(ship)
	# The game went on without this player: the tick was flown with neutral input.
	if tick < host.sim.tick:
		return
	if tick >= host.sim.tick + NetHost.MAX_INPUT_LEAD:
		host.error = "ship %d sent input for tick %d while the host is at %d" % [ship, tick, host.sim.tick]
		return
	# The connection decides the ship, not the packet: a client cannot fly
	# someone else's ship by writing another index.
	host.pending.put(tick, ship, message["input"])


static func _relay_head(host: NetHost, peer: ENetPacketPeer, ship: int, message: Dictionary) -> void:
	var bytes: PackedByteArray = host.heads.relay(ship, message)
	for other: ENetPacketPeer in host.door.clients:
		if other != null and other != peer and not bytes.is_empty():
			host.send(other, bytes, ENetPacketPeer.FLAG_UNSEQUENCED)
