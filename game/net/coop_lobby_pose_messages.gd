class_name CoopLobbyPoseMessages
extends RefCounted

## The lobby's POSE message (#3296), little-endian, after the type and version
## that `CoopLobbyMessages` puts before every message:
##
##   POSE (both)  id u8 of the pilot (0 from a client: their own), id u8 of whose
##                base they are in, number u16, then for head, left and right hand:
##                place 3 x s16 in millimetres, turn u32
##
## A turn is a unit quaternion without its largest part: two bits name that part
## and the other three take ten bits each, so it is right to about 0.2 degrees.
## With 36 bytes a host of four stays under its 60 kbps, headers included (MP-7).

const PART_BYTES: int = 10
const MM: float = 1000.0
const TURN_BITS: int = 10
## Even, so that no turn at all is sent exactly.
const TURN_MAX: int = (1 << TURN_BITS) - 2
## No part of a unit quaternion but its largest is beyond this.
const TURN_LIMIT: float = sqrt(0.5)
## The squares of the three parts sent add up to at most 0.75, and a little for
## the rounding; more is no turn.
const TURN_SQUARES: float = 0.76


static func encode(id: int, base: int, number: int, pose: CoopLobbyPose) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.POSE)
	bytes.append(id)
	bytes.append(base)
	var at: int = bytes.size()
	bytes.resize(at + 2 + CoopLobbyPose.PARTS * PART_BYTES)
	bytes.encode_u16(at, posmod(number, VoiceMessages.SEQUENCE_RANGE))
	at += 2
	for part: int in CoopLobbyPose.PARTS:
		for axis: int in 3:
			bytes.encode_s16(at + axis * 2, clampi(roundi(pose.places[part][axis] * MM), -32768, 32767))
		bytes.encode_u32(at + 6, pack_turn(pose.turns[part]))
		at += PART_BYTES
	return bytes


## Reads what follows the head of a POSE into `message`: "id", "base", "number" and "pose".
static func read(reader: Dictionary, message: Dictionary) -> void:
	message["id"] = CoopLobbyWire.read_byte(reader)
	message["base"] = CoopLobbyWire.read_byte(reader)
	var bytes: PackedByteArray = reader["bytes"]
	var at: int = reader["at"]
	if reader["error"] != "" or at + 2 + CoopLobbyPose.PARTS * PART_BYTES > bytes.size():
		reader["error"] = "it ends early"
		return
	message["number"] = bytes.decode_u16(at)
	at += 2
	var pose: CoopLobbyPose = CoopLobbyPose.new()
	for part: int in CoopLobbyPose.PARTS:
		for axis: int in 3:
			pose.places[part][axis] = bytes.decode_s16(at + axis * 2) / MM
		var turn: Quaternion = unpack_turn(bytes.decode_u32(at + 6))
		if not turn.is_normalized():
			reader["error"] = "a turn that is none"
			return
		pose.turns[part] = turn
		at += PART_BYTES
	message["pose"] = pose
	reader["at"] = at


static func pack_turn(turn: Quaternion) -> int:
	var values: Vector4 = Vector4(turn.x, turn.y, turn.z, turn.w)
	var largest: int = 0
	for axis: int in 4:
		if absf(values[axis]) > absf(values[largest]):
			largest = axis
	var side: float = -1.0 if values[largest] < 0.0 else 1.0  # A turn and its negative are the same.
	var packed: int = largest
	for axis: int in 4:
		if axis != largest:
			var share: float = (values[axis] * side / TURN_LIMIT + 1.0) * 0.5
			packed = (packed << TURN_BITS) | clampi(roundi(share * TURN_MAX), 0, TURN_MAX)
	return packed


## The turn `packed` holds; all zeros when it holds none.
static func unpack_turn(packed: int) -> Quaternion:
	var largest: int = packed >> (3 * TURN_BITS)
	var values: Vector4 = Vector4.ZERO
	var squares: float = 0.0
	var shift: int = 2 * TURN_BITS
	for axis: int in 4:
		if axis != largest:
			values[axis] = (float((packed >> shift) & ((1 << TURN_BITS) - 1)) / TURN_MAX * 2.0 - 1.0) * TURN_LIMIT
			squares += values[axis] * values[axis]
			shift -= TURN_BITS
	if squares > TURN_SQUARES:
		return Quaternion(0.0, 0.0, 0.0, 0.0)
	values[largest] = sqrt(1.0 - squares)
	return Quaternion(values.x, values.y, values.z, values.w).normalized()
