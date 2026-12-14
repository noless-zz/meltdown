class_name VoiceTone
extends RefCounted

## A steady tone as Opus voice frames, for a scripted co-op player to talk
## with (#2310): the m5 acceptance step has a bot speak it, so the headset
## plays a real voice stream from that bot's ship. Encoded with TwoVoIP's
## encoder at `VoiceCapture.BITRATE`, as a player's microphone would be. Without
## the extension the frames are silent placeholders of a talker's size, which
## still travel the network but which `VoiceSpeakers` does not play.

const TONE_HZ: float = 330.0
const AMPLITUDE: float = 0.3
const PLACEHOLDER_BYTES: int = VoiceCapture.BITRATE / 8 / VoiceMessages.FRAMES_PER_SECOND


## `count` frames of the tone, each 20 ms, in order.
static func frames(count: int) -> Array[PackedByteArray]:
	var found: Array[PackedByteArray] = []
	if not ClassDB.class_exists(VoiceCapture.ENCODER_CLASS):
		var placeholder: PackedByteArray = PackedByteArray()
		placeholder.resize(PLACEHOLDER_BYTES)
		for _frame: int in count:
			found.append(placeholder)
		return found
	var encoder: Object = ClassDB.instantiate(VoiceCapture.ENCODER_CLASS)
	encoder.call("set_opusbitrate", VoiceCapture.BITRATE)
	encoder.call("set_opusoptimizeforvoice", true)
	var chunk_size: int = encoder.call("get_audiosamplesize")
	var rate: float = float(encoder.call("get_audiosamplerate"))
	var sample: int = 0
	var pushed: int = 0
	# The encoder makes one frame per chunk; the cap only stops a broken one spinning.
	while found.size() < count and pushed < count * 4:
		pushed += 1
		var chunk: PackedVector2Array = PackedVector2Array()
		chunk.resize(chunk_size)
		for index: int in chunk_size:
			var value: float = AMPLITUDE * sin(TAU * TONE_HZ * float(sample) / rate)
			chunk[index] = Vector2(value, value)
			sample += 1
		encoder.call("push_chunk", chunk)
		while encoder.call("chunk_available") and found.size() < count:
			found.append(encoder.call("read_opus_packet", PackedByteArray()))
			encoder.call("drop_chunk")
	return found
