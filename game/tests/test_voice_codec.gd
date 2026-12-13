extends RefCounted

## The Opus voice codec (#2309, MP-9, MP-7): a loopback through the TwoVoIP
## extension that `tools/fetch_twovoip.sh` downloads. A 440 Hz test tone is
## encoded into Opus packets and decoded again. The classes are reached through
## `ClassDB` so this file still parses where the extension was not fetched; the
## test then fails with the command to run, rather than passing unchecked.

const ENCODER: String = "AudioEffectOpusChunked"
const DECODER: String = "AudioStreamOpusChunked"
const TONE_HZ: float = 440.0
const AMPLITUDE: float = 0.5
const SECONDS: int = 2
## Opus's speech setting, in bits per second.
const BITRATE: int = 24000
## MP-7: under 128 kbps upstream per client.
const CLIENT_LIMIT_BYTES_PER_SECOND: float = 128000.0 / 8.0


func test_extension_is_fetched() -> String:
	return _missing()


func test_a_tone_survives_encode_and_decode() -> String:
	var missing: String = _missing()
	if missing != "":
		return missing
	var result: Dictionary = _loopback()
	var decoded: PackedVector2Array = result.decoded
	var rate: float = result.rate
	if decoded.size() < int(rate) * (SECONDS - 1):
		return "decoded %d frames of %d s at %d Hz" % [decoded.size(), SECONDS, int(rate)]
	# The codec needs a few packets to settle, so only the second half is measured.
	var half: int = decoded.size() / 2
	var energy: float = 0.0
	var crossings: int = 0
	for i: int in range(half + 1, decoded.size()):
		energy += decoded[i].x * decoded[i].x
		if (decoded[i - 1].x < 0.0) != (decoded[i].x < 0.0):
			crossings += 1
	var frames: float = float(decoded.size() - half - 1)
	var rms: float = sqrt(energy / frames)
	var expected_rms: float = AMPLITUDE / sqrt(2.0)
	if absf(rms - expected_rms) > 0.1 * expected_rms:
		return "decoded level %.3f, expected about %.3f" % [rms, expected_rms]
	var pitch: float = float(crossings) / 2.0 / (frames / rate)
	if absf(pitch - TONE_HZ) > 5.0:
		return "decoded pitch %.1f Hz, expected %.1f Hz" % [pitch, TONE_HZ]
	return ""


func test_a_talker_stays_under_the_client_limit() -> String:
	var missing: String = _missing()
	if missing != "":
		return missing
	var result: Dictionary = _loopback()
	var bytes_per_second: float = float(result.bytes) / float(SECONDS)
	if bytes_per_second >= CLIENT_LIMIT_BYTES_PER_SECOND:
		return "%.0f bytes per second, limit %.0f" % [bytes_per_second, CLIENT_LIMIT_BYTES_PER_SECOND]
	# 24 kbps is 3 000 bytes a second; packet headers may add a little.
	if bytes_per_second > 4000.0:
		return "%.0f bytes per second at %d bps" % [bytes_per_second, BITRATE]
	return ""


func _missing() -> String:
	for name: String in [ENCODER, DECODER]:
		if not ClassDB.class_exists(name):
			return "%s is missing: run tools/fetch_twovoip.sh, then import the project" % name
	return ""


## Encodes `SECONDS` of the tone chunk by chunk and decodes every packet.
func _loopback() -> Dictionary:
	var encoder: Object = ClassDB.instantiate(ENCODER)
	var decoder: Object = ClassDB.instantiate(DECODER)
	encoder.call("set_opusbitrate", BITRATE)
	encoder.call("set_opusoptimizeforvoice", true)
	var chunk_size: int = encoder.call("get_audiosamplesize")
	var rate: float = float(encoder.call("get_audiosamplerate"))
	var chunks: int = int(rate) * SECONDS / chunk_size
	var bytes: int = 0
	var t: int = 0
	var decoded := PackedVector2Array()
	for c: int in chunks:
		var chunk := PackedVector2Array()
		chunk.resize(chunk_size)
		for i: int in chunk_size:
			var v: float = AMPLITUDE * sin(TAU * TONE_HZ * float(t) / rate)
			chunk[i] = Vector2(v, v)
			t += 1
		encoder.call("push_chunk", chunk)
		while encoder.call("chunk_available"):
			var packet: PackedByteArray = encoder.call("read_opus_packet", PackedByteArray())
			encoder.call("drop_chunk")
			bytes += packet.size()
			decoder.call("push_opus_packet", packet, 0, 0)
		# The decoder holds about a second; drained as it goes, like a speaker.
		while int(decoder.call("queue_length_frames")) >= chunk_size:
			decoded.append_array(decoder.call("pop_front_chunk", chunk_size))
	return {"decoded": decoded, "bytes": bytes, "rate": rate}
