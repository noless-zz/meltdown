class_name CoopLobbyLinks
extends RefCounted

## How well each joiner of a co-op lobby is connected to its host (#2702), moved
## out of `CoopLobbyHost` (#3335).


## Rates each joiner's link from ENet's round trip; true when any changed.
## ENet's smoothed round trip starts at 500 ms and comes down slowly, so the
## latest one counts as well, or every joiner would join slow.
static func rate(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int]) -> bool:
	var changed: bool = false
	for peer: ENetPacketPeer in ids:
		var player: CoopLobbyPlayer = lobby.find(ids[peer])
		if player != null and peer.is_active():
			var rtt: float = minf(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME),
				peer.get_statistic(ENetPacketPeer.PEER_LAST_ROUND_TRIP_TIME))
			changed = lobby.set_link(player.id, CoopLobbyPlayer.link_for(rtt, player.link)) or changed
	return changed
