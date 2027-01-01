extends RefCounted

## What the lobby's voice tests ask of the frames that were heard (#3340, MP-9), on a
## channel that may lose some. Used by `test_coop_lobby_voice.gd`.

## The share of a speaker's frames that may be missing. ENet never resends a voice frame,
## so one that is lost is no fault; 4% is two frames a second, far from the tenth that
## would be one, and is at least a frame in the shortest talk tested, of 25.
const LOSS_ALLOWED: float = 0.04
## How often ENet measures the round trip anew: its own default.
const THROTTLE_MSEC: int = 5000


## "" when each listener of `wanted` heard just those speakers, of each all `count`
## frames but the few allowed, each once, in order and in the speaker's own words, which
## are `words.call(speaker, frame)`. `heard` has the packets by listener, then speaker.
static func problem(heard: Dictionary[int, Dictionary], wanted: Dictionary, count: int, words: Callable) -> String:
	for listener: int in wanted:
		var by_speaker: Dictionary = heard.get(listener, {})
		var speakers: Array = by_speaker.keys()
		speakers.sort()
		if speakers != wanted[listener]:
			return "player %d heard players %s, not %s" % [listener, speakers, wanted[listener]]
		for speaker: int in speakers:
			var packets: Array = by_speaker[speaker]
			if packets.size() < count - floori(count * LOSS_ALLOWED):
				return "player %d heard %d of player %d's %d frames" % [listener, packets.size(), speaker, count]
			var frame: int = 0
			for packet: PackedByteArray in packets:
				while frame < count and packet != words.call(speaker, frame):
					frame += 1
				if frame == count:
					return "player %d heard from player %d what they did not say, or not then" % [listener, speaker]
				frame += 1
	return ""


## Has ENet hold back no voice frame in `party`, for good. It drops a share of them on
## purpose while round trips take longer than they did, by the machine's clock. The
## tests keep a time of their own, so a busy machine alone lost up to a sixth that way.
static func hold_steady(party: CoopLobbyParty) -> String:
	var peers: Array[ENetPacketPeer] = _peers(party)
	for peer: ENetPacketPeer in peers:  # It tells the other end to do the same.
		peer.throttle_configure(THROTTLE_MSEC, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)
	if party.until(func() -> bool: return peers.all(func(peer: ENetPacketPeer) -> bool:
			return peer.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE) == ENetPacketPeer.PACKET_THROTTLE_SCALE)):
		return ""
	return "a connection still holds voice back"


## Both ends of each connection, but for the host's own relay, whose other end is the lobby's.
static func _peers(party: CoopLobbyParty) -> Array[ENetPacketPeer]:
	var connections: Array[ENetConnection] = [party.host._connection, party.service._connection]
	for guest: CoopLobbyGuest in party.guests:
		connections.append(guest._connection)
	for relay: CoopRelay in party.relays:
		connections.append((relay.host.room if relay.host != null else relay.join.room)._connection)
		if relay.join != null:
			connections.append(relay.join._local)
	var peers: Array[ENetPacketPeer] = []
	for connection: ENetConnection in connections:
		for peer: ENetPacketPeer in (connection.get_peers() if connection != null else []):
			if peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
				peers.append(peer)
	return peers
