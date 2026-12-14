class_name RoomMessages
extends RefCounted

## The packets between a game and the room-code server (MP-4, #2294), as pure
## encode and decode functions like `NetMessages`. Byte 0 is the type; numbers
## are little-endian:
##
## - register (host to server): type, version u8, game port u16.
## - room (server to host): type, code `RoomCodes.LENGTH` ASCII letters.
## - join (joiner to server): type, version u8, code ASCII letters.
## - found (server to joiner): type, port u16, address length u8, address ASCII.
## - refused (server to either): type, reason length u16, reason UTF-8.
## - close (host to server): type.
## - relay join (joiner to server): type, version u8, code ASCII letters. The
##   joiner keeps its connection and the server relays for it (#2295).
## - seated (server to joiner): type, seat u8.
## - data (relayed game packet): type, seat u8, packet. From a joiner the seat
##   is ignored; the server writes the sender's seat for the host, and the host
##   writes the seat it is for. `DATA_HEADER_BYTES` is what relaying adds.
## - left (server to host, or host to server): type, seat u8: that seat's
##   joiner has gone, or the host wants it gone.
##
## `decode` returns `{"error"}` or a whole message with its `"type"`.

## Raised when a layout changes, so an older game is refused by name.
const VERSION: int = 1
const TYPE_REGISTER: int = 1
const TYPE_ROOM: int = 2
const TYPE_JOIN: int = 3
const TYPE_FOUND: int = 4
const TYPE_REFUSED: int = 5
const TYPE_CLOSE: int = 6
const TYPE_RELAY_JOIN: int = 7
const TYPE_SEATED: int = 8
const TYPE_DATA: int = 9
const TYPE_LEFT: int = 10
const DATA_HEADER_BYTES: int = 2
const MAX_ADDRESS_BYTES: int = 255
const MAX_REASON_BYTES: int = 1024


static func encode_register(game_port: int) -> PackedByteArray:
	var bytes: PackedByteArray = _start(TYPE_REGISTER, 4)
	bytes[1] = VERSION
	bytes.encode_u16(2, game_port)
	return bytes


static func encode_room(code: String) -> PackedByteArray:
	return _with_text(TYPE_ROOM, code)


static func encode_join(code: String) -> PackedByteArray:
	var bytes: PackedByteArray = _start(TYPE_JOIN, 2)
	bytes[1] = VERSION
	bytes.append_array(code.to_ascii_buffer())
	return bytes


static func encode_relay_join(code: String) -> PackedByteArray:
	var bytes: PackedByteArray = encode_join(code)
	bytes[0] = TYPE_RELAY_JOIN
	return bytes


static func encode_seated(seat: int) -> PackedByteArray:
	return _with_seat(TYPE_SEATED, seat)


static func encode_data(seat: int, packet: PackedByteArray) -> PackedByteArray:
	var bytes: PackedByteArray = _with_seat(TYPE_DATA, seat)
	bytes.append_array(packet)
	return bytes


static func encode_left(seat: int) -> PackedByteArray:
	return _with_seat(TYPE_LEFT, seat)


static func encode_found(address: String, port: int) -> PackedByteArray:
	var text: PackedByteArray = address.to_ascii_buffer()
	var bytes: PackedByteArray = _start(TYPE_FOUND, 4)
	bytes.encode_u16(1, port)
	bytes[3] = mini(text.size(), MAX_ADDRESS_BYTES)
	bytes.append_array(text.slice(0, MAX_ADDRESS_BYTES))
	return bytes


static func encode_refused(reason: String) -> PackedByteArray:
	var text: PackedByteArray = reason.to_utf8_buffer().slice(0, MAX_REASON_BYTES)
	var bytes: PackedByteArray = _start(TYPE_REFUSED, 3)
	bytes.encode_u16(1, text.size())
	bytes.append_array(text)
	return bytes


static func encode_close() -> PackedByteArray:
	return _start(TYPE_CLOSE, 1)


static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty():
		return {"error": "empty packet"}
	var type: int = bytes[0]
	match type:
		TYPE_REGISTER:
			if bytes.size() != 4:
				return {"error": "register packet is %d bytes, not 4" % bytes.size()}
			if bytes[1] != VERSION:
				return _version_error(bytes[1])
			return {"type": type, "port": bytes.decode_u16(2)}
		TYPE_ROOM:
			return _code_message(type, bytes.slice(1))
		TYPE_JOIN, TYPE_RELAY_JOIN:
			if bytes.size() < 2:
				return {"error": "join packet has no version"}
			if bytes[1] != VERSION:
				return _version_error(bytes[1])
			return _code_message(type, bytes.slice(2))
		TYPE_FOUND:
			if bytes.size() < 4 or bytes.size() != 4 + bytes[3]:
				return {"error": "found packet has the wrong length"}
			return {"type": type, "port": bytes.decode_u16(1), "address": bytes.slice(4).get_string_from_ascii()}
		TYPE_REFUSED:
			if bytes.size() < 3 or bytes.size() != 3 + bytes.decode_u16(1):
				return {"error": "refused packet has the wrong length"}
			return {"type": type, "reason": bytes.slice(3).get_string_from_utf8()}
		TYPE_CLOSE:
			if bytes.size() != 1:
				return {"error": "close packet is %d bytes, not 1" % bytes.size()}
			return {"type": type}
		TYPE_SEATED, TYPE_LEFT:
			if bytes.size() != 2:
				return {"error": "seat packet is %d bytes, not 2" % bytes.size()}
			return {"type": type, "seat": bytes[1]}
		TYPE_DATA:
			if bytes.size() < DATA_HEADER_BYTES:
				return {"error": "data packet has no seat"}
			return {"type": type, "seat": bytes[1], "packet": bytes.slice(DATA_HEADER_BYTES)}
	return {"error": "unknown packet type %d" % type}


static func _version_error(theirs: int) -> Dictionary:
	return {"error": "room protocol version mismatch: the game has %d, the server %d; update the game" % [theirs, VERSION]}


static func _code_message(type: int, text: PackedByteArray) -> Dictionary:
	if text.size() != RoomCodes.LENGTH:
		return {"error": "a room code is %d letters, not %d" % [RoomCodes.LENGTH, text.size()]}
	return {"type": type, "code": text.get_string_from_ascii()}


static func _start(type: int, size: int) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size)
	bytes[0] = type
	return bytes


static func _with_seat(type: int, seat: int) -> PackedByteArray:
	var bytes: PackedByteArray = _start(type, 2)
	bytes[1] = clampi(seat, 0, 255)
	return bytes


static func _with_text(type: int, text: String) -> PackedByteArray:
	var bytes: PackedByteArray = _start(type, 1)
	bytes.append_array(text.to_ascii_buffer())
	return bytes
