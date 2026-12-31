class_name CoopLobbyWire
extends RefCounted

## How the co-op lobby's messages put numbers, texts and shaft kinds into bytes
## and read them back, shared by `CoopLobbyMessages`, `CoopRunMessages`,
## `CoopRunDoorMessages` and `CoopResults` (#3080). Little-endian.
##
## A reader is {"bytes", "at", "error"}. A read past the end, or of something
## that does not fit, sets "error" and gives an empty value, never a crash.

## More levels than any run file plans.
const MAX_LEVELS: int = 32


## The start every lobby message has: its type and the lobby's version.
static func head(type: int) -> PackedByteArray:
	return PackedByteArray([type, CoopLobbyMessages.VERSION])


## Appends `text` as UTF-8 after its length in `width` bytes (1, 2 or 4).
static func put_text(bytes: PackedByteArray, text: String, width: int) -> void:
	var utf8: PackedByteArray = text.to_utf8_buffer()
	var at: int = bytes.size()
	bytes.resize(at + width)
	match width:
		1: bytes[at] = utf8.size()
		2: bytes.encode_u16(at, utf8.size())
		_: bytes.encode_u32(at, utf8.size())
	bytes.append_array(utf8)


## Appends `blob`, at most 65535 bytes, after its length in two bytes.
static func put_blob(bytes: PackedByteArray, blob: PackedByteArray) -> void:
	var at: int = bytes.size()
	bytes.resize(at + 2)
	bytes.encode_u16(at, blob.size())
	bytes.append_array(blob)


static func put_shafts(bytes: PackedByteArray, shafts: Array[String]) -> void:
	bytes.append(shafts.size())
	for kind: String in shafts:
		put_text(bytes, kind, 1)


static func read_byte(reader: Dictionary) -> int:
	var bytes: PackedByteArray = reader["bytes"]
	if reader["error"] != "" or int(reader["at"]) >= bytes.size():
		reader["error"] = "it ends early"
		return 0
	reader["at"] = int(reader["at"]) + 1
	return bytes[int(reader["at"]) - 1]


static func read_u32(reader: Dictionary) -> int:
	var bytes: PackedByteArray = reader["bytes"]
	var at: int = reader["at"]
	if reader["error"] != "" or at + 4 > bytes.size():
		reader["error"] = "it ends early"
		return 0
	reader["at"] = at + 4
	return bytes.decode_u32(at)


static func put_u32(bytes: PackedByteArray, value: int) -> void:
	bytes.resize(bytes.size() + 4)
	bytes.encode_u32(bytes.size() - 4, value)


static func read_s64(reader: Dictionary) -> int:
	var bytes: PackedByteArray = reader["bytes"]
	var at: int = reader["at"]
	if reader["error"] != "" or at + 8 > bytes.size():
		reader["error"] = "it ends early"
		return 0
	reader["at"] = at + 8
	return bytes.decode_s64(at)


static func read_text(reader: Dictionary, width: int, limit: int) -> String:
	var bytes: PackedByteArray = reader["bytes"]
	var at: int = reader["at"]
	if reader["error"] != "" or at + width > bytes.size():
		reader["error"] = "it ends early"
		return ""
	var size: int = bytes[at] if width == 1 else (bytes.decode_u16(at) if width == 2 else bytes.decode_u32(at))
	if size > limit or at + width + size > bytes.size():
		reader["error"] = "a text of %d bytes does not fit" % size
		return ""
	reader["at"] = at + width + size
	return bytes.slice(at + width, at + width + size).get_string_from_utf8()


## A text of plain ASCII after its length in one byte. Asked of the bytes, as the
## engine logs an error for each text that is no UTF-8, and a sender could fill the log.
static func read_ascii(reader: Dictionary, limit: int) -> String:
	var bytes: PackedByteArray = reader["bytes"]
	var at: int = int(reader["at"]) + 1
	if reader["error"] == "" and at <= bytes.size():
		for index: int in range(at, mini(at + bytes[at - 1], bytes.size())):
			if bytes[index] < 32 or bytes[index] > 126:
				reader["error"] = "a text with a character %d" % bytes[index]
				return ""
	return read_text(reader, 1, limit)


static func read_blob(reader: Dictionary) -> PackedByteArray:
	var bytes: PackedByteArray = reader["bytes"]
	var at: int = reader["at"]
	if reader["error"] != "" or at + 2 > bytes.size() or at + 2 + bytes.decode_u16(at) > bytes.size():
		reader["error"] = "it ends early"
		return PackedByteArray()
	reader["at"] = at + 2 + bytes.decode_u16(at)
	return bytes.slice(at + 2, reader["at"])


## The shaft kinds of a run at `level_index`, which must be `due` many.
static func read_shafts(reader: Dictionary, level_index: int, due: int) -> Array[String]:
	var shafts: Array[String] = []
	var count: int = read_byte(reader)
	if reader["error"] == "" and (count > MAX_LEVELS or count != due):
		reader["error"] = "%d shafts for level index %d" % [count, level_index]
	for _level: int in mini(count, MAX_LEVELS):
		shafts.append(read_text(reader, 1, ShaftOffer.LABEL_MAX_LENGTH))
	return shafts
