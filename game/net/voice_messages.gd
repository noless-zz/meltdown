class_name VoiceMessages
extends RefCounted

## One Opus voice frame on the game connection (MP-9, #2310), as pure encode
## and decode functions like `NetMessages`. Layout, little-endian:
##
##   type u8 (`TYPE_VOICE`), ship u8, sequence u16, Opus packet bytes
##
## A client sends its own frames with its own ship; the host replaces the ship
## with the sender's real one before passing a frame on, so no one can speak
## as another ship. Voice goes unreliable on its own channel (`NetVoice`): a
## lost frame is a short gap, never a resend or a wait, and nothing here
## reaches the `Sim` or its hash (MP-2). Type 10 follows `NetMessages`' tick
## message, 9.

const TYPE_VOICE: int = 10
const HEADER_SIZE: int = 4
## One Opus frame is 20 ms: fifty a second while talking.
const FRAMES_PER_SECOND: int = 50
## Far above a 20 ms voice frame at any bitrate the game uses; anything larger
## is not a voice frame.
const MAX_OPUS_BYTES: int = 400
## Sequences wrap at 16 bits; one newer than another by up to half the range.
const SEQUENCE_RANGE: int = 65536


static func encode(ship: int, sequence: int, opus: PackedByteArray) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(HEADER_SIZE)
	bytes[0] = TYPE_VOICE
	bytes[1] = clampi(ship, 0, 255)
	bytes.encode_u16(2, posmod(sequence, SEQUENCE_RANGE))
	bytes.append_array(opus.slice(0, MAX_OPUS_BYTES))
	return bytes


## {"type", "ship", "sequence", "opus"} or {"error"}.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HEADER_SIZE or bytes[0] != TYPE_VOICE:
		return {"error": "not a voice frame"}
	if bytes.size() == HEADER_SIZE or bytes.size() > HEADER_SIZE + MAX_OPUS_BYTES:
		return {"error": "a voice frame carries 1 to %d bytes, not %d" % [MAX_OPUS_BYTES, bytes.size() - HEADER_SIZE]}
	return {"type": TYPE_VOICE, "ship": bytes[1], "sequence": bytes.decode_u16(2),
			"opus": bytes.slice(HEADER_SIZE)}


## The same frame said to come from `ship`, as the host passes it on.
static func from_ship(bytes: PackedByteArray, ship: int) -> PackedByteArray:
	var copy: PackedByteArray = bytes.duplicate()
	copy[1] = clampi(ship, 0, 255)
	return copy


## True when `sequence` is newer than `last`, across the 16-bit wrap.
static func newer(sequence: int, last: int) -> bool:
	var ahead: int = posmod(sequence - last, SEQUENCE_RANGE)
	return ahead > 0 and ahead < SEQUENCE_RANGE / 2
