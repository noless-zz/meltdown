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
## ignored: anything on the network may send to the port.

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
	var protocol: int = bytes.decode_u16(5)
	return {
		"name": bytes.slice(HEADER_SIZE).get_string_from_utf8(),
		"port": port,
		"players": bytes[9],
		"max_players": bytes[10],
		"protocol": protocol,
		"joinable": protocol == NetMessages.PROTOCOL_VERSION and bytes[9] < bytes[10],
	}


## `text` as UTF-8 of at most `limit` bytes, cut between characters.
static func _clip(text: String, limit: int) -> PackedByteArray:
	var bytes: PackedByteArray = text.to_utf8_buffer()
	while bytes.size() > limit:
		text = text.left(text.length() - 1)
		bytes = text.to_utf8_buffer()
	return bytes
