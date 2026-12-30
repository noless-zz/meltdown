class_name VoiceCapture
extends RefCounted

## Turns this player's microphone into Opus frames for the game connection
## (MP-9, #2310), with TwoVoIP's encoder (`AudioEffectOpusChunked`). The effect
## sits on its own muted bus fed by the microphone, so the player never hears
## themself; `take_frames` drains what it has encoded. While `talking` is off
## the encoded audio is thrown away, so nothing is sent.
##
## Every game has its own capture and all share the one bus, so `start` takes the
## bus over from the last encoder and `stop` gives it back (#3270).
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
## Frames encoded while talking, whether or not the connection took them.
var encoded: int = 0
## The peak of what the last `take_frames` gave, from 0 to 1; 0 when it gave none.
var loudest: float = 0.0
## `(on: bool)`: switches the microphone itself on; tests set their own.
var input_switch: Callable = AudioServer.set_input_device_active

var _sequence: int = 0


func _init() -> void:
	if available:
		encoder = ClassDB.instantiate(ENCODER_CLASS)
		encoder.call("set_opusbitrate", BITRATE)
		encoder.call("set_opusoptimizeforvoice", true)


## Puts the encoder on the muted bus, as its only effect, and starts `microphone`,
## an `AudioStreamPlayer` whose stream is an `AudioStreamMicrophone`, on it.
func start(microphone: AudioStreamPlayer) -> void:
	if not available:
		return
	var bus: int = AudioServer.get_bus_index(BUS_NAME)
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, BUS_NAME)
		AudioServer.set_bus_mute(bus, true)
	while AudioServer.get_bus_effect_count(bus) > 0:
		AudioServer.remove_bus_effect(bus, 0)
	AudioServer.add_bus_effect(bus, encoder)
	microphone.bus = BUS_NAME
	microphone.play()


## Takes the encoder off the bus, so that it is let go with this capture.
func stop() -> void:
	var bus: int = AudioServer.get_bus_index(BUS_NAME)
	if bus < 0:
		return
	for index: int in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		if AudioServer.get_bus_effect(bus, index) == encoder:
			AudioServer.remove_bus_effect(bus, index)


## Keeps the microphone itself on; call every frame once started. The engine has
## one switch for all microphone players and does not count them: a remark or a
## checklist note that ends, or the last level's player being freed, switches it
## off for this one too, some frames later. This player then repeats the last
## moment it heard for ever and still counts as playing, so the switch is set
## again rather than asked about. It does nothing while the microphone is on.
func keep_on() -> void:
	if available:
		input_switch.call(true)


## Every frame encoded since the last call, as `[sequence, opus]` pairs, while
## talking; none otherwise.
func take_frames() -> Array[Array]:
	var frames: Array[Array] = []
	loudest = 0.0
	if not available:
		return frames
	while encoder.call("chunk_available"):
		if talking:
			loudest = maxf(loudest, encoder.call("chunk_max", false, false))
			frames.append([_sequence, encoder.call("read_opus_packet", PackedByteArray())])
			encoded += 1
			_sequence = (_sequence + 1) % VoiceMessages.SEQUENCE_RANGE
		encoder.call("drop_chunk")
	return frames
