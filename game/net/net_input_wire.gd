class_name NetInputWire
extends RefCounted

## One `ShipInput` as bytes, shared by the input message a client sends and
## the tick message the host sends every player (#2350, MP-7). Kept compact so
## voice fits beside the game on a hosting headset: thrust and aim are within
## ±`ShipInput.SCALE`, so each axis is 16 bits, and turn is 16 bits unless a
## value needs more, when a flag widens it to 32.
##
## Layout, little-endian, from `offset`: flags u8, more flags u8, thrust
## 3 x s16, turn 3 x s16 (or 3 x s32 with `WIDE_TURN_FLAG`), then aim 3 x s16
## only when the flags byte's `NetMessages.AIM_FLAG` says it is off the nose.
## The flag bits are `NetMessages`' own; `WIDE_TURN_FLAG` is bit 1 of the
## second byte. Every value decodes to an input that encodes back to the same
## bytes, so one input has one packet (MP-2).

const SIZE: int = 14
const AIM_BYTES: int = 6
const WIDE_TURN_BYTES: int = 6
## Bit 1 of the second flags byte: turn is 3 x s32.
const WIDE_TURN_FLAG: int = 1 << 1
const S16_MAX: int = 32767


## Bytes `input` takes, or -1 when a value does not fit.
static func size_of(input: ShipInput) -> int:
	if input == null or not _within(input.thrust_q, ShipInput.SCALE) or not ShipInput.aim_q_valid(input.aim_q) \
			or not ShipInput.slot_choice_valid(input.slot_choice):
		return -1
	return SIZE + (AIM_BYTES if input.aims_off_nose() else 0) \
		+ (0 if _within(input.turn_q, S16_MAX) else WIDE_TURN_BYTES)


## Writes `input` at `offset`; `bytes` must already hold `size_of(input)` there.
static func write(bytes: PackedByteArray, offset: int, input: ShipInput) -> void:
	var aimed: bool = input.aims_off_nose()
	var wide: bool = not _within(input.turn_q, S16_MAX)
	var flags: int = 0
	for bit: int in NetMessages.BOOL_FIELDS.size():
		if input.get(NetMessages.BOOL_FIELDS[bit]):
			flags |= 1 << bit
	flags |= input.slot_choice << NetMessages.SLOT_CHOICE_SHIFT
	if input.fire_secondary:
		flags |= NetMessages.FIRE_SECONDARY_FLAG
	if aimed:
		flags |= NetMessages.AIM_FLAG
	var more: int = NetMessages.HEADLIGHT_FLAG if input.headlight_toggle else 0
	if wide:
		more |= WIDE_TURN_FLAG
	bytes.encode_u8(offset, flags)
	bytes.encode_u8(offset + 1, more)
	var at: int = offset + 2
	for axis: int in 3:
		bytes.encode_s16(at, input.thrust_q[axis])
		at += 2
	for axis: int in 3:
		if wide:
			bytes.encode_s32(at, input.turn_q[axis])
			at += 4
		else:
			bytes.encode_s16(at, input.turn_q[axis])
			at += 2
	if aimed:
		for axis: int in 3:
			bytes.encode_s16(at + axis * 2, input.aim_q[axis])


## Reads an input at `offset`: `{"input", "size"}`, or `{"error"}` when the
## bytes are too few, a flag is unknown or a value is out of range.
static func read(bytes: PackedByteArray, offset: int) -> Dictionary:
	if bytes.size() < offset + SIZE:
		return {"error": "truncated input: %d bytes, expected at least %d" % [bytes.size(), offset + SIZE]}
	var flags: int = bytes.decode_u8(offset)
	var more: int = bytes.decode_u8(offset + 1)
	if more & ~(NetMessages.MORE_FLAGS_USED | WIDE_TURN_FLAG) != 0:
		return {"error": "input flags byte 2 has unknown bits 0x%02x" % (more & ~(NetMessages.MORE_FLAGS_USED | WIDE_TURN_FLAG))}
	var wide: bool = more & WIDE_TURN_FLAG != 0
	var aimed: bool = flags & NetMessages.AIM_FLAG != 0
	var size: int = SIZE + (AIM_BYTES if aimed else 0) + (WIDE_TURN_BYTES if wide else 0)
	if bytes.size() < offset + size:
		return {"error": "truncated input: %d bytes, expected %d" % [bytes.size(), offset + size]}
	var input: ShipInput = ShipInput.new()
	var at: int = offset + 2
	input.thrust_q = Vector3i(bytes.decode_s16(at), bytes.decode_s16(at + 2), bytes.decode_s16(at + 4))
	at += 6
	if wide:
		input.turn_q = Vector3i(bytes.decode_s32(at), bytes.decode_s32(at + 4), bytes.decode_s32(at + 8))
		at += 12
		# A turn that fits 16 bits is never sent wide, so one input has one packet.
		if _within(input.turn_q, S16_MAX):
			return {"error": "input turn %s sent wide but fits 16 bits" % input.turn_q}
	else:
		input.turn_q = Vector3i(bytes.decode_s16(at), bytes.decode_s16(at + 2), bytes.decode_s16(at + 4))
		at += 6
	if not _within(input.thrust_q, ShipInput.SCALE):
		return {"error": "input thrust %s outside -%d..%d" % [input.thrust_q, ShipInput.SCALE, ShipInput.SCALE]}
	for bit: int in NetMessages.BOOL_FIELDS.size():
		input.set(NetMessages.BOOL_FIELDS[bit], flags & (1 << bit) != 0)
	input.slot_choice = (flags & NetMessages.SLOT_CHOICE_MASK) >> NetMessages.SLOT_CHOICE_SHIFT
	input.fire_secondary = flags & NetMessages.FIRE_SECONDARY_FLAG != 0
	input.headlight_toggle = more & NetMessages.HEADLIGHT_FLAG != 0
	if aimed:
		var aim: Vector3i = Vector3i(bytes.decode_s16(at), bytes.decode_s16(at + 2), bytes.decode_s16(at + 4))
		# The nose is never sent, so one input has one packet (MP-2).
		if not ShipInput.aim_q_valid(aim) or aim == ShipInput.NOSE_AIM_Q:
			return {"error": "input aim %s must be off the nose, not zero, each axis within -%d..%d"
				% [aim, ShipInput.SCALE, ShipInput.SCALE]}
		input.aim_q = aim
	return {"input": input, "size": size}


static func _within(value: Vector3i, limit: int) -> bool:
	for axis: int in 3:
		if absi(value[axis]) > limit:
			return false
	return true
