class_name CoopLobbyVoice
extends RefCounted

## Voice in the co-op lobby (#3297, MP-9, MP-7, COOP-7), so a team talks before the
## launch, whichever base each pilot is in: everyone in a lobby hears everyone. The
## frames are the game's own (`VoiceMessages`), with a pilot's lobby id where the game
## has the ship. The host puts in the sender's real id and passes each frame on to
## everyone else, within the budget the game gives a speaker (`NetVoice`).
##
## They go unreliably on `NetVoice.CHANNEL`, so no ready mark, card or launch waits for
## them. The poses (`CoopLobbyPoses`) share it, as it is the one channel the room-code
## server never holds back; the first byte tells the two apart. After the launch nothing
## is sent or taken: the players are then on their way to the game, which has its own voice.
##
## Holds no lobby, as the lobby holds this; reads no clock (`pass_time`, ARC-1).

## The others' frames until they are played, by lobby id; muting is done here too.
var inbox: VoiceInbox:
	get:
		return net.inbox
## Sends, passes on and counts.
var net: NetVoice = NetVoice.new()

## `NetVoice` counts what it sends here too; nothing in the lobby reads it.
var _meter: NetMeter = NetMeter.new()
## The host's own frames; a joiner's are numbered by `net`.
var _sequence: int = 0
var _now_msec: int = 0


## The lobby is polled at `now` seconds.
func pass_time(now: float) -> void:
	var msec: int = int(now * 1000.0)
	net.pass_time(msec - _now_msec)
	_now_msec = msec


## Joiner: sends one Opus frame of this pilot's voice to `host`; false when it is no
## voice frame or there is nobody to hear it.
func speak(lobby: CoopLobby, host: ENetPacketPeer, opus: PackedByteArray) -> bool:
	return _may_speak(lobby) and host != null and host.is_active() and net.speak(host, _meter, opus)


## Host: sends one Opus frame of this pilot's voice to every joiner of `ids`, as `speak` does.
func speak_to_all(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int], opus: PackedByteArray) -> bool:
	if not _may_speak(lobby) or opus.is_empty() or opus.size() > VoiceMessages.MAX_OPUS_BYTES:
		return false
	net.relay(null, lobby.my_id, _active(ids), _meter, VoiceMessages.encode(lobby.my_id, _sequence, opus))
	_sequence = (_sequence + 1) % VoiceMessages.SEQUENCE_RANGE
	return true


## Joiner: takes `bytes` that came on the channel; false when they are no voice.
func hear(lobby: CoopLobby, bytes: PackedByteArray) -> bool:
	if not _is_voice(bytes):
		return false
	_take(lobby, bytes)
	return true


## Host: passes `bytes` from `peer` on to the other joiners of `ids` and takes them
## itself; false when they are no voice. One this pilot muted is still passed on.
func pass_on(lobby: CoopLobby, ids: Dictionary[ENetPacketPeer, int], peer: ENetPacketPeer,
		bytes: PackedByteArray) -> bool:
	if not _is_voice(bytes):
		return false
	if not ids.has(peer) or lobby.launched != null:
		return true
	var stopped: int = net.refused + net.over_budget
	net.relay(peer, ids[peer], _active(ids), _meter, bytes)
	if net.refused + net.over_budget == stopped:
		_take(lobby, VoiceMessages.from_ship(bytes, ids[peer]))
	return true


## Forgets what waits of everyone who has left the lobby.
func keep_only(lobby: CoopLobby) -> void:
	for id: int in inbox.speaking():
		if lobby.find(id) == null:
			inbox.pop(id)


func _take(lobby: CoopLobby, bytes: PackedByteArray) -> void:
	# A frame can come before the state that names its speaker, or after they left.
	if lobby.launched == null and bytes.size() > 1 and lobby.find(bytes[1]) != null:
		net.hear(bytes, lobby.my_id)


static func _may_speak(lobby: CoopLobby) -> bool:
	return lobby.my_id != 0 and lobby.launched == null and lobby.players.size() > 1


static func _is_voice(bytes: PackedByteArray) -> bool:
	return not bytes.is_empty() and bytes[0] == VoiceMessages.TYPE_VOICE


static func _active(ids: Dictionary[ENetPacketPeer, int]) -> Array[ENetPacketPeer]:
	var peers: Array[ENetPacketPeer] = []
	for peer: ENetPacketPeer in ids:
		if peer.is_active():
			peers.append(peer)
	return peers
