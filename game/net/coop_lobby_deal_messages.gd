class_name CoopLobbyDealMessages
extends RefCounted

## The lobby's DEAL message (#3335, COOP-8), little-endian, after the type and
## version that `CoopLobbyMessages` puts before every message:
##
##   DEAL (both)  what u8, the list's number u32 (0 for none yet), then for
##     OPEN    id u8 of the other pilot. From a client: they want a list with them,
##             and the number is the last list they were given (#3373). From the host:
##             they have one.
##     SIDE    id u8 of the pilot whose side it is, its change u32, the side
##             (`CoopLobbyDealSide`). From a client their own, from the host the other's
##     MARK    the change of the client's own side u32 and of the other's u32, which
##             name the list, then marks u8. From a client: `OWN` they approve it,
##             `HELD` they still hold it now that both have. From the host: who has
##             approved it, `OWN` being the client, or `AGREED` for a list that is done
##     CLOSE   reason u8 (`CoopLobbyDeal`). From a client: they want it closed
##     WORD    one headset to the other about their saves (`CoopLobbyDealPost`, #3336)
##
## Each side counts its own changes, so the two counts name one list without asking
## the host: whoever approves names what they see. The host's own pilot speaks to
## `CoopLobbyDealTable` in the same messages.

const OPEN: int = 0
const SIDE: int = 1
const MARK: int = 2
const CLOSE: int = 3
const WORD: int = 4

const OWN: int = 1
const OTHER: int = 2
const HELD: int = 4
const AGREED: int = 8

## A side goes out no sooner after the one before it than that one takes at this
## many bytes a second, and never sooner than `GAP_S`. A pilot who keeps pressing
## with a full list then stays far inside the room-code server's budget
## (`RelayBudget`), also when the host passes on both sides of two lists.
const BYTES_PER_SECOND: float = 8000.0
const GAP_S: float = 0.1


static func encode_open(number: int, other: int) -> PackedByteArray:
	var bytes: PackedByteArray = head(OPEN, number)
	bytes.append(other)
	return bytes


static func encode_side(number: int, id: int, change: int, side: CoopLobbyDealSide) -> PackedByteArray:
	var bytes: PackedByteArray = head(SIDE, number)
	bytes.append(id)
	CoopLobbyWire.put_u32(bytes, change)
	side.put(bytes)
	return bytes


static func encode_mark(number: int, own_change: int, other_change: int, marks: int) -> PackedByteArray:
	var bytes: PackedByteArray = head(MARK, number)
	CoopLobbyWire.put_u32(bytes, own_change)
	CoopLobbyWire.put_u32(bytes, other_change)
	bytes.append(marks)
	return bytes


static func encode_close(number: int, reason: int) -> PackedByteArray:
	var bytes: PackedByteArray = head(CLOSE, number)
	bytes.append(reason)
	return bytes


## Reads what follows the head of a DEAL into `message`: "what", "number", and
## "id", "change", "side", "own_change", "other_change", "marks" or "reason".
static func read(reader: Dictionary, message: Dictionary) -> void:
	message["what"] = CoopLobbyWire.read_byte(reader)
	message["number"] = CoopLobbyWire.read_u32(reader)
	match int(message["what"]):
		OPEN:
			message["id"] = CoopLobbyWire.read_byte(reader)
		SIDE:
			message["id"] = CoopLobbyWire.read_byte(reader)
			message["change"] = CoopLobbyWire.read_u32(reader)
			message["side"] = CoopLobbyDealSide.read(reader)
		MARK:
			message["own_change"] = CoopLobbyWire.read_u32(reader)
			message["other_change"] = CoopLobbyWire.read_u32(reader)
			message["marks"] = CoopLobbyWire.read_byte(reader)
		CLOSE:
			message["reason"] = CoopLobbyWire.read_byte(reader)
		WORD:
			CoopLobbyDealPost.read(reader, message)
		_:
			reader["error"] = "a deal message that does %d" % message["what"]


## How long after a side of `size` bytes the next one waits, in seconds.
static func gap_s(size: int) -> float:
	return maxf(GAP_S, size / BYTES_PER_SECOND)


## The start of a DEAL that does `what` to list `number`.
static func head(what: int, number: int) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.DEAL)
	bytes.append(what)
	CoopLobbyWire.put_u32(bytes, number)
	return bytes
