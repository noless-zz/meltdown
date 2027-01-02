class_name CoopLobbyPost
extends RefCounted

## What the host of a co-op lobby sends its joiners: who is in it, their base cards,
## where they are and the launch. Moved out of `CoopLobbyHost` (#3372), which says
## when each goes out. `ids` has the lobby id of each joiner's connection.


static func state(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int]) -> void:
	for peer: ENetPacketPeer in ids:
		send(peer, lobby.state_message(ids[peer]))


static func cards(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int]) -> void:
	for peer: ENetPacketPeer in ids:
		for id: int in lobby.cards.take_due(ids[peer]):
			send(peer, CoopLobbyMessages.encode_card(id, lobby.cards.bytes_of(id)))


## Each pilot's pose to the others in the same base, and to nobody else.
static func poses(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int]) -> void:
	var due: Dictionary[int, PackedByteArray] = lobby.poses.take_round(lobby)
	for id: int in due:
		for peer: ENetPacketPeer in ids:
			if ids[peer] != id and lobby.find(ids[peer]).base == lobby.find(id).base and peer.is_active():
				peer.send(CoopLobbyPoses.CHANNEL, due[id], CoopLobbyPoses.FLAGS)


static func launches(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int],
		order: CoopLobbyLaunchOrder, way: CoopLobbyWay, in_game: int) -> void:
	for id: int in order.take_due(lobby, in_game):
		for peer: ENetPacketPeer in ids:
			if ids[peer] == id:
				way.set_out(peer)
				send(peer, lobby.launch_message())


static func send(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	if peer.is_active():
		peer.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)
