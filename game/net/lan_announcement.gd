class_name LanAnnouncement
extends RefCounted

## What a host says about itself on the local network (MP-5, #2293), as pure
## encode and decode functions like `NetMessages`. Layout, little-endian:
##
##   "MLTD", format u8, protocol u16, game port u16, players u8, max players u8,
##   name length u8, name UTF-8
##
## `protocol` is the host's `NetMessages.PROTOCOL_VERSION`: a host with
## another one is still listed, as not joinable, so a player can see why. A
## packet that is not one of these decodes to an empty dictionary and is
## ignored: anything on the network may send to the port. That includes a name
## that is not valid UTF-8 or holds a control character such as NUL; it is
## checked byte by byte, so a bad name never reaches Godot's decoder.

const MAGIC: PackedByteArray = [0x4D, 0x4C, 0x54, 0x44]  # "MLTD"
const FORMAT: int = 1
const HEADER_SIZE: int = 12
const MAX_NAME_BYTES: int = 32


## The packet for a host called `host_name` whose game listens on `game_port`.
static func encode(host_name: String, game_port: int, players: int, max_players: int,
		protocol: int = NetMessages.PROTOCOL_VERSION) -> PackedByteArray:
	var name_bytes: PackedByteArray = _clip(host_name, MAX_NAME_BYTES)
	var bytes: PackedByteArray = MAGIC.duplicate()
	bytes.resize(HEADER_SIZE)
	bytes[4] = FORMAT
	bytes.encode_u16(5, protocol)
	bytes.encode_u16(7, game_port)
	bytes[9] = clampi(players, 0, 255)
	bytes[10] = clampi(max_players, 0, 255)
	bytes[11] = name_bytes.size()
	bytes.append_array(name_bytes)
	return bytes


## {"name", "port", "players", "max_players", "protocol", "joinable"}, or {}
## for anything else.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HEADER_SIZE or bytes.slice(0, 4) != MAGIC or bytes[4] != FORMAT:
		return {}
	if bytes.size() != HEADER_SIZE + bytes[11] or bytes[11] > MAX_NAME_BYTES:
		return {}
	var port: int = bytes.decode_u16(7)
	if port == 0 or bytes[10] == 0 or bytes[9] > bytes[10]:
		return {}
	if not _is_clean_utf8(bytes.slice(HEADER_SIZE)):
		return {}
	var protocol: int = bytes.decode_u16(5)
	return {
		"name": bytes.slice(HEADER_SIZE).get_string_from_utf8(),
		"port": port,
		"players": bytes[9],
		"max_players": bytes[10],
		"protocol": protocol,
		"joinable": protocol == NetMessages.PROTOCOL_VERSION and bytes[9] < bytes[10],
	}


## True when `bytes` is well-formed UTF-8 (no overlong forms, surrogates or
## code points past U+10FFFF) with no control characters.
static func _is_clean_utf8(bytes: PackedByteArray) -> bool:
	var index: int = 0
	while index < bytes.size():
		var lead: int = bytes[index]
		var extra: int = 0
		var point: int = lead
		if lead < 0x80:
			if lead < 0x20 or lead == 0x7F:
				return false
		elif lead >= 0xC2 and lead <= 0xDF:
			extra = 1
			point = lead & 0x1F
		elif lead >= 0xE0 and lead <= 0xEF:
			extra = 2
			point = lead & 0x0F
		elif lead >= 0xF0 and lead <= 0xF4:
			extra = 3
			point = lead & 0x07
		else:
			return false
		if index + extra >= bytes.size() and extra > 0:
			return false
		for offset: int in range(1, extra + 1):
			var next: int = bytes[index + offset]
			if next & 0xC0 != 0x80:
				return false
			point = (point << 6) | (next & 0x3F)
		if (extra == 2 and (point < 0x800 or (point >= 0xD800 and point <= 0xDFFF))) \
				or (extra == 3 and (point < 0x10000 or point > 0x10FFFF)) \
				or (point >= 0x80 and point <= 0x9F):
			return false
		index += extra + 1
	return true


## `text` without control characters, as UTF-8 of at most `limit` bytes, cut
## between characters.
static func _clip(text: String, limit: int) -> PackedByteArray:
	var kept: String = ""
	for character: String in text:
		var point: int = character.unicode_at(0)
		if point >= 0x20 and point != 0x7F and (point < 0x80 or point > 0x9F):
			kept += character
	text = kept
	var bytes: PackedByteArray = text.to_utf8_buffer()
	while bytes.size() > limit:
		text = text.left(text.length() - 1)
		bytes = text.to_utf8_buffer()
	return bytes
