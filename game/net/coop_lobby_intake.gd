class_name CoopLobbyIntake
extends RefCounted

## What the host of a co-op lobby does with each message a joiner sends, except for
## voice (`CoopLobbyVoice`). Moved out of `CoopLobbyHost` (#3372). A player speaks for
## themselves only: who they are comes from their connection in `ids`, never from the
## message. A JOIN adds its connection to `ids`.


## Follows `bytes` from `peer`. Returns whether a player went to another base (#3296)
## or has another ship (#3336) by it.
static func hear(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int], deal_table: CoopLobbyDealTable,
		peer: ENetPacketPeer, bytes: PackedByteArray) -> bool:
	var message: Dictionary = CoopLobbyMessages.decode(bytes)
	if message.has("error"):
		if not ids.has(peer):
			# Not in yet: most likely a JOIN from another build. Its guest cannot
			# read this build's refusal either, so it ends on the version error at
			# once rather than waiting on "Joining" for a timeout.
			CoopLobbyPost.send(peer, CoopLobbyMessages.encode_refused(str(message["error"])))
			peer.peer_disconnect_later()
		return false  # A joined player's stray bytes change nothing.
	match int(message["type"]):
		CoopLobbyMessages.JOIN:
			if ids.has(peer):
				return false
			var id: int = lobby.join(lobby.free_name(str(message["name"]).strip_edges()), message["ship"])
			if id == 0:
				CoopLobbyPost.send(peer, CoopLobbyMessages.encode_refused(lobby.refusal))
				peer.peer_disconnect_later()
				return false
			ids[peer] = id
			deal_table.renewals.joined(lobby, id)
		CoopLobbyMessages.READY:
			if ids.has(peer):
				lobby.set_ready(ids[peer], message["ready"])
		CoopLobbyMessages.CARD:
			if ids.has(peer):
				lobby.cards.put(ids[peer], message["card"])  # Their own, whatever id it names.
		CoopLobbyMessages.RENEW:
			if ids.has(peer) and deal_table.renewals.take(ids[peer]):
				return lobby.renew(ids[peer], message["ship"], message["card"])
		CoopLobbyMessages.GATHER:
			if ids.has(peer) and not message["home"]:
				lobby.gather.hear(ids[peer])
			elif ids.has(peer) and lobby.launched != null:  # Else the host has called it off already.
				lobby.gather.went_home(ids[peer])
		CoopLobbyMessages.DEAL:
			if ids.has(peer):
				deal_table.hear(lobby, ids[peer], message)
		CoopLobbyMessages.POSE:
			if ids.has(peer) and lobby.poses.hear(lobby, ids[peer], message):
				return lobby.set_base(ids[peer], message["base"])
	return false
