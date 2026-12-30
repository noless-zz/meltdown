class_name NetMessages
extends RefCounted

## The packets clients and host exchange, as pure encode and decode functions.
##
## No sockets or nodes here: the transport hands bytes in and out, so every
## format rule can be unit tested without a network (ARC-1). Inputs travel in
## `ShipInput`'s stored integer form, so the host simulates exactly the numbers
## the client flew (ARC-2, MP-2).
##
## Layout, all little-endian, byte 0 is the message type:
## - hello: type, protocol u16, build length u16, build UTF-8 bytes.
## - input: type, tick u32, ship u8, then one input as `NetInputWire` lays it
##   out: flags u8, more flags u8, thrust 3 x s16, turn 3 x s16 (s32 when a
##   value needs it), aim 3 x s16 only when off the nose (20 bytes, 26 aimed;
##   CMB-6). Flags: bits 0 to 3 the `BOOL_FIELDS`, bit 4 the aim follows,
##   bits 5 and 6 the slot popup's choice (decision record 0011), bit 7
##   secondary fire. More flags: bit 0 the headlight switch, bit 1 the wide
##   turn; the other bits must be 0.
## - tick: type, tick u32, ship count u8, then each ship's applied input in
##   ship order, laid out as above, then for each ship a u8: how many ticks its
##   newest input waited (#3162). The host sends every player one after each
##   step in place of one input per ship (#2350, MP-7), so the per-message
##   overhead is paid once a tick, not once a ship.
## - state_hash: type, tick u32, hash s64.
## - welcome: type, ship u8. The host sends it right after its hello to a
##   client it accepted, so the client knows which ship it flies and can
##   predict it (#2291, MP-6).
##
## `decode` returns either `{"error": String}` or a complete message with a
## `"type"` key; a malformed packet never yields a half-filled message.
## Protocol 3 added the aim (CMB-6), protocol 4 the slot choice, protocol 5
## secondary fire (CMB-1), protocol 6 the second flags byte and the headlight
## switch (CMB-5, #1602), protocol 7 the welcome (#2291), protocol 8 the rejoin
## token in it and the rejoin, state and ship-lost messages (#2303), protocol 9
## the head direction (#2305), protocol 10 the held map beside it (#2306); those
## live in `NetSessionMessages`. Protocol 11 made inputs compact and the host's
## relay one tick message (#2350). Protocol 12 added voice on a second ENet
## channel (`NetVoice`, #2310). Protocol 13 added the next co-op level after
## a shaft choice (#2391). Protocol 14 added a joiner's shaft pick (#2700).
## Protocol 15 changed no packet: ships bounce off each other from it on
## (#2743), and a build without that would drift apart from one with it.
## Protocol 16 changed no layout: in a run's next level a player takes their ship
## with a rejoin (#2957), which an older host would leave unanswered. Protocol 17
## added the ship whose pick was taken to the next-level message (#2921).
## Protocol 18 added a client's request for the host's state (#2931).
## Protocol 19 changed no layout: a run's level is built with its depth and the
## shaft's robots, alarm and drops (#2933); an older build would fly another level.
## Protocol 20 added the request for missed ticks and the channels its answers use (#3005).
## Protocol 21 changed no layout: ships fly with their utility modules (#2994), and
## aim assist bends shots, so an older build would drift apart.
## Protocol 22 changed no layout: the fourth ship starts above the first (#3027),
## and an older build would start it elsewhere.
## Protocol 23 changed no layout: the state sent to a rejoining or resyncing
## headset holds what each ship took (#3017), which an older build refuses.
## Protocol 24 changed the room server's framing: a packet too large for one
## relayed packet goes as parts (#3047, #3030), which an older headset cannot
## join again. By room code the lobby refuses such a build before the hello can:
## its own version (`CoopLobbyMessages.VERSION`) rose to 6 the same day.
## Protocol 25 changed no layout: a co-op level has the robots of its number of
## ships (COOP-1, #3019), and an older build would fly another level.
## Protocol 26 changed no layout: a co-op level may fly with friendly fire
## (#2744), and an older build would let those shots pass.
## Protocol 27 changed no layout: robots hold their fire in a level's first
## seconds (#3098), and an older build would refuse the level's header.
## Protocol 28 added the team's votes for the next shaft, and to the next-level
## message whether equal votes were drawn by lot (#3151).
## Protocol 29 added the presses with which a team leaves the escape screen together
## (#3152, `NetEscapeMessages`).
## Protocol 30 changed no layout: a team's level has at least the robots it has with
## one ship less (#3159), and an older build would fly another level.
## Protocol 31 added to the tick message how long each ship's inputs wait (#3162).
## Protocol 32 added the host's word that it suspended the team's run (#3209).
## Protocol 33 changed no layout: a ship's own salvage slots are in the game and its hash (#3250).
## Protocol 34 changed no layout: the team's meltdown has a crew's extra seconds (#3251).

## Raised whenever any packet layout or a shared rule of the simulation changes,
## so mismatched builds refuse each other at hello instead of misreading inputs
## or drifting apart (MP-11).
const PROTOCOL_VERSION: int = 34

const TYPE_HELLO: int = 1
const TYPE_INPUT: int = 2
const TYPE_STATE_HASH: int = 3
const TYPE_TICK: int = 9

const HELLO_HEADER_SIZE: int = 5
const MAX_BUILD_BYTES: int = 255
const INPUT_HEADER_SIZE: int = 6
const INPUT_SIZE: int = INPUT_HEADER_SIZE + NetInputWire.SIZE
## Where the two flags bytes sit in an input packet.
const FLAGS_OFFSET: int = INPUT_HEADER_SIZE
const MORE_FLAGS_OFFSET: int = INPUT_HEADER_SIZE + 1
## An input packet that carries an aim.
const INPUT_AIM_SIZE: int = INPUT_SIZE + NetInputWire.AIM_BYTES
## A tick message's type, tick and ship count, before the inputs.
const TICK_HEADER_SIZE: int = 6
## What each ship adds to it after the inputs: how long its newest one waited.
const TICK_WAIT_SIZE: int = 1
const MAX_WAIT: int = 0xFF
const STATE_HASH_SIZE: int = 13
const MAX_TICK: int = 0xFFFFFFFF
const MAX_SHIP_INDEX: int = 255

## Every script property of `ShipInput`, in packet order. A test compares this
## with `ShipInput`'s property list, so a new input field cannot be dropped on
## the network unnoticed.
const VECTOR_FIELDS: Array[String] = ["thrust_q", "turn_q"]
## Packed as bits of the flags byte, bit 0 first.
const BOOL_FIELDS: Array[String] = ["afterburner", "reset_to_start", "fire_primary", "slot_held"]
## Carried after the flags byte only when it is off the nose; the flags byte's
## bit after the `BOOL_FIELDS` says it follows.
const AIM_FIELD: String = "aim_q"
const AIM_FLAG: int = 1 << 4
## `ShipInput.slot_choice`, 0 to 3, in the two flag bits above the aim's.
const SLOT_CHOICE_FIELD: String = "slot_choice"
const SLOT_CHOICE_SHIFT: int = 5
const SLOT_CHOICE_MASK: int = 3 << SLOT_CHOICE_SHIFT
## `ShipInput.fire_secondary`, in the last flag bit: the bits after the
## `BOOL_FIELDS` were taken before it existed, and the packet stays 31 bytes.
const FIRE_SECONDARY_FIELD: String = "fire_secondary"
const FIRE_SECONDARY_FLAG: int = 1 << 7
## `ShipInput.headlight_toggle`, bit 0 of the second flags byte: the first was full.
const HEADLIGHT_FIELD: String = "headlight_toggle"
const HEADLIGHT_FLAG: int = 1
## The bits of the second flags byte that have a meaning; decode refuses the rest,
## so one input still has one packet (MP-2).
const MORE_FLAGS_USED: int = HEADLIGHT_FLAG


## Empty array if `build` is longer than `MAX_BUILD_BYTES` in UTF-8.
static func encode_hello(build: String, protocol: int = PROTOCOL_VERSION) -> PackedByteArray:
	var text: PackedByteArray = build.to_utf8_buffer()
	if text.size() > MAX_BUILD_BYTES or protocol < 0 or protocol > 0xFFFF:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(HELLO_HEADER_SIZE)
	bytes.encode_u8(0, TYPE_HELLO)
	bytes.encode_u16(1, protocol)
	bytes.encode_u16(3, text.size())
	bytes.append_array(text)
	return bytes


## Empty array if the tick, ship index or any input value does not fit the
## packet, rather than sending a value the host would read differently.
static func encode_input(tick: int, ship: int, input: ShipInput) -> PackedByteArray:
	if tick < 0 or tick > MAX_TICK or ship < 0 or ship > MAX_SHIP_INDEX:
		return PackedByteArray()
	var size: int = NetInputWire.size_of(input)
	if size < 0:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(INPUT_HEADER_SIZE + size)
	bytes.encode_u8(0, TYPE_INPUT)
	bytes.encode_u32(1, tick)
	bytes.encode_u8(5, ship)
	NetInputWire.write(bytes, INPUT_HEADER_SIZE, input)
	return bytes


## Every ship's applied input for `tick`, in ship order (#2350), and the ticks each
## ship's newest input waited (`waits`, #3162). Empty array if the tick, a count or
## any input does not fit.
static func encode_tick(tick: int, inputs: Array[ShipInput], waits: Array[int]) -> PackedByteArray:
	if tick < 0 or tick > MAX_TICK or inputs.is_empty() or inputs.size() > MAX_SHIP_INDEX + 1 \
			or waits.size() != inputs.size():
		return PackedByteArray()
	var sizes: Array[int] = []
	var total: int = TICK_HEADER_SIZE + inputs.size() * TICK_WAIT_SIZE
	for input: ShipInput in inputs:
		var size: int = NetInputWire.size_of(input)
		if size < 0:
			return PackedByteArray()
		sizes.append(size)
		total += size
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(total)
	bytes.encode_u8(0, TYPE_TICK)
	bytes.encode_u32(1, tick)
	bytes.encode_u8(5, inputs.size())
	var offset: int = TICK_HEADER_SIZE
	for index: int in inputs.size():
		NetInputWire.write(bytes, offset, inputs[index])
		offset += sizes[index]
	for wait: int in waits:
		bytes.encode_u8(offset, clampi(wait, 0, MAX_WAIT))
		offset += TICK_WAIT_SIZE
	return bytes


## Empty array if the tick does not fit.
static func encode_state_hash(tick: int, state_hash: int) -> PackedByteArray:
	if tick < 0 or tick > MAX_TICK:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(STATE_HASH_SIZE)
	bytes.encode_u8(0, TYPE_STATE_HASH)
	bytes.encode_u32(1, tick)
	bytes.encode_s64(5, state_hash)
	return bytes


## hello: `type`, `protocol`, `build`. input: `type`, `tick`, `ship`, `input`
## (a new `ShipInput`). state_hash: `type`, `tick`, `hash`. The session
## messages as `NetSessionMessages.decode` gives them. Otherwise `error`.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty():
		return _error("empty packet")
	var type: int = bytes.decode_u8(0)
	match type:
		TYPE_HELLO:
			return _decode_hello(bytes)
		TYPE_INPUT:
			return _decode_input(bytes)
		TYPE_STATE_HASH:
			return _decode_state_hash(bytes)
		TYPE_TICK:
			return _decode_tick(bytes)
		NetSessionMessages.TYPE_WELCOME, NetSessionMessages.TYPE_REJOIN, \
				NetSessionMessages.TYPE_STATE, NetSessionMessages.TYPE_SHIP_LOST, \
				NetSessionMessages.TYPE_HEAD, NetSessionMessages.TYPE_NEXT, \
				NetSessionMessages.TYPE_SHAFT_PICK, NetSessionMessages.TYPE_RESYNC, \
				NetSessionMessages.TYPE_CATCH_UP, NetSessionMessages.TYPE_SHAFT_VOTES, \
				NetSessionMessages.TYPE_SUSPENDED:
			return NetSessionMessages.decode(bytes)
		NetEscapeMessages.TYPE_PRESS, NetEscapeMessages.TYPE_TEAM:
			return NetEscapeMessages.decode(bytes)
	return _error("unknown message type %d" % type)


static func _decode_hello(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HELLO_HEADER_SIZE:
		return _error("truncated hello: %d bytes, header needs %d" % [bytes.size(), HELLO_HEADER_SIZE])
	var length: int = bytes.decode_u16(3)
	var expected: int = HELLO_HEADER_SIZE + length
	var size_error: String = _size_error("hello", bytes.size(), expected)
	if not size_error.is_empty():
		return _error(size_error)
	var protocol: int = bytes.decode_u16(1)
	var build: String = bytes.slice(HELLO_HEADER_SIZE).get_string_from_utf8()
	if protocol != PROTOCOL_VERSION:
		return _error("protocol version mismatch: peer %d (build %s), this build %d"
				% [protocol, build, PROTOCOL_VERSION])
	return {"type": TYPE_HELLO, "protocol": protocol, "build": build}


static func _decode_input(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < INPUT_SIZE:
		return _error(_size_error("input", bytes.size(), INPUT_SIZE))
	var read: Dictionary = NetInputWire.read(bytes, INPUT_HEADER_SIZE)
	if read.has("error"):
		return _error(read["error"])
	var size_error: String = _size_error("input", bytes.size(), INPUT_HEADER_SIZE + int(read["size"]))
	if not size_error.is_empty():
		return _error(size_error)
	return {"type": TYPE_INPUT, "tick": bytes.decode_u32(1), "ship": bytes.decode_u8(5), "input": read["input"]}


static func _decode_tick(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < TICK_HEADER_SIZE:
		return _error(_size_error("tick", bytes.size(), TICK_HEADER_SIZE))
	var count: int = bytes.decode_u8(5)
	if count == 0:
		return _error("tick message with no ships")
	var inputs: Array[ShipInput] = []
	var offset: int = TICK_HEADER_SIZE
	for index: int in count:
		var read: Dictionary = NetInputWire.read(bytes, offset)
		if read.has("error"):
			return _error("tick ship %d: %s" % [index, read["error"]])
		inputs.append(read["input"])
		offset += int(read["size"])
	var size_error: String = _size_error("tick", bytes.size(), offset + count * TICK_WAIT_SIZE)
	if not size_error.is_empty():
		return _error(size_error)
	var waits: Array[int] = []
	for index: int in count:
		waits.append(bytes.decode_u8(offset + index * TICK_WAIT_SIZE))
	return {"type": TYPE_TICK, "tick": bytes.decode_u32(1), "inputs": inputs, "waits": waits}


static func _decode_state_hash(bytes: PackedByteArray) -> Dictionary:
	var size_error: String = _size_error("state_hash", bytes.size(), STATE_HASH_SIZE)
	if not size_error.is_empty():
		return _error(size_error)
	return {"type": TYPE_STATE_HASH, "tick": bytes.decode_u32(1), "hash": bytes.decode_s64(5)}


static func _size_error(name: String, size: int, expected: int) -> String:
	if size < expected:
		return "truncated %s: %d bytes, expected %d" % [name, size, expected]
	if size > expected:
		return "oversized %s: %d bytes, expected %d" % [name, size, expected]
	return ""


static func _error(message: String) -> Dictionary:
	return {"error": message}
