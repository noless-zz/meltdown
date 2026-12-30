class_name VoiceSpeakers
extends Node3D

## Plays other players' voices from their ships (MP-9, #2310). Each speaking
## ship gets a positional `AudioStreamPlayer3D` whose stream is TwoVoIP's Opus
## decoder (`AudioStreamOpusChunked`); `place` moves it to the ship each frame,
## so a voice comes from where that ship is. Reads only: it is handed frames
## from `VoiceInbox` and ship positions, and writes nothing back (MP-2).
##
## Without the TwoVoIP extension (not fetched, see `tools/fetch_twovoip.sh`)
## `available` is false and voices are silently skipped.

const DECODER_CLASS: String = "AudioStreamOpusChunked"
## Voices are heard across a room, not across the mine.
const UNIT_SIZE: float = 8.0
const MAX_DISTANCE: float = 120.0

var available: bool = ClassDB.class_exists(DECODER_CLASS)

## Ship to its player.
var _players: Dictionary[int, AudioStreamPlayer3D] = {}


## Queues `packets` (Opus, oldest first) to play from `ship`. Returns the peak of the
## loudest, from 0 to 1; without the extension nobody can tell, and any packet is 1.
func feed(ship: int, packets: Array[PackedByteArray]) -> float:
	if packets.is_empty():
		return 0.0
	if not available:
		return 1.0
	var player: AudioStreamPlayer3D = _player(ship)
	var decoder: Object = player.stream
	var loudest: float = 0.0
	for packet: PackedByteArray in packets:
		decoder.call("push_opus_packet", packet, 0, 0)
		loudest = maxf(loudest, float(decoder.call("last_chunk_max")))
	if player.is_inside_tree() and not player.playing:
		player.play()
	return loudest


## Moves `ship`'s voice to `where`, in this node's space.
func place(ship: int, where: Vector3) -> void:
	if _players.has(ship):
		_players[ship].position = where


## Stops and removes `ship`'s voice, as when it is muted or leaves.
func forget(ship: int) -> void:
	if _players.has(ship):
		_players[ship].queue_free()
		_players.erase(ship)


## Opus frames waiting to play for `ship`; 0 if it has no voice.
func waiting(ship: int) -> int:
	if not _players.has(ship):
		return 0
	return int(_players[ship].stream.call("queue_length_frames"))


func _player(ship: int) -> AudioStreamPlayer3D:
	if not _players.has(ship):
		var player: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		player.name = "Voice%d" % ship
		player.stream = ClassDB.instantiate(DECODER_CLASS)
		player.unit_size = UNIT_SIZE
		player.max_distance = MAX_DISTANCE
		add_child(player)
		_players[ship] = player
	return _players[ship]
