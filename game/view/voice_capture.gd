class_name VoiceCapture
extends RefCounted

## Turns this player's microphone into Opus frames for the game connection
## (MP-9, #2310), with TwoVoIP's encoder (`AudioEffectOpusChunked`). The effect
## sits on its own muted bus fed by the microphone, so the player never hears
## themself; `take_frames` drains what it has encoded. While `talking` is off
## the encoded audio is thrown away, so nothing is sent.
##
## Without the TwoVoIP extension `available` is false and no frames are made.

const ENCODER_CLASS: String = "AudioEffectOpusChunked"
const BUS_NAME: String = "VoiceCapture"
## Bits a second: TwoVoIP's voice default, about 2 kB a second per talker
## before headers (MP-7).
const BITRATE: int = 12000

var available: bool = ClassDB.class_exists(ENCODER_CLASS)
## Whether frames go out: push-to-talk held, or the open-mic setting.
var talking: bool = false
## The encoder; tests push audio into it directly.
var encoder: Object = null

var _sequence: int = 0


func _init() -> void:
	if available:
		encoder = ClassDB.instantiate(ENCODER_CLASS)
		encoder.call("set_opusbitrate", BITRATE)
		encoder.call("set_opusoptimizeforvoice", true)


## Puts the encoder on a muted bus and starts `microphone`, an
## `AudioStreamPlayer` whose stream is an `AudioStreamMicrophone`, on it.
func start(microphone: AudioStreamPlayer) -> void:
	if not available:
		return
	var bus: int = AudioServer.get_bus_index(BUS_NAME)
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, BUS_NAME)
		AudioServer.set_bus_mute(bus, true)
		AudioServer.add_bus_effect(bus, encoder)
	microphone.bus = BUS_NAME
	microphone.play()


## Every frame encoded since the last call, as `[sequence, opus]` pairs, while
## talking; none otherwise.
func take_frames() -> Array[Array]:
	var frames: Array[Array] = []
	if not available:
		return frames
	while encoder.call("chunk_available"):
		if talking:
			frames.append([_sequence, encoder.call("read_opus_packet", PackedByteArray())])
			_sequence = (_sequence + 1) % VoiceMessages.SEQUENCE_RANGE
		encoder.call("drop_chunk")
	return frames
